// A user's profile: avatar, names, comment count and history; a sheet, or a
// dialog on computers; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/errors.dart';
import '../data/models.dart';
import '../rendering/comment_body.dart';
import '../rendering/document.dart';
import '../state/comments_controller.dart';
import '../state/profile_controller.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import 'comment_tile.dart';
import 'comments_scope.dart';
import 'format.dart';
import 'list_parts.dart';
import 'skeleton.dart';

/// What is known about a user before their profile loads, so the top of the
/// sheet shows at once.
class ProfileSeed {
  const ProfileSeed({
    required this.id,
    this.name,
    this.username,
    this.smallAvatarUrl,
    this.mediumAvatarUrl,
  });

  final String id;
  final String? name;
  final String? username;
  final String? smallAvatarUrl;
  final String? mediumAvatarUrl;
}

/// The seed of the signed-in [user]'s own profile. Null when the site has no
/// profiles (its setting; the widget follows it too) or the id is unknown.
ProfileSeed? profileSeedOf(CommentsScope scope, ComntoUser? user) =>
    _profilesOpen(scope) ? ownProfileSeed(user) : null;

/// The seed of [user]'s own profile, whatever the site's setting: for the host,
/// which decides itself. Null when the id is unknown.
ProfileSeed? ownProfileSeed(ComntoUser? user) {
  final id = user?.id;
  if (id == null) return null;
  return ProfileSeed(
    id: id,
    name: user!.name,
    username: user.username,
    smallAvatarUrl: user.smallAvatarUrl,
    mediumAvatarUrl: user.mediumAvatarUrl,
  );
}

/// The seed of [author]'s profile. Null where there is no profile to open:
/// guests, members with no id, a site without profiles.
ProfileSeed? authorProfileSeed(CommentsScope scope, CommentAuthor author) {
  if (author is! MemberAuthor || author.id == null || !_profilesOpen(scope)) {
    return null;
  }
  return ProfileSeed(
    id: author.id!,
    name: author.name,
    username: author.username,
    smallAvatarUrl: author.smallAvatarUrl,
    mediumAvatarUrl: author.mediumAvatarUrl,
  );
}

bool _profilesOpen(CommentsScope scope) =>
    scope.controller.settings?.profilesEnabled ?? false;

/// The mention-tap handler for [CommentBody], or null when the site has
/// profiles turned off.
ValueChanged<MentionInline>? mentionTapFor(
  BuildContext context,
  CommentsScope scope, {
  int sheetsToClose = 1,
}) {
  if (!_profilesOpen(scope)) return null;
  return (mention) => unawaited(
    openMentionProfile(context, scope, mention, sheetsToClose: sheetsToClose),
  );
}

/// Opens [mention]'s profile at once, in its loading state, when the site has
/// profiles and the mention names a member. A user the server no longer knows
/// gets the sheet's "no longer available" state. Guests (no id) do nothing.
Future<void> openMentionProfile(
  BuildContext context,
  CommentsScope scope,
  MentionInline mention, {
  int sheetsToClose = 1,
}) {
  final id = mention.userId?.trim();
  if (id == null || id.isEmpty || !_profilesOpen(scope)) return Future.value();
  return showProfileSheet(
    context,
    scope,
    _mentionSeed(scope, mention, id),
    sheetsToClose: sheetsToClose,
  );
}

ProfileSeed _mentionSeed(
  CommentsScope scope,
  MentionInline mention,
  String id,
) {
  final author = _findMember(scope.controller.roots, id);
  return ProfileSeed(
    id: id,
    name: author?.name ?? mention.name,
    username: author?.username ?? mention.username,
    smallAvatarUrl: author?.smallAvatarUrl,
    mediumAvatarUrl: author?.mediumAvatarUrl,
  );
}

