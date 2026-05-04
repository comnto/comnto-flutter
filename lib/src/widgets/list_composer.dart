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
      builder: (context, user, _) =>
          PersonAvatar(url: user?.smallAvatarUrl, size: s.composerAvatar),
    );
  }
}

/// A user in the mention list: their small avatar, else the person icon.
Widget _mentionAvatar(MentionCandidate who) => Builder(
  builder: (context) =>
      PersonAvatar(url: who.avatarUrl, size: MentionList.avatarSize),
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
    final placeholder = Text(
      scope.strings.composerPlaceholder,
      style: s.placeholderText,
    );
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: scope.strings.composerPlaceholder,
      onTap: open,
      child: InkWell(
        key: const ValueKey('composer-collapsed'),
        onTap: open,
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
                          color: s.surfaceAlt,
                          borderRadius: BorderRadius.circular(
                            s.composerMinRowHeight / 2,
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
        FocusManager.instance.primaryFocus?.unfocus();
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
      FocusManager.instance.primaryFocus?.unfocus();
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
            FocusManager.instance.primaryFocus?.unfocus();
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
    // A reply started here and left untouched is not kept for later.
    if (widget.replyTo case final node?) _controller.dropBlankReplyDraft(node);
    super.dispose();
  }

  void _posted(CommentsController controller, Comment comment) {
    final target = _target;
    if (target == null) {
      widget.onPosted?.call(comment);
    } else {
      controller.replyPosted(target);
    }
    _dropKeyboard();
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
  }

  /// The keyboard goes with the sheet, as it starts to close (drag, Back, a
  /// tap outside, a post), and focus moves nowhere that would bring it back.
  void _dropKeyboard() => FocusManager.instance.primaryFocus?.unfocus(
    disposition: UnfocusDisposition.scope,
  );

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final controller = scope.controller;
    final target = _target;
    return PopScope(
      onPopInvokedWithResult: (_, _) => _dropKeyboard(),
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
                onPosted: (comment) => _posted(controller, comment),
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
    final s = scope.style;
    return Row(
      spacing: ComntoScale.space2,
      children: [
        CommentsIconView(
          s.icons.replyingTo,
          size: s.sheetRowIconSize,
          color: s.textMuted,
        ),
        Expanded(
          child: Text(
            // A name keeps its own direction inside the sentence.
            scope.strings.composerReplyingTo('\u2068$name\u2069'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: s.metaText,
          ),
        ),
        IconButton(
          key: const ValueKey('composer-reply-clear'),
          tooltip: scope.strings.composerReplyAsComment,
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
