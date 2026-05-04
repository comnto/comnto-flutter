// One comment of the list: avatar, name, time, body, actions; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/errors.dart';
import '../data/models.dart';
import '../rendering/comment_body.dart';
import '../state/comments_controller.dart';
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/tokens.dart';
import 'comments_scope.dart';
import 'comments_style.dart';
import 'format.dart';
import 'menu.dart';
import 'meta_line.dart';
import 'profile_sheet.dart';
import 'report_sheet.dart';
import 'share_link.dart';
import 'voters_sheet.dart';

/// First-strong isolate around text whose direction is its own (names).
String isolate(String text) => '\u2068$text\u2069';

String authorName(CommentAuthor author, ComntoStrings strings) =>
    switch (author) {
      MemberAuthor(:final name, :final username) => memberName(
        name,
        username,
        strings,
      ),
      _ => _blankToNull(author.name) ?? strings.commentAnonymous,
    };

/// A member's display name, else username, else "Anonymous".
String memberName(String? name, String? username, ComntoStrings strings) =>
    _blankToNull(name) ?? _blankToNull(username) ?? strings.commentAnonymous;

String? _blankToNull(String? s) => s == null || s.trim().isEmpty ? null : s;

class CommentTile extends StatelessWidget {
  const CommentTile({super.key, required this.node});

  final CommentNode node;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final depth = node.indentDepth;
    final size = s.avatarSize(depth);
    if (node.comment.isDeleted) {
      return Row(
        children: [
          CommentAvatar(author: null, size: size),
          SizedBox(width: s.avatarGap),
          Expanded(
            child: Text(
              scope.strings.commentDeleted,
              style: s.bodyText.copyWith(
                color: s.textMuted,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      );
    }
    final failure = node.failure;
    final textInset = EdgeInsetsDirectional.only(start: s.avatarGap);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileTap(
              author: node.author,
              circle: true,
              child: CommentAvatar(author: node.author, size: size),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: textInset,
                    child: _Meta(node: node),
                  ),
                  SizedBox(height: s.bodyTop),
                  Padding(
                    padding: textInset,
                    child: _Body(node: node),
                  ),
                  SizedBox(
                    height: (s.actionsTop - s.actionTapTop).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  _Actions(node: node),
                  if (node.copied case final copied?)
                    Padding(
                      padding: textInset,
                      child: Text(switch (copied) {
                        CopiedFromComment.link =>
                          scope.strings.actionLinkCopied,
                        CopiedFromComment.text =>
                          scope.strings.actionTextCopied,
                      }, style: s.metaText),
                    ),
                  if (failure != null)
                    Padding(
                      padding: textInset,
                      child: Text(
                        failureMessage(failure, scope.strings),
                        style: s.metaText.copyWith(color: s.danger),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        PositionedDirectional(
          top: 0,
          end: 0,
          width: s.moreTapSize,
          height: s.moreTapSize,
          child: _MoreButton(node: node),
        ),
      ],
    );
  }
}

String failureMessage(ActionFailure failure, ComntoStrings strings) {
  final e = failure.error;
  return switch (e.code) {
    ComntoErrorCode.signInRequired => strings.signInNeeded,
    ComntoErrorCode.rateLimited => strings.actionRateLimited(e.retryAfter),
    ComntoErrorCode.network => strings.errorNetwork,
    ComntoErrorCode.banned => strings.errorBanned,
    ComntoErrorCode.accountNotAvailable => strings.errorAccountNotAvailable,
    ComntoErrorCode.topicClosed => strings.errorTopicClosed,
    ComntoErrorCode.siteUsageExceeded => strings.errorUnavailable,
    _ => strings.errorGeneric,
  };
}

class CommentAvatar extends StatelessWidget {
  const CommentAvatar({super.key, required this.author, required this.size});

  /// Null for a deleted comment.
  final CommentAuthor? author;
  final double size;

  @override
  Widget build(BuildContext context) {
    final author = this.author;
    return PersonAvatar(
      url: author is MemberAuthor ? author.smallAvatarUrl : null,
      size: size,
    );
  }
}

const avatarFadeDuration = Duration(milliseconds: 150);

/// Replaces the network image of every [PersonAvatar] in tests.
@visibleForTesting
ImageProvider Function(String url)? debugAvatarImage;

/// A person's picture, else a person icon.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.url,
    required this.size,
    this.style,
  });

  final String? url;
  final double size;

  /// Defaults to the enclosing [CommentsScope]'s.
  final CommentsStyle? style;

  @override
  Widget build(BuildContext context) {
    final s = style ?? CommentsScope.of(context).style;
    final url = this.url;
    final Widget child;
    if (url != null) {
      child = ClipOval(
        // Under the picture while it loads, as the web's `bg-surface-alt`.
        child: ColoredBox(
          color: s.surfaceAlt,
          child: Image(
            image: (debugAvatarImage ?? _networkAvatar)(url),
            width: size,
            height: size,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            frameBuilder: _fadeIn,
            errorBuilder: (_, _, _) => _fallback(s),
          ),
        ),
      );
    } else {
      child = _fallback(s);
    }
    return ExcludeSemantics(
      child: SizedBox(width: size, height: size, child: child),
    );
  }

  static ImageProvider _networkAvatar(String url) => NetworkImage(
    url,
    // Falls back to an <img> element on the web when the image host sends no
    // CORS headers.
    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
  );

  /// Hidden until the first frame, then faded in; a picture already in the
  /// cache (`sync`) shows at once, and so does every picture when the
  /// platform asks for no animations.
  static Widget _fadeIn(
    BuildContext context,
    Widget child,
    int? frame,
    bool sync,
  ) {
    if (sync) return child;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedOpacity(
      opacity: frame == null ? 0 : 1,
      duration: still ? Duration.zero : avatarFadeDuration,
      curve: Curves.easeOut,
      child: child,
    );
  }

  /// No picture, or one that failed: the web shows one default picture for
  /// everyone; this is the same person on the theme's colours.
  Widget _fallback(CommentsStyle s) => DecoratedBox(
    decoration: BoxDecoration(color: s.surfaceAlt, shape: BoxShape.circle),
    child: Center(
      child: CommentsIconView(
        s.icons.person,
        size: size * 0.6,
        color: s.textMuted,
      ),
    ),
  );
}

class _Meta extends StatelessWidget {
  const _Meta({required this.node});

