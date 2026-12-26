// Header, sort menu, loading/empty/error states and footer; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderShrinkWrappingViewport, RenderViewportBase;

import '../data/client.dart';
import '../data/errors.dart';
import '../data/models.dart';
import '../rendering/link_opener.dart';
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/tokens.dart';
import 'account_button.dart';
import 'comments_scope.dart';
import 'comments_style.dart';
import 'menu.dart';
import 'skeleton.dart';

/// "Comments (128)" and the sort chip. [count] null shows the word alone.
class CommentsHeader extends StatelessWidget {
  const CommentsHeader({super.key, required this.count});

  final int? count;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final count = this.count;
    final style = s.countText;
    // Wraps so that the count and the buttons fit with large text or long labels;
    // otherwise one line with the count at the start, the buttons at the end.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: ComntoScale.space3,
      runSpacing: ComntoScale.space1,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: scope.strings.commentsTitle,
                style: TextStyle(color: s.text, fontWeight: s.strongWeight),
              ),
              if (count != null) TextSpan(text: ' ($count)'),
            ],
          ),
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [HeaderSignInButton(), HeaderAccountButton(), SortChip()],
        ),
      ],
    );
  }
}

/// "Sign in" for guests, before the sort chip. Hidden once there is a
/// session. Otherwise the host's `showSignInButton` decides; without it, hidden
/// on an SSO-only site whose host gave no sign-in callback.
class HeaderSignInButton extends StatelessWidget {
  const HeaderSignInButton({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final controller = scope.controller;
    final client = controller.client;
    return ListenableBuilder(
      // The controller: the session restored with the first page.
      listenable: Listenable.merge([controller, client.currentUser]),
      builder: (context, _) {
        final signedIn =
            client.currentUser.value != null || clientHasSession(client);
        // Before the site's settings are known the gate cannot tell how to ask.
        final shown =
            !signedIn &&
            controller.settings != null &&
            (scope.showSignInButton ??
                client.isComntoSignInOffered || scope.hostSignIn);
        if (!shown) return const SizedBox.shrink();
        final s = scope.style;
        return RemoteFocusFill(
          fill: s.focusFill,
          onFill: s.onFocusFill,
          radius: s.buttonRadius,
          minFillHeight: remoteHeaderFillHeight,
          fillOutset: remoteHeaderFillOutset,
          child: InkWell(
            onTap: () => unawaited(controller.signInFromButton()),
            customBorder: s.buttonShape,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: s.minTouchWidth),
              child: Padding(
                padding: headerButtonPadding(s),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    scope.strings.signInTitle,
                    maxLines: 1,
                    style: s.sortText.copyWith(color: s.link),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Below the header, which has no space of its own around its content: it
/// keeps the text as far from the composer or first comment as when the row
/// was 44 tall.
const double commentsHeaderGap = ComntoScale.space4 + ComntoScale.space1;

/// With a remote, a focused header button's fill: as tall as the other
/// focused buttons, and a little wider than the button, both drawn beyond its
/// box so the header keeps its height and alignment.
const double remoteHeaderFillHeight = 36;
const double remoteHeaderFillOutset = ComntoScale.space1 + 2;

/// Padding of the header's buttons (sort, "Sign in", account). They have no
/// background, so the row is as tall as its content plus this; the width
/// keeps [CommentsStyle.minTouchWidth].
EdgeInsets headerButtonPadding(CommentsStyle s) => EdgeInsets.symmetric(
  horizontal: s.sortPadding,
  vertical: ComntoScale.space1,
);

/// The header row's height while loading: the taller of the count line and
/// the sort chip (its icon, or its one-line label, and padding).
double headerSkeletonHeight(CommentsStyle s) {
  final label = s.sortText.fontSize! * (s.sortText.height ?? 1);
  final chip =
      (label > s.sortIconSize ? label : s.sortIconSize) +
      headerButtonPadding(s).vertical;
  final count = s.countText.fontSize! * (s.countText.height ?? 1);
  return count > chip ? count : chip;
}

String sortName(CommentSort sort, ComntoStrings strings) => switch (sort) {
  CommentSort.latest => strings.sortLatest,
  CommentSort.oldest => strings.sortOldest,
  _ => strings.sortPopular,
};

class SortChip extends StatelessWidget {
  const SortChip({super.key});

  static const orders = [
    CommentSort.popular,
    CommentSort.latest,
    CommentSort.oldest,
  ];

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    // The chip is built once (const) inside the header, so it listens to
    // the controller itself to follow the order.
    return ListenableBuilder(
      listenable: scope.controller,
      builder: (context, _) => _build(context, scope),
    );
  }

  Widget _build(BuildContext context, CommentsScope scope) {
    final s = scope.style;
    final current = scope.controller.sort ?? CommentSort.popular;
    return CommentsMenu<CommentSort>(
      style: s,
      title: scope.strings.sortSheetTitle,
      titleInSheet: true,
      items: [
        for (final order in orders)
          CommentsMenuItem(
            value: order,
            label: sortName(order, scope.strings),
            sheetIcon: switch (order) {
              CommentSort.latest => s.icons.sortLatest,
              CommentSort.oldest => s.icons.sortOldest,
              _ => s.icons.sortPopular,
            },
            checked: order == current,
          ),
      ],
      onSelected: (order) => unawaited(scope.controller.setSort(order)),
      builder: (context, toggle) => Semantics(
        button: true,
        label:
            '${scope.strings.sortLabel}: ${sortName(current, scope.strings)}',
        excludeSemantics: true,
        child: RemoteFocusFill(
          fill: scope.style.focusFill,
          onFill: scope.style.onFocusFill,
          radius: s.buttonRadius,
          minFillHeight: remoteHeaderFillHeight,
          fillOutset: remoteHeaderFillOutset,
          child: InkWell(
            onTap: toggle,
            customBorder: s.buttonShape,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: s.minTouchWidth),
              child: Padding(
                padding: headerButtonPadding(s),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 4,
                  children: [
                    CommentsIconView(
                      s.icons.sort,
                      size: s.sortIconSize,
                      color: s.textMuted,
                    ),
                    Flexible(
                      child: Text(
                        sortName(current, scope.strings),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: s.sortText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The first-load placeholder: header, composer and four comments, each the
/// size of the real one. With [rowsOnly], just the comments (the header is
/// real). Without [composer], no composer (it is pinned or hidden).
class CommentsSkeleton extends StatelessWidget {
  const CommentsSkeleton({
    super.key,
    this.rowsOnly = false,
    this.composer = true,
  });

  final bool rowsOnly;
  final bool composer;

  /// Each comment's body lines, as widths.
  static const _bodies = [
    [0.95, 0.9, 0.55],
    [0.85, 0.4],
    [0.7],
    [0.92, 0.6],
  ];

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    Widget bar(double width, double height) =>
        SkeletonBlock(style: s, width: width, height: height);
    final rowGap = (s.rootGap - s.actionTail).clamp(0.0, s.rootGap);
    return SkeletonFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: s.sectionGap,
        children: [
          if (!rowsOnly) ...[
            // The count, then the sort chip.
            Padding(
              // The column's spacing is added after it.
              padding: EdgeInsetsDirectional.only(
                bottom: (commentsHeaderGap - s.sectionGap).clamp(
                  0.0,
                  commentsHeaderGap,
                ),
              ),
              child: SizedBox(
                height: headerSkeletonHeight(s),
                // Thicker than the body lines, as the count is bigger and bold.
                child: Row(
                  children: [bar(88, 16), const Spacer(), bar(80, 16)],
                ),
              ),
            ),
            if (composer)
              Row(
                spacing: s.composerSpacing,
                children: [
                  SkeletonBlock.circle(style: s, size: s.composerAvatar),
                  Expanded(
                    child: Container(
                      height: s.composerMinRowHeight,
                      alignment: AlignmentDirectional.centerStart,
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: s.border)),
                      ),
                      child: bar(96, 12),
                    ),
                  ),
                ],
              ),
          ],
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: rowGap,
            children: [
              for (final (i, lines) in _bodies.indexed)
                if (remoteNavigation(context))
                  _remoteRow(s, i, lines, bar)
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: s.avatarGap,
                    children: [
                      SkeletonBlock.circle(style: s, size: s.rootAvatar),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Name and time.
                            SizedBox(
                              height: s.metaLineHeight,
                              child: Row(
                                spacing: s.metaGap,
                                children: [
                                  bar(i.isEven ? 84 : 64, 12),
                                  bar(48, 12),
                                ],
                              ),
                            ),
                            SizedBox(height: s.bodyTop),
                            for (final f in lines)
                              SkeletonLine(
                                style: s,
                                lineHeight: s.bodyLineHeight,
                                widthFactor: f,
                                height: 14,
                              ),
                            SizedBox(
                              height: (s.actionsTop - s.actionTapTop).clamp(
                                0.0,
                                double.infinity,
                              ),
                            ),
                            // Like, dislike and reply: as tall as their icons,
                            // ending where a 14 tall bar centred in the row
                            // would, so they sit closer to the text above than
                            // to the next comment.
                            SizedBox(
                              height: s.actionTapSize,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  bottom: ((s.actionTapSize - 14) / 2).clamp(
                                    0.0,
                                    double.infinity,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  spacing: s.actionGap + 2 * s.actionPadding,
                                  children: [
                                    for (var k = 0; k < 3; k++)
                                      bar(38, s.actionIconSize),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
            ],
          ),
        ],
      ),
    );
  }

  /// With a remote, a comment as a card lays it out: the avatar beside the
  /// name and time, the text and the counts under them at full width.
  Widget _remoteRow(
    CommentsStyle s,
    int i,
    List<double> lines,
    Widget Function(double width, double height) bar,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        spacing: s.avatarGap,
        children: [
          SkeletonBlock.circle(style: s, size: s.rootAvatar),
          bar(i.isEven ? 84 : 64, 12),
          bar(48, 12),
        ],
      ),
      SizedBox(height: s.bodyTop),
      for (final f in lines)
        SkeletonLine(
          style: s,
          lineHeight: s.bodyLineHeight,
          widthFactor: f,
          height: 14,
        ),
      SizedBox(height: s.actionsTop),
      Row(
        spacing: s.actionGap + 2 * s.actionPadding,
        children: [for (var k = 0; k < 2; k++) bar(32, s.actionIconSize)],
      ),
    ],
  );
}

/// The line width of the status icons ([CommentsStyle.stateIconSize]): as
/// thin as a 24 px icon's, however big they are.
const double stateIconStroke = 1.5;

/// A centred icon, title and line, with an optional button: the one layout
/// of the empty, error and similar states. In a list, [SliverStatusFill]
/// centres it in the room left.
class CommentsMessage extends StatelessWidget {
  const CommentsMessage({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.action,
    this.onAction,
  });

  final CommentsIcon icon;
  final String title;
  final String? text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final s = CommentsScope.of(context).style;
    final action = this.action;
    final text = this.text;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: ComntoScale.space6,
        horizontal: ComntoScale.space4,
      ),
      child: Column(
        spacing: ComntoScale.space2,
        children: [
          CommentsIconView(
            icon,
            size: s.stateIconSize,
            color: s.textMuted,
            strokeWidth: stateIconStroke,
          ),
          Text(title, textAlign: TextAlign.center, style: s.stateText),
          if (text != null)
            Text(
              text,
              textAlign: TextAlign.center,
              style: s.bodyText.copyWith(color: s.textMuted),
            ),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(top: ComntoScale.space2),
              child: OutlinedButton(
                onPressed: onAction,
                style: remoteFocusStyle(
                  context,
                  OutlinedButton.styleFrom(
                    foregroundColor: s.text,
                    minimumSize: Size(0, s.buttonHeight),
                    padding: const EdgeInsets.symmetric(
                      horizontal: ComntoScale.space4,
                    ),
                    side: BorderSide(color: s.border),
                    shape: s.buttonShape,
                    textStyle: buttonTextIn(context, s),
                  ),
                  fill: s.focusFill,
                  onFill: s.onFocusFill,
                ),
                child: Text(action),
              ),
            ),
        ],
      ),
    );
  }
}

/// [child] centred in what is left of the viewport below everything before
/// it, less [bottom] (padding that follows). As small as [child] in a
/// shrink-wrapping viewport, or when nothing is left.
class SliverStatusFill extends StatelessWidget {
  const SliverStatusFill({super.key, required this.child, this.bottom = 0});

  final Widget child;
  final double bottom;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final viewport = context
          .findAncestorRenderObjectOfType<RenderViewportBase>();
      final room =
          constraints.viewportMainAxisExtent -
          constraints.precedingScrollExtent -
          bottom;
      if (viewport is RenderShrinkWrappingViewport ||
          !room.isFinite ||
          room <= 0) {
        return SliverToBoxAdapter(child: child);
      }
      return SliverToBoxAdapter(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: room),
          child: Center(child: child),
        ),
      );
    },
  );
}

/// What to tell the reader when the list could not load.
/// The last row of a list in a sheet while more is coming: a spinner, or the
/// failure with a retry.
class PagedListFooter extends StatelessWidget {
  const PagedListFooter({
    super.key,
    required this.failed,
    required this.failedText,
    required this.onRetry,
  });

  final bool failed;
  final String failedText;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    if (!failed) {
      return SizedBox(
        height: ComntoScale.row,
        child: Center(
          child: SizedBox.square(
            dimension: ComntoScale.iconMenu,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: s.textMuted,
            ),
          ),
        ),
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(child: Text(failedText, style: s.metaText)),
        TextButton(
          onPressed: onRetry,
          style: remoteFocusStyle(
            context,
            TextButton.styleFrom(
              foregroundColor: s.link,
              shape: s.linkButtonShape,
            ),
            fill: s.focusFill,
            onFill: s.onFocusFill,
          ),
          child: Text(scope.strings.retry),
        ),
      ],
    );
  }
}

