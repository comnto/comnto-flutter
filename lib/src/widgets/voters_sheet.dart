// Who voted on a comment: a sheet with two tabs, or a dialog on computers;
// internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/client.dart';
import '../data/models.dart';
import '../state/comments_controller.dart';
import '../state/voters_controller.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import 'comment_tile.dart';
import 'comments_scope.dart';
import 'format.dart';
import 'list_parts.dart';
import 'profile_sheet.dart';
import 'skeleton.dart';

Future<void> showVotersSheet(
  BuildContext context,
  CommentsScope scope,
  CommentNode node,
) {
  final dialog = !menusOpenAsSheets(context);
  return showComntoPanel<void>(
    context: context,
    style: scope.style.sheetStyle,
    // The profile's size, so the two match.
    height: 640,
    passThrough: true,
    builder: (_) => scope.around(
      VotersSheet(client: scope.controller.client, node: node, dialog: dialog),
    ),
  );
}

class VotersSheet extends StatefulWidget {
  const VotersSheet({
    super.key,
    required this.client,
    required this.node,
    required this.dialog,
  });

  final ComntoClient client;
  final CommentNode node;

  /// Shown in a dialog, which sets the height and has no drag handle.
  final bool dialog;

  @override
  State<VotersSheet> createState() => _VotersSheetState();
}

