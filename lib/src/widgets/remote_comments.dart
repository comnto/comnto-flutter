// The comments as a remote moves through them: one stop per comment, opened
// in place; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';

import '../state/comments_controller.dart';
import '../theming/remote.dart';
import '../theming/tokens.dart';
import 'comment_tile.dart';
import 'comments_scope.dart';
import 'comments_style.dart';
import 'list_composer.dart';

/// Which comments are open (each opened from the one under it, or from the
/// list), and the focus stops that Back returns to.
class RemoteNav extends ChangeNotifier {
  final List<CommentNode> stack = [];

  /// Where the list (or the comment under) was scrolled, per level opened.
  final List<double?> _offsets = [];
  final _cards = <String, FocusNode>{};

  /// Like on the open comment: it takes the focus when the comment opens.
  final firstAction = FocusNode(debugLabel: 'comment first action');

  /// The open comment's top, a stop that only takes the focus when the
  /// comment opens taller than the view: then Like is out of sight below,
  /// and a host that scrolls to whatever has the focus would open the
  /// comment at its end.
  late final FocusNode readingStart =
      FocusNode(debugLabel: 'opened comment start', skipTraversal: true)
        ..addListener(() {
          if (!readingStart.hasFocus) reading.value = false;
        });

  /// Whether [readingStart] is in the tree: from a comment opening until
  /// the focus leaves it, so the arrows never come back to it.
  final reading = ValueNotifier<bool>(false);

  /// What the sliver does after a change has been built: the open comment's
  /// first action takes the focus, or Back's comment does.
  ScrollPosition? Function()? position;
  void Function(CommentNode? backTo)? afterChange;

  CommentNode? get opened => stack.lastOrNull;

  bool isCard(FocusNode node) => _cards.containsValue(node);

  FocusNode cardFocus(CommentNode node) =>
      _cards.putIfAbsent(node.id, () => FocusNode(debugLabel: 'comment card'));

  void open(CommentNode node) {
    final p = position?.call();
    _offsets.add(p != null && p.hasPixels ? p.pixels : null);
    stack.add(node);
    reading.value = true;
    notifyListeners();
    afterChange?.call(null);
  }

  /// Opens the comments above [target], from its top-level comment down, as
  /// if each had been opened in turn: Back then steps up one level at a time.
  /// [target] is a card in its parent's opened view, or in the list when it
  /// is a top-level comment; [afterOpenOn] focuses it.
  void openOn(CommentNode target) {
    final chain = <CommentNode>[
      for (CommentNode? n = target.parent; n != null; n = n.parent) n,
    ].reversed.toList();
    stack.clear();
    reading.value = false;
    _offsets.clear();
    _restore = null;
    _siblingsToLoad
      ..clear()
      ..addAll(chain.map((n) => n.id));
    for (final node in chain) {
      final p = node == chain.first ? position?.call() : null;
      _offsets.add(p != null && p.hasPixels ? p.pixels : null);
      stack.add(node);
    }
    notifyListeners();
    afterOpenOn?.call(target);
  }

  void Function(CommentNode target)? afterOpenOn;

  /// The comments [openOn] opened, which came with only the next reply down
  /// the chain: each loads its first page of replies when its view opens, so
  /// the reply sits among its siblings (first, the rest after it).
  final Set<String> _siblingsToLoad = {};

  bool takeSiblingsToLoad(CommentNode node) => _siblingsToLoad.remove(node.id);

  /// Closes the open comment; false when none is open.
  bool back() {
    if (stack.isEmpty) return false;
    final node = stack.removeLast();
    reading.value = false;
    _restore = _offsets.removeLast();
    notifyListeners();
    afterChange?.call(node);
    return true;
  }

  /// The offset Back scrolls to, taken once.
  double? takeRestore() {
    final r = _restore;
    _restore = null;
    return r;
  }

  double? _restore;

  /// Everything closed at once (the list reloaded under it), quietly: it is
  /// called from the list's build.
  void clear() {
    _siblingsToLoad.clear();
    stack.clear();
    _offsets.clear();
    _restore = null;
  }

  @override
  void dispose() {
    for (final f in _cards.values) {
      f.dispose();
    }
    firstAction.dispose();
    readingStart.dispose();
    reading.dispose();
    super.dispose();
  }
}

/// A comment as one focus stop: OK (or a tap) opens it. The focused card is
/// tinted ([CommentsStyle.focusTint]) a little beyond its own box, so it lines
/// up with everything else as an untinted comment does.
class RemoteCommentCard extends StatefulWidget {
  const RemoteCommentCard({super.key, required this.node});

  final CommentNode node;

  @override
  State<RemoteCommentCard> createState() => _RemoteCommentCardState();
}

class _RemoteCommentCardState extends State<RemoteCommentCard> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final remote = scope.remote!;
    final node = widget.node;
    void open() => remote.open(node);
    final outset = s.avatarGap;
    return FocusableActionDetector(
      focusNode: remote.cardFocus(node),
      onShowFocusHighlight: (lit) => setState(() => _lit = lit),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            open();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (_lit)
              Positioned(
                left: -outset,
                right: -outset,
                top: -outset,
                bottom: -outset,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: s.focusTint,
                    borderRadius: BorderRadius.circular(s.menuRadius + 4),
                  ),
                ),
              ),
            ListenableBuilder(
              listenable: node,
              builder: (context, _) =>
                  CommentTile(node: node, mode: CommentTileMode.card),
            ),
          ],
        ),
      ),
    );
  }
}

