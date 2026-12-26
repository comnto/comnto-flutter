// The composer inside the comment list: above it (collapsed until tapped) or
// pinned under it, and under a comment being replied to; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data/client.dart';
import '../data/models.dart';
import '../editor/composer.dart';
import '../editor/mention_picker.dart' show MentionList;
import '../state/comments_controller.dart';
import '../state/composer_controller.dart';
import '../state/mentions.dart' show MentionCandidate;
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import 'comment_tile.dart';
import 'comments_scope.dart';
import 'comments_style.dart';

/// The user's avatar, a person icon for a guest.
class _UserAvatar extends StatelessWidget {
  const _UserAvatar({required this.client});

  final ComntoClient client;

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    return ValueListenableBuilder<ComntoUser?>(
      valueListenable: client.currentUser,
      builder: (context, user, _) => userAvatar(user, s.composerAvatar),
    );
  }
}

/// Takes the keyboard away as a composer of [draft] closes, for good: focus
/// leaves at once rather than at the next microtask, and the editor may not
/// ask for the keyboard again meanwhile (quill asks whenever its text changes
/// while it has focus and the keyboard is down, as after Android's first
/// Back). [_releaseKeyboard] lets it ask again, once the composer is gone.
void _dropKeyboard(
  ComposerController draft, {
  UnfocusDisposition disposition = UnfocusDisposition.scope,
}) {
  draft.editor.skipRequestKeyboard = true;
  FocusManager.instance.primaryFocus?.unfocus(disposition: disposition);
  FocusManager.instance.applyFocusChangesIfNeeded();
}

/// Lets [draft]'s editor ask for the keyboard again, after this frame.
void _releaseKeyboard(ComposerController draft) =>
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!draft.isDisposed) draft.editor.skipRequestKeyboard = false;
    });

/// [_dropKeyboard] for a composer closing in place, released after the frame
/// that removes it.
void _closeInPlace(ComposerController draft) {
  _dropKeyboard(draft, disposition: UnfocusDisposition.previouslyFocusedChild);
  _releaseKeyboard(draft);
}

/// A user in the mention list: their small avatar, else the person icon.
Widget _mentionAvatar(MentionCandidate who) => Builder(
  builder: (context) => PersonAvatar.member(
    url: who.avatarUrl,
    name: who.label,
    size: MentionList.avatarSize,
  ),
);

/// The composer for new comments: "Write a comment…" until tapped, then the
/// composer itself; closed with a draft, one row with its last line. On a
/// closed topic, a notice instead.
class TopComposer extends StatelessWidget {
  const TopComposer({super.key, this.pinned = false, this.onPosted});

  /// Pinned under the list rather than at its top.
  final bool pinned;

  /// After the comment has joined the list.
  final ValueChanged<Comment>? onPosted;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final controller = scope.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        controller.topComposerOpen,
        if (pinned) controller.replyTarget,
      ]),
      builder: (context, _) {
        if (controller.topicClosed) return _ClosedNotice(pinned: pinned);
        if (!controller.topComposerOpen.value) {
          // A reply stays in the pinned composer while it has a draft.
          final target = controller.composerPinned
              ? controller.replyTarget.value
              : null;
          final draft = target == null
              ? controller.topDraft
              : controller.replyDraft(target);
          return _WhenBlank(
            draft: draft,
            blank: _CollapsedComposer(pinned: pinned, onPosted: onPosted),
            written: _CollapsedDraft(
              pinned: pinned,
              target: target,
              onPosted: onPosted,
            ),
          );
        }
        if (pinned) return _PinnedOpenComposer(onPosted: onPosted);
        return _OpenComposer(onPosted: onPosted);
      },
    );
  }
}

/// [blank] while [draft] is, else [written]. A composer of the same draft
/// opening in this frame may change it while it builds, so a change then is
/// shown after the frame.
class _WhenBlank extends StatefulWidget {
  const _WhenBlank({
    required this.draft,
    required this.blank,
    required this.written,
  });

  final ComposerController draft;
  final Widget blank;
  final Widget written;

  @override
  State<_WhenBlank> createState() => _WhenBlankState();
}

