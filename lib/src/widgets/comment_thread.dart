// A comment with its replies and thread line; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';

import '../state/comments_controller.dart';
import '../theming/icons.dart';
import '../theming/tokens.dart';
import 'comment_reveal.dart';
import 'comment_tile.dart';
import 'comments_scope.dart';
import 'comments_style.dart';
import 'list_composer.dart';

/// What closes a thread: "View N replies", "Hide replies", a spinner or a
/// retry. The thread line bends into it.
enum _Trailer { none, view, hide, loading, failed }

/// A comment and, when open, its replies: the server's tree, drawn with a
/// thin straight line under each avatar. Replies deeper than
/// [maxIndentDepth] are not indented further.
class CommentThread extends StatefulWidget {
  const CommentThread({super.key, required this.node, this.gapAfter = 0});

  final CommentNode node;

  /// Space before whatever follows this thread. Part of the thread, because the
  /// tap area of a closing "View N replies" runs into it.
  final double gapAfter;

  @override
  State<CommentThread> createState() => _CommentThreadState();
}

/// Rebuilds when its own comment changes. A change deeper in the thread, or
/// a reply composer opening elsewhere, rebuilds it only when that moves the
/// end of its thread line; the replies concerned rebuild themselves.
class _CommentThreadState extends State<CommentThread> {
  ValueNotifier<CommentNode?>? _replyTarget;
  CommentsController? _controller;
  CommentsStyle? _style;
  (double, bool)? _shape;

  CommentNode get node => widget.node;

  @override
  void initState() {
    super.initState();
    _listen(node);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = CommentsScope.of(context).controller;
    final target = _controller!.replyTarget;
    if (target != _replyTarget) {
      _replyTarget?.removeListener(_maybeRebuild);
      _replyTarget = target..addListener(_maybeRebuild);
    }
  }

  @override
  void didUpdateWidget(CommentThread old) {
    super.didUpdateWidget(old);
    if (old.node != node) {
      _unlisten(old.node);
      _listen(node);
    }
  }

  @override
  void dispose() {
    _unlisten(node);
    _replyTarget?.removeListener(_maybeRebuild);
    super.dispose();
  }

  void _listen(CommentNode n) {
    n.addListener(_rebuild);
    n.subtree.addListener(_maybeRebuild);
  }