MemberAuthor? _findMember(List<CommentNode> nodes, String id) {
  for (final node in nodes) {
    if (!node.comment.isDeleted) {
      final author = node.author;
      if (author is MemberAuthor && author.id == id) return author;
    }
    final nested = _findMember(node.replies, id);
    if (nested != null) return nested;
  }
  return null;
}

Future<void> showProfileSheet(
  BuildContext context,
  CommentsScope scope,
  ProfileSeed seed, {
  int sheetsToClose = 1,
}) {
  final dialog = !menusOpenAsSheets(context);
  return showComntoPanel<void>(
    context: context,
    style: scope.style.sheetStyle,
    width: 480,
    passThrough: true,
    height: 640,
    builder: (_) => scope.around(
      ProfileSheet(seed: seed, sheetsToClose: sheetsToClose, dialog: dialog),
    ),
  );
}

/// Opens [author]'s profile when [child] is tapped: only members with an id,
/// where the site has profiles. Otherwise just [child].
class ProfileTap extends StatelessWidget {
  const ProfileTap({
    super.key,
    required this.author,
    required this.child,
    this.circle = false,
  });

  final CommentAuthor author;
  final Widget child;

  /// The ripple's shape around an avatar.
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final seed = authorProfileSeed(CommentsScope.of(context), author);
    if (seed == null) return child;
    return ProfileSeedTap(seed: seed, circle: circle, child: child);
  }
}

/// What opens [seed]'s profile, where the site has profiles; null where it
/// has none.
VoidCallback? profileOpener(
  BuildContext context,
  CommentsScope scope,
  ProfileSeed seed, {
  int sheetsToClose = 1,
}) {
  if (!_profilesOpen(scope)) return null;
  return () => unawaited(
    showProfileSheet(context, scope, seed, sheetsToClose: sheetsToClose),
  );
}

/// Opens [seed]'s profile when [child] is tapped, where the site has profiles.
/// Otherwise just [child].
class ProfileSeedTap extends StatelessWidget {
  const ProfileSeedTap({
    super.key,
    required this.seed,
    required this.child,
    this.circle = false,
    this.sheetsToClose = 1,
  });

  final ProfileSeed seed;
  final Widget child;

  /// The ripple's shape around an avatar.
  final bool circle;

  /// See [ProfileSheet.sheetsToClose].
  final int sheetsToClose;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final open = profileOpener(
      context,
      scope,
      seed,
      sheetsToClose: sheetsToClose,
    );
    if (open == null) return child;
    return Semantics(
      button: true,
      label: scope.strings.profileOpen(
        memberName(seed.name, seed.username, scope.strings),
      ),
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        customBorder: circle ? const CircleBorder() : null,
        child: child,
      ),
    );
  }
}

class ProfileSheet extends StatefulWidget {
  const ProfileSheet({
    super.key,
    required this.seed,
    required this.dialog,
    this.sheetsToClose = 1,
  });

  final ProfileSeed seed;

  /// Shown in a dialog, which sets the height and has a close button.
  final bool dialog;