/// An opened comment: all of it, its actions in one row, then its replies,
/// each a [RemoteCommentCard]. Back (handled by the list) closes it.
class OpenedComment extends StatefulWidget {
  const OpenedComment({super.key, required this.node});

  final CommentNode node;

  @override
  State<OpenedComment> createState() => _OpenedCommentState();
}

class _OpenedCommentState extends State<OpenedComment> {
  final _more = FocusNode(debugLabel: 'more replies');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node = widget.node;
      final scope = CommentsScope.of(context);
      if (!node.expanded && node.repliesCount > 0) {
        unawaited(scope.controller.toggleReplies(node));
      } else if (scope.remote!.takeSiblingsToLoad(node) &&
          node.repliesHasMore) {
        unawaited(scope.controller.loadReplies(node));
      }
    });
  }

  @override
  void dispose() {
    _more.dispose();
    super.dispose();
  }

  /// The next page. The focus stays on the button while it loads; when the
  /// button goes (no more pages) it moves to the first reply that came in,
  /// never somewhere unrelated.
  Future<void> _loadMore(CommentsScope scope) async {
    final node = widget.node;
    final before = node.replies.length;
    await scope.controller.loadReplies(node);
    if (!mounted || !_more.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _moreShown(node)) return;
      if (node.replies.length > before) {
        scope.remote!.cardFocus(node.replies[before]).requestFocus();
      }
    });
  }

  bool _moreShown(CommentNode node) =>
      node.repliesLoading || node.repliesError != null || node.repliesHasMore;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    final node = widget.node;
    final composer =
        scope.replyComposerBuilder ??
        (context, node) => ReplyComposer(node: node);
    return ListenableBuilder(
      listenable: Listenable.merge([node, controller.replyTarget]),
      builder: (context, _) {
        final strings = scope.strings;
        final inline =
            !controller.composerPinned && controller.replyTarget.value == node;
        final first = node.replies.isEmpty && node.repliesLoading;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CommentTile(
              node: node,
              mode: CommentTileMode.opened,
              firstAction: scope.remote!.firstAction,
              readingStart: scope.remote!.readingStart,
              reading: scope.remote!.reading,
            ),
            if (inline) composer(context, node),
            // Replies at full width: one level shows at a time, so a line
            // says where the comment ends rather than an indent.
            if (node.repliesCount > 0 || node.replies.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: s.repliesTop),
                child: Divider(height: 1, thickness: 1, color: s.border),
              ),
            ...[
              for (final reply in node.replies)
                Padding(
                  key: ValueKey(reply.id),
                  padding: EdgeInsets.only(top: s.repliesTop + s.replyGap),
                  child: RemoteCommentCard(node: reply),
                ),
              if (first)
                Padding(
                  padding: EdgeInsets.only(top: s.repliesTop),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox.square(
                      dimension: s.toggleIconSize,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: s.textMuted,
                      ),
                    ),
                  ),
                )
              else if (_moreShown(node))
                Padding(
                  padding: EdgeInsets.only(top: s.repliesTop),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _MoreReplies(
                      focusNode: _more,
                      loading: node.repliesLoading,
                      label: node.repliesError != null
                          ? strings.repliesFailed
                          : node.unloadedReplies > 0
                          ? strings.repliesMore(node.unloadedReplies)
                          : strings.repliesMoreUnknown,
                      onTap: () => unawaited(_loadMore(scope)),
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

/// "View more replies" (or the retry), one stop that keeps the focus while
/// its page loads: the spinner takes the label's place inside it.
class _MoreReplies extends StatelessWidget {
  const _MoreReplies({
    required this.focusNode,
    required this.loading,
    required this.label,
    required this.onTap,
  });

  final FocusNode focusNode;
  final bool loading;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    return FocusLit(
      builder: (context, lit) {
        final color = lit ? s.onFocusFill : s.link;
        return InkWell(
          focusNode: focusNode,
          focusColor: s.focusFill,
          borderRadius: buttonRadiusFor(s.buttonRadius, s.toggleTapHeight),
          onTap: loading ? () {} : onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: s.toggleTapHeight),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: s.toggleTapPadding),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (loading)
                    SizedBox.square(
                      dimension: s.toggleIconSize,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  else
                    Flexible(
                      child: Text(
                        label,
                        style: s.toggleText.copyWith(color: color),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Height of [RemoteOpenedTitle].
const double remoteTitleHeight = 44;

/// The title over an opened comment, pinned to the top of the view while
/// the comment and its replies scroll under it: "Replies", or for an opened
/// reply whom it answers. The remote's Back leaves, so there is no button.
class RemoteOpenedTitle extends SliverPersistentHeaderDelegate {
  RemoteOpenedTitle({
    required this.text,
    required this.style,
    required this.background,
    required this.sideBleed,
  });

  final String text;
  final TextStyle style;
  final Color background;

  /// The list's side padding: the background reaches over it, so nothing
  /// scrolling under the title shows beside it.
  final double sideBleed;

  @override
  double get minExtent => remoteTitleHeight;

  @override
  double get maxExtent => remoteTitleHeight;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      RemoteScrollObstruction(
        extent: remoteTitleHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -sideBleed,
              right: -sideBleed,
              top: 0,
              bottom: 0,
              child: ColoredBox(color: background),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                header: true,
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  bool shouldRebuild(RemoteOpenedTitle old) =>
      old.text != text ||
      old.style != style ||
      old.background != background ||
      old.sideBleed != sideBleed;
}