class _WhenBlankState extends State<_WhenBlank> {
  @override
  void initState() {
    super.initState();
    widget.draft.addListener(_changed);
  }

  @override
  void didUpdateWidget(_WhenBlank old) {
    super.didUpdateWidget(old);
    if (old.draft != widget.draft) {
      old.draft.removeListener(_changed);
      widget.draft.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.draft.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      setState(() {});
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.draft.isBlank ? widget.blank : widget.written;
}

class _ClosedNotice extends StatelessWidget {
  const _ClosedNotice({required this.pinned});

  final bool pinned;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: s.surfaceAlt,
        borderRadius: pinned ? null : BorderRadius.circular(s.composerRadius),
      ),
      child: Text(
        scope.strings.errorTopicClosed,
        textAlign: TextAlign.center,
        style: s.metaText,
      ),
    );
  }
}

class _CollapsedComposer extends StatelessWidget {
  const _CollapsedComposer({required this.pinned, required this.onPosted});

  final bool pinned;
  final ValueChanged<Comment>? onPosted;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    void open() =>
        unawaited(scope.controller.openTopComposer(onPosted: onPosted));
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: scope.strings.composerPlaceholder,
      onTap: open,
      child: FocusLit(
        builder: (context, focused) =>
            _bar(context, s, open, lit: focused && remoteNavigation(context)),
      ),
    );
  }

  /// [lit]: focused with a remote. The field then fills with the package's
  /// focus colour, its placeholder on it; the avatar keeps its own.
  Widget _bar(
    BuildContext context,
    CommentsStyle s,
    VoidCallback open, {
    required bool lit,
  }) {
    final scope = CommentsScope.of(context);
    final placeholder = Text(
      scope.strings.composerPlaceholder,
      style: lit
          ? s.placeholderText.copyWith(color: s.onFocusFill)
          : s.placeholderText,
    );
    return InkWell(
      key: const ValueKey('composer-collapsed'),
      onTap: open,
      focusColor: remoteNavigation(context) ? const Color(0x00000000) : null,
      borderRadius: BorderRadius.circular(s.composerRadius),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: s.composerMinRowHeight),
        child: Row(
          spacing: s.composerSpacing,
          children: [
            _UserAvatar(client: scope.controller.client),
            Expanded(
              child: pinned
                  ? Container(
                      constraints: BoxConstraints(
                        minHeight: s.composerMinRowHeight,
                      ),
                      alignment: AlignmentDirectional.centerStart,
                      padding: const EdgeInsets.symmetric(
                        horizontal: ComntoScale.space4,
                      ),
                      decoration: BoxDecoration(
                        color: lit ? s.focusFill : s.surfaceAlt,
                        borderRadius: BorderRadius.circular(
                          s.composerMinRowHeight / 2,
                        ),
                      ),
                      child: placeholder,
                    )
                  : lit
                  // The same height as the underlined field, its line
                  // included, so the bar does not move.
                  ? Container(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        ComntoScale.space3,
                        ComntoScale.space2,
                        ComntoScale.space3,
                        ComntoScale.space2 + 1,
                      ),
                      decoration: BoxDecoration(
                        color: s.focusFill,
                        borderRadius: BorderRadius.circular(
                          ComntoScale.radiusField,
                        ),
                      ),
                      child: placeholder,
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: ComntoScale.space2,
                      ),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: s.border)),
                      ),
                      child: placeholder,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A draft waiting, one row: its last line opens the composer again, and
/// Post sends it as it is.
class _CollapsedDraft extends StatelessWidget {
  const _CollapsedDraft({
    required this.pinned,
    required this.target,
    required this.onPosted,
  });

