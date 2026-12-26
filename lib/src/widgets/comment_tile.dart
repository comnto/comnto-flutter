// One comment of the list: avatar, name, time, body, actions; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/errors.dart';
import '../data/models.dart';
import '../rendering/comment_body.dart';
import '../state/comments_controller.dart';
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import 'comments_scope.dart';
import 'comments_style.dart';
import 'format.dart';
import 'initial_letter.dart';
import 'list_composer.dart' show showEditSheet;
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

/// How a [CommentTile] is shown.
enum CommentTileMode {
  /// In the list, every part its own control.
  list,

  /// In the list with a remote: one stop for the whole comment (the caller
  /// makes it one), counts as plain text, the body cut short.
  card,

  /// Opened with a remote: the whole body, its links and spoilers reachable,
  /// and the actions (with ⋯) in one row.
  opened,
}

/// Whole lines of body text a [CommentTileMode.card] shows.
const cardBodyLines = 5;

/// With a remote, the height of a focused action button's fill: smaller than
/// its tap area, so it does not touch the text above.
const remoteFillHeight = 36.0;

/// With a remote, the opened comment's extra room above its text and above
/// its buttons (the same on both, to keep the spacing balanced).
const remoteOpenedGap = ComntoScale.space1;

class CommentTile extends StatelessWidget {
  const CommentTile({
    super.key,
    required this.node,
    this.mode = CommentTileMode.list,
    this.firstAction,
    this.readingStart,
    this.reading,
  });

  final CommentNode node;
  final CommentTileMode mode;

  /// The first action's focus node, for [CommentTileMode.opened]: it takes
  /// the focus when the comment opens.
  final FocusNode? firstAction;

  /// With a remote, on the opened comment's top row.
  final FocusNode? readingStart;
  final ValueListenable<bool>? reading;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final size = mode == CommentTileMode.list
        ? s.avatarSize(node.indentDepth)
        : s.rootAvatar;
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
    if (mode != CommentTileMode.list) return _remote(context, scope);
    final textInset = EdgeInsetsDirectional.only(start: s.avatarGap);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (mode == CommentTileMode.list)
              ProfileTap(
                author: node.author,
                circle: true,
                child: CommentAvatar(author: node.author, size: size),
              )
            else
              // With a remote the profile is in the ⋯ menu.
              CommentAvatar(author: node.author, size: size),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: textInset,
                    // With a remote the name is not a stop of its own: the
                    // profile is in the ⋯ menu.
                    child: mode == CommentTileMode.list
                        ? _Meta(node: node)
                        : ExcludeFocus(child: _Meta(node: node)),
                  ),
                  SizedBox(
                    height:
                        s.bodyTop +
                        (mode == CommentTileMode.opened ? remoteOpenedGap : 0),
                  ),
                  Padding(
                    padding: textInset,
                    child: switch (mode) {
                      CommentTileMode.list => _Body(node: node),
                      CommentTileMode.card => _CardBody(node: node),
                      CommentTileMode.opened => _Body(node: node, stops: true),
                    },
                  ),
                  if (mode == CommentTileMode.card) ...[
                    SizedBox(height: s.actionsTop),
                    Padding(
                      padding: textInset,
                      child: _Counts(node: node),
                    ),
                  ] else ...[
                    SizedBox(
                      height:
                          (s.actionsTop - s.actionTapTop).clamp(
                            0.0,
                            double.infinity,
                          ) +
                          (mode == CommentTileMode.opened
                              ? remoteOpenedGap
                              : 0),
                    ),
                    _Actions(
                      node: node,
                      opened: mode == CommentTileMode.opened,
                      firstAction: firstAction,
                    ),
                  ],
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
        if (mode == CommentTileMode.list)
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

  /// With a remote: the avatar beside the name and time, and everything
  /// else (body, counts or buttons) under them at the comment's full width,
  /// as TV apps lay comments out in a narrow column. Replies are laid out the
  /// same way and at the same size, since a remote shows one level at a time.
  Widget _remote(BuildContext context, CommentsScope scope) {
    final s = scope.style;
    final failure = node.failure;
    final opened = mode == CommentTileMode.opened;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            // The profile is in the ⋯ menu, and the name is not a stop. The
            // avatar lines up with Like, so Down from it goes there.
            _ReadingStart(
              node: opened ? readingStart : null,
              shown: reading,
              child: CommentAvatar(author: node.author, size: s.rootAvatar),
            ),
            SizedBox(width: s.avatarGap),
            Expanded(
              child: ExcludeFocus(child: _Meta(node: node)),
            ),
          ],
        ),
        SizedBox(height: s.bodyTop + (opened ? remoteOpenedGap : 0)),
        if (opened) _Body(node: node, stops: true) else _CardBody(node: node),
        if (!opened) ...[
          SizedBox(height: s.actionsTop),
          _Counts(node: node),
        ] else ...[
          SizedBox(
            height:
                (s.actionsTop - s.actionTapTop).clamp(0.0, double.infinity) +
                remoteOpenedGap,
          ),
          // The row lines its first icon up with the text after an avatar's
          // gap; here the text starts at the edge.
          Transform.translate(
            offset: Offset(rtl ? s.avatarGap : -s.avatarGap, 0),
            child: _Actions(node: node, opened: true, firstAction: firstAction),
          ),
        ],
        if (node.copied case final copied?)
          Text(switch (copied) {
            CopiedFromComment.link => scope.strings.actionLinkCopied,
            CopiedFromComment.text => scope.strings.actionTextCopied,
          }, style: s.metaText),
        if (failure != null)
          Text(
            failureMessage(failure, scope.strings),
            style: s.metaText.copyWith(color: s.danger),
          ),
      ],
    );
  }
}