  /// How many sheets "View comment" closes, this one included, so that what the
  /// host opens is not behind any of them.
  final int sheetsToClose;

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  UserProfileList? _list;
  bool _moreScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_list != null) return;
    _list = UserProfileList(
      client: CommentsScope.of(context).controller.client,
      userId: widget.seed.id,
    );
    unawaited(_list!.load());
  }

  @override
  void dispose() {
    _list?.dispose();
    super.dispose();
  }

  void _nearEnd() {
    final list = _list!;
    if (_moreScheduled || !list.hasMore || list.loading || list.error != null) {
      return;
    }
    _moreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _moreScheduled = false;
      if (mounted) unawaited(list.load());
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final sheet = s.sheetStyle;
    final dialog = widget.dialog;
    return ComntoListSheet(
      style: sheet,
      // Fixed, so the sheet does not move as the history loads.
      heightFactor: 0.85,
      dialog: dialog,
      hiddenTitle: scope.strings.profileTitle,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (dialog)
            ComntoSheetHeader(
              style: sheet,
              title: scope.strings.profileTitle,
              closeLabel: scope.strings.close,
            ),
          Expanded(
            child: ListenableBuilder(
              // Own profile: an edit in the account settings shows at once.
              listenable: Listenable.merge([
                _list,
                scope.controller.client.currentUser,
              ]),
              builder: (context, _) => _body(context, scope, scroll),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    CommentsScope scope,
    ScrollController? scroll,
  ) {
    final s = scope.style;
    final strings = scope.strings;
    final list = _list!;
    final person = _Person.of(widget.seed, list.profile, scope);
    final top = _ProfileTop(person: person);
    final padding = EdgeInsets.symmetric(horizontal: s.sheetStyle.padding);
    // The top, then a status centred in the room left under it.
    Widget status(List<Widget> above, Widget message) => CustomScrollView(
      controller: scroll,
      slivers: [
        SliverPadding(
          padding: padding,
          sliver: SliverList.list(children: above),
        ),
        SliverStatusFill(
          bottom: s.sheetStyle.padding,
          child: Padding(padding: padding, child: message),
        ),
        SliverPadding(padding: EdgeInsets.only(bottom: s.sheetStyle.padding)),
      ],
    );
    final topGap = Padding(
      padding: EdgeInsets.only(bottom: s.sectionGap),
      child: top,
    );
    if (!list.loaded) {
      if (list.error?.code == ComntoErrorCode.notFound) {
        // A deleted or unknown user: no history and nothing to retry.
        return status([
          topGap,
        ], CommentsMessage(icon: s.icons.person, title: strings.profileGone));
      }
      if (list.error != null) {
        return status(
          [topGap],
          CommentsMessage(
            icon: s.icons.error,
            title: strings.profileErrorTitle,
            text: loadErrorText(list.error, strings),
            action: strings.retry,
            onAction: list.load,
          ),
        );
      }
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: Padding(
            padding: padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: s.sectionGap,
              children: [top, const _HistorySkeleton()],
            ),
          ),
        ),
      );
    }
    final rows = list.rows;
    final footer = list.hasMore ? 1 : 0;
    if (rows.isEmpty && footer == 0) {
      return status([
        topGap,
        _RecentHeading(count: list.profile!.commentsCount),
      ], CommentsMessage(icon: s.icons.empty, title: strings.profileEmpty));
    }
    // The top, the "Recent comments" line, then the rows. All of it
    // scrolls: a long history needs the room.
    return ListView.builder(
      controller: scroll,
      padding: padding.copyWith(bottom: s.sheetStyle.padding),
      itemCount: 2 + rows.length + footer,
      itemBuilder: (context, i) {
        if (i == 0) return topGap;
        if (i == 1) {
          return _RecentHeading(count: list.profile!.commentsCount);
        }
        final index = i - 2;
        if (index >= rows.length - 3) _nearEnd();
        if (index < rows.length) {
          return Padding(
            padding: const EdgeInsets.only(bottom: ComntoScale.space3),
            child: _HistoryRow(
              row: rows[index],
              person: person,
              sheetsToClose: widget.sheetsToClose,
            ),
          );
        }
        return PagedListFooter(
          failed: list.error != null,
          failedText: strings.listMoreFailed,
          onRetry: list.load,
        );
      },
    );
  }
}

/// Who the sheet shows: the newest of what is known. For the signed-in user
/// that is the account, so an edit shows without a reload.
class _Person {
  const _Person({
    required this.name,
    required this.username,
    required this.smallAvatarUrl,
    required this.mediumAvatarUrl,
  });