  final bool pinned;
  final CommentNode? target;
  final ValueChanged<Comment>? onPosted;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    final target = this.target;
    return CommentComposer(
      key: ValueKey(('collapsed', target?.id)),
      collapsed: true,
      collapsedPill: pinned,
      leading: _UserAvatar(client: controller.client),
      client: controller.client,
      topic: controller.topic,
      controller: target == null
          ? controller.topDraft
          : controller.replyDraft(target),
      style: s.composerStyle(),
      strings: scope.strings,
      direction: scope.direction,
      disabledEditorTools: scope.disabledEditorTools,
      allowImages: scope.allowImages,
      signInPrompt: (action) async =>
          await controller.signInPrompt?.call(action) ?? false,
      onExpand: target != null
          ? () => controller.topComposerOpen.value = true
          : () => unawaited(controller.openTopComposer(onPosted: onPosted)),
      onPosted: (comment) {
        if (target == null) {
          onPosted?.call(comment);
        } else {
          controller.replyPosted(target);
        }
      },
    );
  }
}

class _OpenComposer extends StatelessWidget {
  const _OpenComposer({required this.onPosted});

  final ValueChanged<Comment>? onPosted;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    return CommentComposer(
      leading: _UserAvatar(client: controller.client),
      mentionAvatar: _mentionAvatar,
      client: controller.client,
      topic: controller.topic,
      controller: controller.topDraft,
      style: s.composerStyle(),
      strings: scope.strings,
      direction: scope.direction,
      disabledEditorTools: scope.disabledEditorTools,
      allowImages: scope.allowImages,
      autofocus: true,
      signInPrompt: (action) async =>
          await controller.signInPrompt?.call(action) ?? false,
      onDone: () {
        _closeInPlace(controller.topDraft);
        controller.topComposerOpen.value = false;
      },
      onPosted: (comment) {
        controller.topComposerOpen.value = false;
        onPosted?.call(comment);
      },
    );
  }
}

/// The pinned composer, open in place: a new comment, or a reply that says
/// whom it answers above the field with a ✕ that makes it a new comment
/// instead; each keeps its own draft. It collapses, its draft kept, when the
/// keyboard goes, on a tap outside it, and on Back.
class _PinnedOpenComposer extends StatelessWidget {
  const _PinnedOpenComposer({required this.onPosted});

  final ValueChanged<Comment>? onPosted;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    final target = controller.replyTarget.value;
    final draft = target == null
        ? controller.topDraft
        : controller.replyDraft(target);
    void collapse() {
      _closeInPlace(draft);
      controller.collapsePinnedComposer();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) collapse();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (target != null)
            _ReplyingToLine(
              name: authorName(target.author, scope.strings),
              onClear: controller.replyAsNewComment,
            ),
          CommentComposer(
            // A new composer for each draft, so it takes the focus.
            key: ValueKey(target?.id),
            leading: _UserAvatar(client: controller.client),
            mentionAvatar: _mentionAvatar,
            client: controller.client,
            topic: controller.topic,
            controller: draft,
            style: s.composerStyle(),
            strings: scope.strings,
            direction: scope.direction,
            disabledEditorTools: scope.disabledEditorTools,
            allowImages: scope.allowImages,
            autofocus: true,
            signInPrompt: (action) async =>
                await controller.signInPrompt?.call(action) ?? false,
            onDone: collapse,
            onPosted: (comment) {
              FocusManager.instance.primaryFocus?.unfocus();
              controller.topComposerOpen.value = false;
              if (target == null) {
                onPosted?.call(comment);
              } else {
                controller.replyPosted(target);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// The reply composer under the comment being answered, lined up with the
/// replies below it. Left (keyboard gone, a tap outside) it goes if empty,
/// else collapses to one row with its draft.
class ReplyComposer extends StatelessWidget {
  const ReplyComposer({super.key, required this.node});

  final CommentNode node;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    final flat = node.depth >= maxIndentDepth;
    final tail = node.copied == null && node.failure == null
        ? s.actionTail
        : 0.0;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        top: (s.repliesTop - tail).clamp(0.0, s.repliesTop),
        start: flat ? 0 : s.indent(node.indentDepth),
      ),
      child: ValueListenableBuilder<bool>(
        valueListenable: controller.replyCollapsed,
        builder: (context, collapsed, _) => CommentComposer(
          collapsed: collapsed,
          leading: _UserAvatar(client: controller.client),
          mentionAvatar: _mentionAvatar,
          client: controller.client,
          topic: controller.topic,
          controller: controller.replyDraft(node),
          style: s.composerStyle(),
          strings: scope.strings,
          direction: scope.direction,
          disabledEditorTools: scope.disabledEditorTools,
          allowImages: scope.allowImages,
          autofocus: true,
          signInPrompt: (action) async =>
              await controller.signInPrompt?.call(action) ?? false,
          onExpand: () => controller.replyCollapsed.value = false,
          onDone: () {
            _closeInPlace(controller.replyDraft(node));
            controller.leaveReply(node);
          },
          onPosted: (_) => controller.replyPosted(node),
        ),
      ),
    );
  }
}

/// Opens the list's composer in a bottom sheet, above the keyboard: a reply
/// to [replyTo], else a new comment, followed by [onPosted]. Closed by a drag
/// or a tap outside; the draft stays with the list's controller.
Future<void> showComposerSheet(
  BuildContext context,
  CommentsScope scope, {
  CommentNode? replyTo,
  ValueChanged<Comment>? onPosted,
}) => showComntoSheet<void>(
  context: context,
  style: scope.style.sheetStyle,
  builder: (_) =>
      scope.around(ComposerSheet(replyTo: replyTo, onPosted: onPosted)),
);

/// The composer in a sheet. A reply says whom it answers above the field,
/// with a control that turns the sheet into a new comment instead; each keeps
/// its own draft.
class ComposerSheet extends StatefulWidget {
  const ComposerSheet({super.key, this.replyTo, this.onPosted});