/// Asks "Are you sure?" before a delete, as the web widget does, with Delete
/// and Cancel. True for Delete.
Future<bool> confirmDelete(BuildContext context, CommentsScope scope) async {
  final strings = scope.strings;
  final style = scope.style.sheetStyle;
  final dialog = !menusOpenAsSheets(context);
  final remote = remoteNavigation(context);
  ComntoSheetButton delete(BuildContext context) => ComntoSheetButton(
    key: const ValueKey('confirm-delete'),
    style: style,
    label: strings.delete,
    dangerFilled: true,
    onPressed: () => Navigator.of(context).pop(true),
  );
  ComntoSheetButton cancel(BuildContext context) => ComntoSheetButton(
    style: style,
    label: strings.cancel,
    outlined: true,
    onPressed: () => Navigator.of(context).pop(false),
  );
  final confirmed = await showComntoPanel<bool>(
    context: context,
    style: style,
    width: 360,
    builder: (context) => ComntoSheet(
      style: style,
      handle: !dialog,
      title: strings.confirmSure,
      closeLabel: strings.close,
      body: const SizedBox.shrink(),
      actions: [
        if (remote)
          // Cancel first, and the first focus (destructive buttons never take
          // it), so a repeated OK cannot delete.
          ComntoButtonPair(first: cancel(context), second: delete(context))
        else ...[
          delete(context),
          cancel(context),
        ],
      ],
    ),
  );
  return confirmed ?? false;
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
    return switch (author) {
      MemberAuthor() => PersonAvatar.member(
        url: author.smallAvatarUrl,
        name: author.name ?? author.username,
        size: size,
      ),
      _ => PersonAvatar(url: null, size: size),
    };
  }
}

const avatarFadeDuration = Duration(milliseconds: 150);

/// Replaces the network image of every [PersonAvatar] in tests.
@visibleForTesting
ImageProvider Function(String url)? debugAvatarImage;

/// A person's picture. Without one: a guest (or a deleted comment, or no one
/// signed in) gets the person icon on a plain circle; a member gets their
/// initial on [CommentsStyle.memberAvatar], so the two never look alike.
class PersonAvatar extends StatelessWidget {
  /// A guest, a deleted comment's author, or no one signed in.
  const PersonAvatar({
    super.key,
    required this.url,
    required this.size,
    this.style,
  }) : member = false,
       name = null;

  /// A signed-up member; [name] gives the initial.
  const PersonAvatar.member({
    super.key,
    required this.url,
    required this.name,
    required this.size,
    this.style,
  }) : member = true;

  final String? url;
  final double size;
  final bool member;

  /// The member's display name, else username.
  final String? name;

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