  void _unlisten(CommentNode n) {
    n.removeListener(_rebuild);
    n.subtree.removeListener(_maybeRebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  /// What of this thread's own drawing depends on its replies and on where
  /// the reply composer is.
  (double, bool)? _shapeNow() {
    final s = _style;
    final target = _inlineTarget;
    if (s == null) return null;
    return (_threadTail(node, s, target), target == node);
  }

  /// The comment answered under itself; none when the composer is pinned
  /// (replies are written there).
  CommentNode? get _inlineTarget =>
      (_controller?.composerPinned ?? false) ? null : _replyTarget?.value;

  void _maybeRebuild() {
    if (_shapeNow() != _shape) _rebuild();
  }

  @override
  Widget build(BuildContext context) {
    _style = CommentsScope.of(context).style;
    _shape = _shapeNow();
    return _build(context);
  }

  double get gapAfter => widget.gapAfter;

  _Trailer get _trailer {
    if (!node.expanded) {
      return node.repliesCount > 0 ? _Trailer.view : _Trailer.none;
    }
    if (node.replies.isEmpty) {
      if (node.repliesLoading) return _Trailer.loading;
      if (node.repliesError != null) return _Trailer.failed;
      return _Trailer.none;
    }
    // Only a top-level comment gets "Hide replies", once, at the end of its
    // whole thread; nested threads close from their line.
    return node.depth == 0 ? _Trailer.hide : _Trailer.none;
  }

  /// Whether the open replies end in a row of their own (more, loading, retry).
  bool get _moreRow =>
      node.repliesLoading || node.repliesError != null || node.repliesHasMore;

  double _tileTail(CommentNode n, CommentsStyle s, CommentNode? replyTarget) {
    if (n.comment.isDeleted ||
        n.copied != null ||
        n.failure != null ||
        replyTarget == n) {
      return 0;
    }
    return s.actionTail;
  }

  double _threadTail(CommentNode n, CommentsStyle s, CommentNode? replyTarget) {
    if (n.comment.isDeleted) return 0;
    if (!n.expanded) {
      return n.repliesCount > 0 ? s.toggleTail : _tileTail(n, s, replyTarget);
    }
    if (n.replies.isEmpty) {
      return n.repliesLoading || n.repliesError != null
          ? s.toggleTail
          : _tileTail(n, s, replyTarget);
    }
    if (n.depth == 0 ||
        n.repliesLoading ||
        n.repliesError != null ||
        n.repliesHasMore) {
      return s.toggleTail;
    }
    return _threadTail(n.replies.last, s, replyTarget);
  }

  Widget _build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    final strings = scope.strings;
    final depth = node.indentDepth;
    // From the deepest indent on, replies sit at the same level, without a
    // line of their own.
    final flat = node.depth >= maxIndentDepth;
    final open = node.expanded && node.replies.isNotEmpty;
    final trailer = _trailer;
    final hasLine = trailer != _Trailer.none || (open && !flat);
    final replyTarget = _inlineTarget;
    final tail = _threadTail(node, s, replyTarget);
    final avatar = s.avatarSize(depth);
    final lineTop = avatar + s.lineGap;
    final lineBottom = trailer == _Trailer.none
        ? tail - s.lineOvershoot
        : s.toggleTail + s.toggleHeight / 2;

    final composer =
        scope.replyComposerBuilder ??
        (context, node) => ReplyComposer(node: node);
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CommentTile(node: node),
        if (replyTarget == node) composer(context, node),
        if (open)
          Padding(
            padding: EdgeInsetsDirectional.only(
              top: (s.repliesTop - _tileTail(node, s, replyTarget)).clamp(
                0.0,
                s.repliesTop,
              ),
              start: flat ? 0 : s.indent(depth),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final reply in node.replies)
                  CommentThread(
                    key: ValueKey(reply.id),
                    node: reply,
                    gapAfter: reply == node.replies.last && !_moreRow
                        ? 0
                        : s.replyGap,
                  ),
                if (node.repliesLoading)
                  const _Toggle(start: 0, loading: true)
                else if (node.repliesError != null)
                  _Toggle(
                    start: 0,
                    label: strings.repliesFailed,
                    color: s.link,
                    onTap: () => controller.loadReplies(node),
                  )
                else if (node.repliesHasMore)
                  _Toggle(
                    start: 0,
                    // The count can be behind the replies already shown.
                    label: node.unloadedReplies > 0
                        ? strings.repliesMore(node.unloadedReplies)
                        : strings.repliesMoreUnknown,
                    color: s.link,
                    icon: s.icons.expand,
                    onTap: () => controller.loadReplies(node),
                  ),
              ],
            ),
          ),
        switch (trailer) {
          _Trailer.none => const SizedBox.shrink(),
          _Trailer.view => _Toggle(
            start: s.toggleStart(depth),
            label: strings.repliesView(node.repliesCount),
            color: s.link,
            icon: s.icons.expand,
            onTap: () => controller.toggleReplies(node),
          ),
          _Trailer.hide => _Toggle(
            start: s.toggleStart(depth),
            label: strings.repliesHide,
            color: s.textMuted,
            icon: s.icons.collapse,
            onTap: () => controller.collapse(node),
          ),
          _Trailer.loading => _Toggle(
            start: s.toggleStart(depth),
            loading: true,
          ),
          _Trailer.failed => _Toggle(
            start: s.toggleStart(depth),
            label: strings.repliesFailed,
            color: s.link,
            onTap: () => controller.loadReplies(node),
          ),
        },
      ],
    );
    final gap = (gapAfter - tail).clamp(0.0, gapAfter);
    final marked = CommentReveal(node: node, child: column);
    if (!hasLine) {
      return Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: marked,
      );
    }

    final thread = Stack(
      clipBehavior: Clip.none,
      children: [
        // Under the comment, so the comment's own taps win; the gutter
        // left of the replies is free.
        PositionedDirectional(
          start: 0,
          top: lineTop,
          bottom: lineBottom < 0 ? 0 : lineBottom,
          width: s.indent(depth),
          child: Semantics(
            button: true,
            label: node.expanded
                ? strings.repliesHide
                : strings.repliesView(node.repliesCount),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => controller.toggleReplies(node),
            ),
          ),
        ),
        marked,
        PositionedDirectional(
          start: 0,
          top: lineTop,
          bottom: lineBottom,
          width: avatar / 2 + s.lineBendLength(depth) + s.lineWidth,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _ThreadLine(
                x: avatar / 2,
                bend: trailer == _Trailer.none ? null : s.lineBendLength(depth),
                style: s,
                direction: Directionality.of(context),
              ),
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: thread,
    );
  }
}