  final CommentNode? replyTo;
  final ValueChanged<Comment>? onPosted;

  @override
  State<ComposerSheet> createState() => _ComposerSheetState();
}

class _ComposerSheetState extends State<ComposerSheet> {
  late CommentNode? _target = widget.replyTo;
  late CommentsController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = CommentsScope.of(context).controller;
  }

  @override
  void dispose() {
    _releaseKeyboard(_draft);
    // A reply started here and left untouched is not kept for later.
    if (widget.replyTo case final node?) _controller.dropBlankReplyDraft(node);
    super.dispose();
  }

  ComposerController get _draft {
    final target = _target;
    return target == null
        ? _controller.topDraft
        : _controller.replyDraft(target);
  }

  /// The keyboard went away (Android's first Back): the sheet closes with it,
  /// its draft kept.
  void _done() {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _leave();
    Navigator.of(context).pop();
  }

  void _posted(CommentsController controller, Comment comment) {
    final target = _target;
    if (target == null) {
      widget.onPosted?.call(comment);
    } else {
      controller.replyPosted(target);
    }
    _leave();
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
  }

  /// The keyboard goes with the sheet, as it starts to close (drag, Back, a
  /// tap outside, a post), and focus moves nowhere that would bring it back;
  /// released when the sheet is gone.
  void _leave() => _dropKeyboard(_draft);

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    final target = _target;
    return PopScope(
      onPopInvokedWithResult: (_, _) => _leave(),
      child: ComntoSheetFrame(
        style: s.sheetStyle,
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.fromSTEB(
            s.sidePadding,
            0,
            s.sidePadding,
            s.composerSpacing,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (target != null)
                _ReplyingToLine(
                  name: authorName(target.author, scope.strings),
                  onClear: () => setState(() => _target = null),
                ),
              CommentComposer(
                // A new composer for each draft, so it takes the focus.
                key: ValueKey(target?.id),
                leading: _UserAvatar(client: controller.client),
                mentionAvatar: _mentionAvatar,
                client: controller.client,
                topic: controller.topic,
                controller: target == null
                    ? controller.topDraft
                    : controller.replyDraft(target),
                style: s.composerStyle(),
                strings: scope.strings,
                direction: scope.direction,
                disabledEditorTools: scope.disabledEditorTools,
                allowImages: scope.allowImages,
                autofocus: true,
                signInPrompt: (action) async =>
                    await controller.signInPrompt?.call(action) ?? false,
                onDone: _done,
                doneOnTapOutside: false,
                onPosted: (comment) => _posted(controller, comment),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the edit of [node] in a bottom sheet over the keyboard, whatever
/// mode the list's composer is in: an edit is a short task of its own, and the
/// new comment or reply being written stays as it is. Closed by its ✕, a drag,
/// a tap outside or the keyboard going; a changed draft stays for the next
/// Edit of the same comment.
Future<void> showEditSheet(
  BuildContext context,
  CommentsScope scope,
  CommentNode node,
) => showComntoSheet<void>(
  context: context,
  style: scope.style.sheetStyle,
  builder: (_) => scope.around(EditSheet(node: node)),
);

class EditSheet extends StatefulWidget {
  const EditSheet({super.key, required this.node});

  final CommentNode node;

  @override
  State<EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<EditSheet> {
  late final CommentsController _controller = CommentsScope.of(
    context,
  ).controller;
  late final ComposerController _draft = _controller.editDraft(widget.node);

  @override
  void dispose() {
    _releaseKeyboard(_draft);
    _controller.leaveEdit(widget.node, _draft);
    super.dispose();
  }

  void _close() {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _dropKeyboard(_draft);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    return PopScope(
      onPopInvokedWithResult: (_, _) => _dropKeyboard(_draft),
      child: ComntoSheetFrame(
        style: s.sheetStyle,
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.fromSTEB(
            s.sidePadding,
            0,
            s.sidePadding,
            s.composerSpacing,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ComposerLine(
                icon: s.icons.edit,
                text: scope.strings.composerEditing,
                clearKey: const ValueKey('composer-edit-close'),
                clearLabel: scope.strings.cancel,
                onClear: _close,
              ),
              CommentComposer(
                leading: _UserAvatar(client: controller.client),
                mentionAvatar: _mentionAvatar,
                client: controller.client,
                topic: controller.topic,
                controller: _draft,
                style: s.composerStyle(),
                strings: scope.strings,
                direction: scope.direction,
                disabledEditorTools: scope.disabledEditorTools,
                allowImages: scope.allowImages,
                autofocus: true,
                signInPrompt: (action) async =>
                    await controller.signInPrompt?.call(action) ?? false,
                onDone: _close,
                doneOnTapOutside: false,
                onPosted: (_) => _close(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Replying to {name}" and the ✕ that makes it a new comment instead.
class _ReplyingToLine extends StatelessWidget {
  const _ReplyingToLine({required this.name, required this.onClear});

  final String name;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    return _ComposerLine(
      icon: scope.style.icons.replyingTo,
      // A name keeps its own direction inside the sentence.
      text: scope.strings.composerReplyingTo('\u2068$name\u2069'),
      clearKey: const ValueKey('composer-reply-clear'),
      clearLabel: scope.strings.composerReplyAsComment,
      onClear: onClear,
    );
  }
}

/// What the composer under it is for, with a ✕.
class _ComposerLine extends StatelessWidget {
  const _ComposerLine({
    required this.icon,
    required this.text,
    required this.clearKey,
    required this.clearLabel,
    required this.onClear,
  });

  final CommentsIcon icon;
  final String text;
  final Key clearKey;
  final String clearLabel;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    return Row(
      spacing: ComntoScale.space2,
      children: [
        Expanded(
          // Its space above and below; the ✕ fits inside it.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: ComntoScale.space3),
            child: Row(
              spacing: ComntoScale.space2,
              children: [
                CommentsIconView(
                  icon,
                  size: s.sheetRowIconSize,
                  color: s.textMuted,
                ),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: s.metaText,
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          key: clearKey,
          tooltip: clearLabel,
          onPressed: onClear,
          iconSize: s.sheetRowIconSize,
          constraints: BoxConstraints.tightFor(
            width: s.actionTapSize,
            height: s.actionTapSize,
          ),
          padding: EdgeInsets.zero,
          icon: CommentsIconView(s.icons.close, color: s.textMuted),
        ),
      ],
    );
  }
}

/// What holds the composer pinned under the list: above the keyboard and the
/// home indicator, and scrolling inside itself rather than pushing the list off
/// a small screen.
class PinnedComposerFrame extends StatelessWidget {
  const PinnedComposerFrame({
    super.key,
    required this.style,
    required this.maxHeight,
    required this.child,
  });

  final CommentsStyle style;
  final double maxHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.surface,
        border: Border(top: BorderSide(color: style.border)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: style.sidePadding,
                vertical: style.composerSpacing,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