  /// No picture, or one that failed.
  Widget _fallback(CommentsStyle s) {
    if (!member) {
      return DecoratedBox(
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
    final initial = avatarInitial(name);
    return DecoratedBox(
      decoration: BoxDecoration(color: s.memberAvatar, shape: BoxShape.circle),
      child: Center(
        child: initial == null
            ? CommentsIconView(
                s.icons.person,
                size: size * 0.6,
                color: s.onMemberAvatar,
              )
            : InitialLetter(
                initial,
                style: TextStyle(
                  color: s.onMemberAvatar,
                  // Large enough that a small Arabic alef with hamza (أ) is
                  // not read as a Latin "i".
                  fontSize: size * 0.55,
                  height: 1,
                  fontWeight: s.strongWeight,
                ),
              ),
      ),
    );
  }
}

/// The signed-in [user]'s avatar; the guest one when no one is signed in.
Widget userAvatar(ComntoUser? user, double size, {bool medium = false}) =>
    user == null
    ? PersonAvatar(url: null, size: size)
    : PersonAvatar.member(
        url: medium
            ? user.mediumAvatarUrl ?? user.smallAvatarUrl
            : user.smallAvatarUrl,
        name: user.name ?? user.username,
        size: size,
      );

final _letterOrDigit = RegExp(r'^[\p{L}\p{N}]', unicode: true);

/// The first letter or digit of [name], whole (a user-perceived character, so
/// emoji, combining marks and surrogate pairs are never cut), upper-cased
/// where that stays one character. Symbols, emoji, punctuation and spaces
/// are skipped; null when nothing is left.
@visibleForTesting
String? avatarInitial(String? name) {
  if (name == null) return null;
  for (final c in name.characters) {
    if (!_letterOrDigit.hasMatch(c)) continue;
    final upper = c.toUpperCase();
    return upper.characters.length == 1 ? upper : c;
  }
  return null;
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
  const _Body({
    required this.node,
    this.stops = false,
    this.textOnly = false,
    this.maxLines,
  });

  final CommentNode node;

  /// [CommentBody.maxLines].
  final int? maxLines;

  /// Without the images ([CommentBody.textOnly]).
  final bool textOnly;

  /// Links, mentions, spoilers and images as focus stops (remote).
  final bool stops;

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
      focusFill: stops ? s.focusFill : null,
      onFocusFill: s.onFocusFill,
      focusBorder: s.focusBorder,
      textOnly: textOnly,
      maxLines: maxLines,
    );
  }
}

/// The body's text, at most [cardBodyLines] whole lines ending in "…" when
/// there is more, and its first image whole below it, no taller than a third
/// of the screen (a cut picture says nothing; a few lines of text do). Not
/// interactive: the card around it opens the comment.
class _CardBody extends StatelessWidget {
  const _CardBody({required this.node});

  final CommentNode node;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final document = node.document;
    if (document == null) return const SizedBox.shrink();
    final text = CommentBody.hasText(document);
    final image = document.images.isEmpty
        ? null
        : CommentFirstImage(
            document: document,
            style: scope.bodyStyle,
            strings: scope.strings,
            maxHeight: math.min(
              scope.bodyStyle.imageMaxHeight,
              MediaQuery.sizeOf(context).height / 3,
            ),
          );
    return IgnorePointer(
      child: ExcludeFocus(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: scope.bodyStyle.paragraphSpacing,
          children: [
            if (text)
              _Body(node: node, textOnly: true, maxLines: cardBodyLines),
            // Alone, as far below the name as a first line of text would be.
            if (image != null)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  top: text ? 0 : scope.bodyStyle.leadingImageOffset,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: image,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Likes, dislikes and replies as plain text, for a card.
class _Counts extends StatelessWidget {
  const _Counts({required this.node});

  final CommentNode node;

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    final votes = node.votes;
    Widget count(CommentsIcon icon, int n) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: s.actionIconGap,
      children: [
        CommentsIconView(icon, size: s.actionIconSize, color: s.textMuted),
        Text(compactCount(n), style: s.actionText.copyWith(color: s.textMuted)),
      ],
    );
    // Its own height, not a button row's: the space under the counts is the
    // card's padding, and matches the space above the name.
    return Wrap(
      spacing: s.actionGap + 2 * s.actionPadding,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        count(
          votes.userVote == Vote.up ? s.icons.liked : s.icons.like,
          votes.upvotes,
        ),
        count(
          votes.userVote == Vote.down ? s.icons.disliked : s.icons.dislike,
          votes.downvotes,
        ),
        if (node.repliesCount > 0) count(s.icons.reply, node.repliesCount),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.node, this.opened = false, this.firstAction});

  final CommentNode node;

  /// With a remote: ⋯ joins the row, and [firstAction] goes on Like.
  final bool opened;
  final FocusNode? firstAction;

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
            focusNode: firstAction,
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
          if (!controller.topicClosed && !scope.readOnly)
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
          if (opened) _MoreButton(node: node, inRow: true),
        ],
      ),
    );
    if (hang > 0) {
      row = Transform.translate(
        offset: Offset(rtl ? hang : -hang, 0),
        child: row,
      );
    }
    // With a remote the row remembers its last button.
    return opened ? RemoteFocusGroup(initial: firstAction, child: row) : row;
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
    this.focusNode,
  });

  final CommentsIcon icon;

  /// Beside the icon; none for an icon alone.
  final String? label;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final bool? selected;
  final bool bold;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    // With a remote the focused button fills, its icon and text turned to
    // the colour on the fill.
    if (!remoteNavigation(context)) return _button(context, lit: false);
    return FocusLit(builder: (context, lit) => _button(context, lit: lit));
  }

  Widget _button(BuildContext context, {required bool lit}) {
    final s = CommentsScope.of(context).style;
    final remote = remoteNavigation(context);
    final color = lit ? s.onFocusFill : this.color;
    final label = this.label;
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
        focusNode: focusNode,
        // With a remote the fill is drawn below, smaller than the tap area.
        focusColor: remote ? Colors.transparent : null,
        // An icon alone stays a circle; a labelled button follows the
        // host's button radius.
        borderRadius: label == null
            ? BorderRadius.circular(s.actionTapSize / 2)
            : buttonRadiusFor(s.buttonRadius, s.actionTapSize),
        child: remote
            ? _remoteFill(s, lit, _content(s, color, label))
            : _content(s, color, label),
      ),
    );
  }

  /// [content] over the remote's focus fill: [remoteFillHeight] high, a
  /// circle for an icon alone, centred in the tap area.
  Widget _remoteFill(CommentsStyle s, bool lit, Widget content) {
    if (!lit) return content;
    final fill = DecoratedBox(
      decoration: BoxDecoration(
        color: s.focusFill,
        borderRadius: label == null
            ? BorderRadius.circular(remoteFillHeight / 2)
            : buttonRadiusFor(s.buttonRadius, remoteFillHeight),
      ),
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: label == null
              ? Center(
                  child: SizedBox.square(
                    dimension: remoteFillHeight,
                    child: fill,
                  ),
                )
              : Center(
                  child: SizedBox(
                    height: remoteFillHeight,
                    width: double.infinity,
                    child: fill,
                  ),
                ),
        ),
        content,
      ],
    );
  }

  Widget _content(CommentsStyle s, Color color, String? label) {
    return ConstrainedBox(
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
            // An icon alone sits in the middle of its tap area (and of
            // a remote's focus fill).
            mainAxisAlignment: label == null
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              CommentsIconView(icon, size: s.actionIconSize, color: color),
              if (label != null) ...[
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
            ],
          ),
        ),
      ),
    );
  }
}