/// A straight line under the avatar; when [bend] is set, its end bends
/// that far towards the label beside it (square ends, rounded only at the
/// bend).
class _ThreadLine extends CustomPainter {
  _ThreadLine({
    required this.x,
    required this.bend,
    required this.style,
    required this.direction,
  });

  final double x;
  final double? bend;
  final CommentsStyle style;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final s = style;
    final w = s.lineWidth;
    final paint = Paint()
      ..color = s.borderSoft
      ..strokeWidth = w
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;
    if (direction == TextDirection.rtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final path = Path()..moveTo(x, 0);
    final bend = this.bend;
    if (bend == null) {
      path.lineTo(x, size.height);
    } else {
      final y = size.height - w / 2;
      final r = s.lineCurve;
      path
        ..lineTo(x, y - r)
        ..arcToPoint(
          Offset(x + r, y),
          radius: Radius.circular(r),
          clockwise: false,
        )
        ..lineTo(x + bend, y);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ThreadLine old) =>
      old.x != x ||
      old.bend != bend ||
      old.style != style ||
      old.direction != direction;
}

/// "View N replies", "View N more replies", "Hide replies", a retry or a
/// spinner, label from [start]. Only the label and chevron take taps, with
/// their padding (see [CommentsStyle.toggleTapHeight]).
class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.start,
    this.label,
    this.color,
    this.icon,
    this.onTap,
    this.loading = false,
  });

  final double start;
  final String? label;
  final Color? color;
  final CommentsIcon? icon;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    final Widget content;
    if (loading) {
      content = Padding(
        padding: EdgeInsetsDirectional.only(
          start: s.toggleTapPadding,
          top: (s.toggleHeight - s.toggleIconSize) / 2,
        ),
        child: SizedBox.square(
          dimension: s.toggleIconSize,
          child: CircularProgressIndicator(strokeWidth: 2, color: s.textMuted),
        ),
      );
    } else {
      final icon = this.icon;
      content = InkWell(
        onTap: onTap,
        borderRadius: buttonRadiusFor(s.buttonRadius, s.toggleTapHeight),
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            start: s.toggleTapPadding,
            end: s.toggleTapPadding,
            bottom: s.toggleTail,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: s.toggleHeight),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label!,
                    style: s.toggleText.copyWith(color: color),
                  ),
                ),
                if (icon != null) ...[
                  SizedBox(width: s.toggleIconGap),
                  CommentsIconView(icon, size: s.toggleIconSize, color: color),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: s.toggleTapHeight),
      child: Padding(
        // The padding of the tap area hangs before [start], so the text itself
        // starts there.
        padding: EdgeInsetsDirectional.only(
          start: start - s.toggleTapPadding < 0
              ? 0
              : start - s.toggleTapPadding,
        ),
        child: Align(
          alignment: AlignmentDirectional.topStart,
          widthFactor: 1,
          heightFactor: 1,
          child: content,
        ),
      ),
    );
  }
}