  factory _Person.of(
    ProfileSeed seed,
    UserProfile? profile,
    CommentsScope scope,
  ) {
    final own = scope.controller.client.currentUser.value;
    if (own != null && own.id == seed.id) {
      return _Person(
        name: own.name,
        username: own.username,
        smallAvatarUrl: own.smallAvatarUrl,
        mediumAvatarUrl: own.mediumAvatarUrl,
      );
    }
    return _Person(
      name: profile?.name ?? seed.name,
      username: profile?.username ?? seed.username,
      smallAvatarUrl: profile?.smallAvatarUrl ?? seed.smallAvatarUrl,
      mediumAvatarUrl: profile?.mediumAvatarUrl ?? seed.mediumAvatarUrl,
    );
  }

  final String? name;
  final String? username;
  final String? smallAvatarUrl;
  final String? mediumAvatarUrl;
}

class _ProfileTop extends StatelessWidget {
  const _ProfileTop({required this.person});

  final _Person person;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final username = person.username;
    return Row(
      spacing: ComntoScale.space3,
      children: [
        PersonAvatar.member(
          url: person.mediumAvatarUrl ?? person.smallAvatarUrl,
          name: person.name ?? username,
          size: ComntoScale.avatarLarge,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                memberName(person.name, username, scope.strings),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: s.sheetStyle.titleStyle,
              ),
              if (username != null && username.trim().isNotEmpty)
                Text(
                  isolate('@$username'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: s.metaText,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentHeading extends StatelessWidget {
  const _RecentHeading({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final strings = scope.strings;
    return Padding(
      padding: const EdgeInsets.only(bottom: ComntoScale.space3),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: ComntoScale.space2,
        children: [
          Semantics(
            header: true,
            child: Text(
              strings.profileRecentComments,
              style: s.nameText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: ComntoScale.space2,
            children: [
              CommentsIconView(
                s.icons.commentsCount,
                size: s.actionIconSize,
                color: s.textMuted,
              ),
              Flexible(
                child: Text(strings.commentsCount(count), style: s.metaText),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The "Recent comments" line and three [_HistoryRow]s, while loading.
class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    Widget bar(double width, double height) =>
        SkeletonBlock(style: s, width: width, height: height);
    return SkeletonFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // As _RecentHeading.
          Padding(
            padding: const EdgeInsets.only(bottom: ComntoScale.space3),
            child: SizedBox(
              height: s.metaLineHeight,
              child: Row(children: [bar(96, 12), const Spacer(), bar(72, 10)]),
            ),
          ),
          for (final lines in const [
            [0.9, 0.5],
            [0.7],
            [0.85, 0.6],
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: ComntoScale.space3),
              child: Container(
                padding: const EdgeInsets.all(ComntoScale.space3),
                decoration: BoxDecoration(
                  border: Border.all(color: s.border),
                  borderRadius: BorderRadius.circular(ComntoScale.radiusField),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // The topic's title and the line under it.
                    SizedBox(
                      height: s.bodyLineHeight,
                      child: Row(
                        spacing: ComntoScale.space2,
                        children: [
                          bar(s.actionIconSize, s.actionIconSize),
                          bar(120, 12),
                        ],
                      ),
                    ),
                    Divider(
                      height: ComntoScale.space6,
                      thickness: 1,
                      color: s.border,
                    ),
                    Row(
                      spacing: s.avatarGap,
                      children: [
                        SkeletonBlock.circle(style: s, size: s.rootAvatar),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonLine(
                              style: s,
                              lineHeight: s.metaLineHeight,
                              width: 80,
                            ),
                            SkeletonLine(
                              style: s,
                              lineHeight: s.metaLineHeight,
                              width: 56,
                              height: 10,
                            ),
                          ],
                        ),
                      ],
                    ),
                    SizedBox(height: s.bodyTop),
                    for (final f in lines)
                      SkeletonLine(
                        style: s,
                        lineHeight: s.bodyLineHeight,
                        widthFactor: f,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// As in the web widget: the topic's title, a line, then the comment. Without
/// a title, only the comment.
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.row,
    required this.person,
    required this.sheetsToClose,
  });

  final ProfileRow row;
  final _Person person;
  final int sheetsToClose;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final comment = row.item.comment;
    final topic = row.item.topic;
    final document = row.document;
    final onOpen = scope.onOpenComment;
    void openComment() {
      // The host decides where this goes, and its screen should not open
      // behind the sheet.
      final navigator = Navigator.of(context);
      for (var i = 0; i < sheetsToClose; i++) {
        navigator.pop();
      }
      unawaited(Future<void>.sync(() => onOpen!(topic!, comment.id)));
    }

    final canOpen = onOpen != null && topic != null && document != null;
    final card = _card(context, scope, canOpen ? openComment : null);
    // With a remote the whole comment is one stop, so Down moves through the
    // history and the sheet scrolls with it; OK is "View comment".
    if (!remoteNavigation(context)) return card;
    return FocusTintRow(
      tint: s.focusTint,
      radius: BorderRadius.circular(ComntoScale.radiusField),
      onActivate: canOpen ? openComment : null,
      child: card,
    );
  }

  Widget _card(
    BuildContext context,
    CommentsScope scope,
    VoidCallback? openComment,
  ) {
    final s = scope.style;
    final strings = scope.strings;
    final comment = row.item.comment;
    final topic = row.item.topic;
    final title = topic?.title?.trim();
    final document = row.document;
    final remote = remoteNavigation(context);
    final chevron = remote && openComment != null
        ? CommentsIconView(
            s.icons.next,
            size: s.actionIconSize,
            color: s.textMuted,
          )
        : null;
    final hasTitle = title != null && title.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(ComntoScale.space3),
      decoration: BoxDecoration(
        border: Border.all(color: s.border),
        borderRadius: BorderRadius.circular(ComntoScale.radiusField),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null && title.isNotEmpty) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ComntoScale.space2,
              children: [
                CommentsIconView(
                  s.icons.topic,
                  size: s.actionIconSize,
                  color: s.textMuted,
                ),
                Expanded(child: Text(title, style: s.bodyText)),
                ?chevron,
              ],
            ),
            Divider(height: ComntoScale.space6, thickness: 1, color: s.border),
          ],
          Row(
            spacing: s.avatarGap,
            children: [
              PersonAvatar.member(
                url: person.smallAvatarUrl,
                name: person.name ?? person.username,
                size: s.rootAvatar,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      memberName(person.name, person.username, strings),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: s.nameText,
                    ),
                    Text(
                      relativeTime(comment.createdAt, scope.now(), strings),
                      style: s.metaText,
                    ),
                  ],
                ),
              ),
              if (!hasTitle) ?chevron,
            ],
          ),
          SizedBox(height: s.bodyTop),
          if (document == null)
            Text(
              strings.profileDeletedComment,
              style: s.bodyText.copyWith(
                color: s.textMuted,
                fontStyle: FontStyle.italic,
              ),
            )
          else
            CommentBody(
              document: document,
              style: scope.bodyStyle,
              strings: strings,
              direction: scope.direction,
              onOpenLink: scope.onOpenLink,
              onOpenImage: scope.onOpenImage,
              onTapMention: mentionTapFor(
                context,
                scope,
                sheetsToClose: sheetsToClose + 1,
              ),
              // With a remote a comment here is one stop under its topic
              // and author, so its image takes a third of the screen, as in
              // the list, to be seen whole with them.
              imageMaxHeight: remoteNavigation(context)
                  ? math.min(
                      scope.bodyStyle.imageMaxHeight,
                      MediaQuery.sizeOf(context).height / 3,
                    )
                  : null,
            ),
          if (openComment != null && !remote) ...[
            SizedBox(
              height: (s.actionsTop - s.actionTapTop).clamp(
                0.0,
                double.infinity,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ActionButton(
                icon: s.icons.viewComment,
                label: strings.profileViewComment,
                color: s.link,
                bold: true,
                onTap: openComment,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