String loadErrorText(ComntoException? e, ComntoStrings strings) =>
    switch (e?.code) {
      ComntoErrorCode.network => strings.listErrorNetwork,
      ComntoErrorCode.siteUsageExceeded => strings.errorUnavailable,
      _ => strings.errorGeneric,
    };

/// "Powered by Comnto" and the privacy link, under the list.
class CommentsFooter extends StatelessWidget {
  const CommentsFooter({super.key});

  static final home = Uri.parse('https://comnto.com');
  static final privacy = Uri.parse('https://comnto.com/privacy');

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final open = scope.onOpenLink ?? openLinkExternally;
    final style = s.footerText;
    Widget link(String label, Uri uri) => Semantics(
      link: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => open(uri),
        child: Text(label, style: style),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: s.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: ComntoScale.space3),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: ComntoScale.space3,
          runSpacing: ComntoScale.space1,
          children: [
            link(scope.strings.footerPoweredBy, home),
            link(scope.strings.footerPrivacy, privacy),
          ],
        ),
      ),
    );
  }
}

/// Below the last loaded comment: a spinner, a retry, or nothing.
class LoadMoreRow extends StatelessWidget {
  const LoadMoreRow({super.key, required this.style});

  final CommentsStyle style;

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = style;
    final controller = scope.controller;
    if (controller.loadingMore) {
      return SizedBox(
        height: ComntoScale.row,
        child: Center(
          child: SizedBox.square(
            dimension: ComntoScale.iconMenu,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: s.textMuted,
            ),
          ),
        ),
      );
    }
    if (controller.loadMoreError != null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              controller.reloadFailed
                  ? scope.strings.listErrorTitle
                  : scope.strings.listMoreFailed,
              style: s.metaText,
            ),
          ),
          TextButton(
            onPressed: controller.loadMore,
            style: remoteFocusStyle(
              context,
              TextButton.styleFrom(
                foregroundColor: s.link,
                shape: s.linkButtonShape,
              ),
              fill: s.focusFill,
              onFill: s.onFocusFill,
            ),
            child: Text(scope.strings.retry),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}