  final CommentNode node;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final strings = scope.strings;
    final c = node.comment;
    final author = node.author;
    final meta = s.metaText;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: s.metaLineHeight),
      child: MetaLine(
        gap: s.metaGap,
        // Room for the ⋯ button drawn over the end of this line.
        endRoom: s.moreIconSize + s.metaGap,
        name: ProfileTap(
          author: author,
          child: Text(
            authorName(author, strings),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: s.nameText,
          ),
        ),
        rest: Wrap(
          spacing: s.metaGap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (author is MemberAuthor && author.isModerator)
              _Tag(strings.commentModerator),
            Text('·', style: meta),
            Text(relativeTime(c.createdAt, scope.now(), strings), style: meta),
            if (c.isEdited)
              Text(
                strings.commentEdited,
                style: meta.copyWith(fontStyle: FontStyle.italic),
              ),
            if (c.status == CommentStatus.pending) _Tag(strings.commentPending),
            if (c.isPinned)
              CommentsIconView(
                s.icons.pinned,
                size: s.actionIconSize,
                color: s.textMuted,
                semanticLabel: strings.commentPinned,
              ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: s.surfaceAlt,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: ComntoScale.space2),
        child: Text(label, maxLines: 1, style: s.tagText),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.node});

  final CommentNode node;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final document = node.document;
    if (document == null) return const SizedBox.shrink();
    final parent = node.parent;
    // Past the deepest indent the thread no longer shows who is answered.
    final leading = node.depth > maxIndentDepth && parent != null
        ? TextSpan(
            text: isolate(
              '${scope.strings.replyingTo} '
              '${isolate('@${authorName(parent.author, scope.strings)}')}',
            ),
            style: s.metaText.copyWith(color: s.link),
            children: const [TextSpan(text: ' ')],
          )
        : null;
    return CommentBody(
      document: document,
      style: scope.bodyStyle,
      strings: scope.strings,
      direction: scope.direction,
      onOpenLink: scope.onOpenLink,
      onOpenImage: scope.onOpenImage,
      onTapMention: mentionTapFor(context, scope),
      leading: leading,
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.node});

  final CommentNode node;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final strings = scope.strings;
    final controller = scope.controller;
    final votes = node.votes;
    final liked = votes.userVote == Vote.up;
    final disliked = votes.userVote == Vote.down;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final hang = (s.actionPadding - s.avatarGap).clamp(0.0, double.infinity);
    // The first button's padding hangs into [CommentsStyle.avatarGap], so its
    // icon lines up with the text above while its whole tap area stays inside
    // the column.
    Widget row = Padding(
      padding: EdgeInsetsDirectional.only(
        start: (s.avatarGap - s.actionPadding).clamp(0.0, double.infinity),
      ),
      // Wraps rather than overflows on the narrowest, deepest rows (large
      // text or long translations).
      child: Wrap(
        spacing: s.actionGap,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ActionButton(
            icon: liked ? s.icons.liked : s.icons.like,
            label: compactCount(votes.upvotes),
            color: liked ? s.danger : s.text,
            semanticLabel: '${strings.actionLike}, ${votes.upvotes}',
            selected: liked,
            onTap: () => controller.vote(node, Vote.up),
            // A shortcut to the ⋯ menu's "Votes".
            onLongPress: votes.upvotes + votes.downvotes > 0
                ? () => unawaited(showVotersSheet(context, scope, node))
                : null,
          ),
          ActionButton(
            icon: disliked ? s.icons.disliked : s.icons.dislike,
            label: compactCount(votes.downvotes),
            color: s.text,
            semanticLabel: '${strings.actionDislike}, ${votes.downvotes}',
            selected: disliked,
            onTap: () => controller.vote(node, Vote.down),
          ),
          if (!controller.topicClosed)
            ValueListenableBuilder(
              valueListenable: controller.replyTarget,
              builder: (context, target, _) => ActionButton(
                icon: s.icons.reply,
                label: strings.reply,
                color: target == node ? s.link : s.text,
                bold: true,
                onTap: () => controller.reply(node),
              ),
            ),
        ],
      ),
    );
    if (hang > 0) {
      row = Transform.translate(
        offset: Offset(rtl ? hang : -hang, 0),
        child: row,
      );
    }
    return row;
  }
}