enum _MoreAction { edit, profile, votes, copy, share, delete, report }

class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.node, this.inRow = false});

  final CommentNode node;

  /// An action button at the end of the actions row (remote), rather than
  /// the icon in the comment's top end corner.
  final bool inRow;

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

  List<_MoreAction> _actions(CommentsScope scope, {required bool remote}) => [
    // As in the web widget: edit for the author, delete for the author and
    // the site's moderators.
    if (!scope.readOnly && scope.controller.canEdit(node)) _MoreAction.edit,
    if (_profile(scope) != null) _MoreAction.profile,
    if (node.votes.upvotes + node.votes.downvotes > 0) _MoreAction.votes,
    // A TV has nowhere to paste and usually nothing to share to.
    if (!remote && (node.document?.plainText().isNotEmpty ?? false))
      _MoreAction.copy,
    if (!remote && scope.controller.shareLink(node) != null) _MoreAction.share,
    if (scope.controller.canDelete(node)) _MoreAction.delete,
    // The server refuses a report on one's own comment.
    if (!scope.controller.isOwn(node)) _MoreAction.report,
  ];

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
    final actions = _actions(scope, remote: remoteNavigation(context));
    // Not expected: Edit or Report is always there.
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
            _MoreAction.edit => CommentsMenuItem(
              value: action,
              label: strings.edit,
              icon: s.icons.edit,
            ),
            _MoreAction.delete => CommentsMenuItem(
              value: action,
              label: strings.delete,
              icon: s.icons.delete,
              color: s.danger,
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
          case _MoreAction.edit:
            if (context.mounted) {
              unawaited(showEditSheet(context, scope, node));
            }
          case _MoreAction.delete:
            if (!context.mounted) return;
            if (await confirmDelete(context, scope)) {
              await scope.controller.deleteComment(node);
              // With a remote the deleted comment was the open one, and its
              // buttons are gone with it: close it, as Back would, so the
              // focus lands on its place in the view under it.
              final remote = scope.remote;
              if (node.comment.isDeleted && remote?.opened == node) {
                remote!.back();
              }
            }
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
      builder: (context, toggle) => inRow
          ? ActionButton(
              icon: s.icons.more,
              label: null,
              color: s.text,
              semanticLabel: scope.strings.actionMore,
              onTap: toggle,
            )
          : Semantics(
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

/// [node] on [child] while [shown] says so.
class _ReadingStart extends StatelessWidget {
  const _ReadingStart({
    required this.node,
    required this.shown,
    required this.child,
  });

  final FocusNode? node;
  final ValueListenable<bool>? shown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final node = this.node;
    final shown = this.shown;
    if (node == null || shown == null) return child;
    return ValueListenableBuilder(
      valueListenable: shown,
      child: child,
      builder: (context, on, child) =>
          on ? Focus(focusNode: node, child: child!) : child!,
    );
  }
}