class _VotersSheetState extends State<VotersSheet>
    with SingleTickerProviderStateMixin {
  // Here and not in the tabs: a tab's state goes when it is swiped away, and
  // what it loaded should stay.
  late final VotersList _up;
  late final VotersList _down;
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    final votes = widget.node.votes;
    VotersList list(Vote vote, int count) => VotersList(
      client: widget.client,
      commentId: widget.node.id,
      vote: vote,
      count: count,
    );
    _up = list(Vote.up, votes.upvotes);
    _down = list(Vote.down, votes.downvotes);
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: votes.upvotes == 0 && votes.downvotes > 0 ? 1 : 0,
    )..addListener(_tabChanged);
  }

  void _tabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabs.dispose();
    _up.dispose();
    _down.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final strings = scope.strings;
    final sheet = s.sheetStyle;
    // From the theme, so the host's font family stays.
    final label = Theme.of(context).textTheme.titleSmall
        ?.merge(s.menuText)
        .copyWith(fontWeight: s.strongWeight);
    // An icon and a count; screen readers get the word.
    Widget tab(CommentsIcon icon, String word, int count) {
      final shown = compactCount(count);
      return Tab(
        // Taller than a row once large text needs it.
        height: math.max(
          s.sheetRowHeight,
          MediaQuery.textScalerOf(context).scale(s.menuFontSize) * 1.5 + 8,
        ),
        child: Semantics(
          label: '$word $shown',
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: ComntoScale.space2,
            children: [
              CommentsIconView(icon, size: s.sheetRowIconSize),
              Text(shown),
            ],
          ),
        ),
      );
    }

    return ComntoListSheet(
      style: sheet,
      // Fixed and the profile's height, so the sheet does not move when the
      // tab or the list changes. A
      // share of the screen, not a width-dependent size.
      heightFactor: 0.85,
      dialog: widget.dialog,
      hiddenTitle: strings.votesTitle,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.dialog)
            ComntoSheetHeader(
              style: sheet,
              title: strings.votesTitle,
              closeLabel: strings.close,
            ),
          RemoteTabsIf(
            controller: _tabs,
            child: TabBar(
              controller: _tabs,
              labelColor: s.text,
              unselectedLabelColor: s.textMuted,
              indicatorColor: s.link,
              dividerColor: s.border,
              labelStyle: label,
              unselectedLabelStyle: label,
              tabs: [
                tab(s.icons.like, strings.votesUp, _up.count),
                tab(s.icons.dislike, strings.votesDown, _down.count),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              // The sheet's controller follows one list at a time: both
              // tabs are built while swiping between them.
              children: [
                _VotersTab(
                  key: const PageStorageKey('up'),
                  list: _up,
                  scroll: _tabs.index == 0 ? scroll : null,
                ),
                _VotersTab(
                  key: const PageStorageKey('down'),
                  list: _down,
                  scroll: _tabs.index == 1 ? scroll : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VotersTab extends StatefulWidget {
  const _VotersTab({super.key, required this.list, required this.scroll});

  final VotersList list;
  final ScrollController? scroll;

  @override
  State<_VotersTab> createState() => _VotersTabState();
}

class _VotersTabState extends State<_VotersTab> {
  bool _moreScheduled = false;

  @override
  void initState() {
    super.initState();
    final list = widget.list;
    if (!list.loaded && !list.loading) unawaited(list.load());
  }

  /// Asks for the next page after this frame (not while building).
  void _nearEnd() {
    final list = widget.list;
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
    final list = widget.list;
    return ListenableBuilder(
      listenable: list,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final strings = scope.strings;
    final list = widget.list;
    Widget message(Widget child) =>
        Center(child: SingleChildScrollView(child: child));
    if (!list.loaded) {
      if (list.error == null) return const _VotersSkeleton();
      return message(
        CommentsMessage(
          icon: s.icons.error,
          title: strings.votesErrorTitle,
          text: loadErrorText(list.error, strings),
          action: strings.retry,
          onAction: list.load,
        ),
      );
    }
    if (list.voters.isEmpty && !list.hasMore) {
      return message(
        CommentsMessage(icon: s.icons.like, title: strings.votesEmpty),
      );
    }
    return ListView.builder(
      controller: widget.scroll,
      primary: false,
      padding: const EdgeInsets.symmetric(vertical: ComntoScale.space2),
      itemCount: list.voters.length + (list.hasMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= list.voters.length - 3) _nearEnd();
        if (i < list.voters.length) return _VoterRow(voter: list.voters[i]);
        return PagedListFooter(
          failed: list.error != null,
          failedText: strings.votesMoreFailed,
          onRetry: list.load,
        );
      },
    );
  }
}

class _VoterRow extends StatelessWidget {
  const _VoterRow({required this.voter});

  final CommentVoter voter;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final username = voter.username;
    final id = voter.id;
    final Widget person = Container(
      constraints: BoxConstraints(minHeight: s.sheetRowHeight),
      padding: EdgeInsets.symmetric(
        horizontal: s.sheetStyle.padding,
        vertical: ComntoScale.space1,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: ComntoScale.space3,
        children: [
          PersonAvatar.member(
            url: voter.smallAvatarUrl,
            name: voter.name ?? username,
            size: s.sheetAvatar,
          ),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  memberName(voter.name, username, scope.strings),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: s.nameText.copyWith(height: 1.4),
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
      ),
    );
    // With a remote the whole row is one stop: a row as wide as the sheet is
    // what the tabs above it move down to.
    if (remoteNavigation(context)) {
      return FocusTintRow(
        tint: s.focusTint,
        onActivate: id == null
            ? null
            : profileOpener(
                context,
                scope,
                ProfileSeed(
                  id: id,
                  name: voter.name,
                  username: username,
                  smallAvatarUrl: voter.smallAvatarUrl,
                  mediumAvatarUrl: voter.mediumAvatarUrl,
                ),
                sheetsToClose: 2,
              ),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: person,
        ),
      );
    }
    // Avatar and names only, not the empty end of the row.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: id == null
          ? person
          : ProfileSeedTap(
              seed: ProfileSeed(
                id: id,
                name: voter.name,
                username: username,
                smallAvatarUrl: voter.smallAvatarUrl,
                mediumAvatarUrl: voter.mediumAvatarUrl,
              ),
              // The voters sheet is still open under the profile.
              sheetsToClose: 2,
              child: person,
            ),
    );
  }
}

class _VotersSkeleton extends StatelessWidget {
  const _VotersSkeleton();

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    Widget block(double? width, double height, {double? radius}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: s.surfaceAlt,
        borderRadius: BorderRadius.circular(radius ?? s.skeletonRadius),
      ),
    );
    return SkeletonFrame(
      // Clipped, never scrolled: a row or two may not fit in landscape.
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: ComntoScale.space2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final width in const [0.5, 0.35, 0.6, 0.4, 0.55, 0.3])
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: s.sheetStyle.padding,
                      vertical: (s.sheetRowHeight - s.sheetAvatar) / 2,
                    ),
                    child: Row(
                      spacing: ComntoScale.space3,
                      children: [
                        block(
                          s.sheetAvatar,
                          s.sheetAvatar,
                          radius: s.sheetAvatar,
                        ),
                        Expanded(
                          child: FractionallySizedBox(
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: width,
                            child: block(null, 12),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