/// An icon with a count or a word, drawn in an [CommentsStyle.actionHeight]
/// row inside a tap area at least [CommentsStyle.actionTapSize] square.
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.selected,
    this.bold = false,
  });

  final CommentsIcon icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final bool? selected;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel ?? label,
      onTap: onTap,
      onLongPress: onLongPress,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(s.actionTapSize / 2),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: s.actionTapSize,
            minHeight: s.actionTapSize,
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              s.actionPadding,
              s.actionTapTop,
              s.actionPadding,
              s.actionTail,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: s.actionHeight),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CommentsIconView(icon, size: s.actionIconSize, color: color),
                  SizedBox(width: s.actionIconGap),
                  Flexible(
                    child: Text(
                      label,
                      style: s.actionText.copyWith(
                        color: color,
                        fontWeight: bold
                            ? s.actionTextStyle?.fontWeight ?? FontWeight.w500
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _MoreAction { profile, votes, copy, share, report }

class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.node});

  final CommentNode node;

  /// A profile to open from the menu; none for a member with no name to show,
  /// who reads as anonymous.
  ProfileSeed? _profile(CommentsScope scope) {
    final seed = authorProfileSeed(scope, node.author);
    if (seed == null) return null;
    return _blankToNull(seed.name) == null &&
            _blankToNull(seed.username) == null
        ? null
        : seed;
  }

  List<_MoreAction> _actions(CommentsScope scope) => [
    if (_profile(scope) != null) _MoreAction.profile,
    if (node.votes.upvotes + node.votes.downvotes > 0) _MoreAction.votes,
    if (node.document?.plainText().isNotEmpty ?? false) _MoreAction.copy,
    if (scope.controller.shareLink(node) != null) _MoreAction.share,
    // The server refuses a report on one's own comment.
    if (!_isOwn(scope)) _MoreAction.report,
  ];

  bool _isOwn(CommentsScope scope) {
    final author = node.author;
    final me = scope.controller.client.currentUser.value?.id;
    return me != null && author is MemberAuthor && author.id == me;
  }

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    // A restored session learns who it is after the first page.
    return ValueListenableBuilder(
      valueListenable: scope.controller.client.currentUser,
      builder: (context, _, _) => _menu(context, scope),
    );
  }

  Widget _menu(BuildContext context, CommentsScope scope) {
    final s = scope.style;
    final strings = scope.strings;
    final actions = _actions(scope);
    // Possible on one's own image-only comment with no votes.
    if (actions.isEmpty) return const SizedBox.shrink();
    return CommentsMenu<_MoreAction>(
      style: s,
      title: strings.commentActionsTitle,
      items: [
        for (final action in actions)
          switch (action) {
            _MoreAction.profile => CommentsMenuItem(
              value: action,
              label: strings.actionAuthorProfile(
                isolate(authorName(node.author, strings)),
              ),
              icon: s.icons.profile,
            ),
            _MoreAction.votes => CommentsMenuItem(
              value: action,
              label: strings.votesTitle,
              icon: s.icons.like,
            ),
            _MoreAction.copy => CommentsMenuItem(
              value: action,
              label: strings.actionCopyText,
              icon: s.icons.copy,
            ),
            _MoreAction.share => CommentsMenuItem(
              value: action,
              label: strings.share,
              icon: s.icons.share,
            ),
            _MoreAction.report => CommentsMenuItem(
              value: action,
              label: strings.report,
              icon: s.icons.report,
              color: s.danger,
            ),
          },
      ],
      onSelected: (action) async {
        switch (action) {
          case _MoreAction.profile:
            final seed = _profile(scope);
            if (seed != null && context.mounted) {
              unawaited(showProfileSheet(context, scope, seed));
            }
          case _MoreAction.copy:
            final text = node.document?.plainText(
              spoiler: strings.copiedSpoiler,
            );
            if (text == null) return;
            await Clipboard.setData(ClipboardData(text: text));
            node.showCopied(CopiedFromComment.text);
          case _MoreAction.votes:
            if (context.mounted) {
              unawaited(showVotersSheet(context, scope, node));
            }
          case _MoreAction.share:
            final link = scope.controller.shareLink(node);
            if (link == null) return;
            // Where an iPad anchors its share popover.
            final box = context.findRenderObject() as RenderBox?;
            final copied = await shareCommentLink(
              link,
              origin: box == null || !box.hasSize
                  ? null
                  : box.localToGlobal(Offset.zero) & box.size,
            );
            if (copied) node.showCopied(CopiedFromComment.link);
          case _MoreAction.report:
            // A guest on a site without guest reports signs in first.
            if (!await scope.controller.readyToReport(node)) return;
            if (context.mounted) {
              unawaited(showReportSheet(context, scope, node));
            }
        }
      },
      // Opens just under the icon, as before the tap area grew.
      alignmentOffset: Offset(
        0,
        (s.metaLineHeight + s.moreButtonSize) / 2 - s.moreTapSize,
      ),
      builder: (context, toggle) => Semantics(
        button: true,
        label: scope.strings.actionMore,
        excludeSemantics: true,
        // The icon (with the ripple) sits in the top end corner of the
        // tap area; the rest of the area opens the menu too.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: toggle,
          child: Align(
            alignment: AlignmentDirectional.topEnd,
            child: SizedBox(
              width: s.moreIconSize,
              height: s.metaLineHeight,
              child: InkResponse(
                onTap: toggle,
                radius: s.moreButtonSize / 2,
                // Centred on the name line, even when taller than it.
                child: OverflowBox(
                  maxWidth: s.moreIconSize,
                  maxHeight: s.moreIconSize,
                  child: CommentsIconView(
                    s.icons.more,
                    size: s.moreIconSize,
                    color: s.metaText.color ?? s.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
