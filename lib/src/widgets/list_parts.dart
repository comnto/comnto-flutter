// Header, sort menu, loading/empty/error states and footer; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/client.dart';
import '../data/errors.dart';
import '../data/models.dart';
import '../rendering/link_opener.dart';
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/tokens.dart';
import 'account_button.dart';
import 'comments_scope.dart';
import 'comments_style.dart';
import 'menu.dart';

/// "128 comments" and the sort chip. [count] null shows the word alone.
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
              if (count == null)
                TextSpan(text: scope.strings.commentsTitle)
              else if (scope.strings.commentsCountAround(count)
                  case final around?) ...[
                TextSpan(text: around.before),
                TextSpan(
                  text: '$count',
                  style: TextStyle(color: s.text, fontWeight: s.strongWeight),
                ),
                TextSpan(text: around.after),
              ] else
                TextSpan(text: scope.strings.commentsCount(count)),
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
        return InkWell(
          onTap: () => unawaited(controller.signInFromButton()),
          borderRadius: BorderRadius.circular(s.sortHeight / 2),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: s.minTouchWidth,
              minHeight: s.sortHeight,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: s.sortPadding),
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
        );
      },
    );
  }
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
        child: InkWell(
          onTap: toggle,
          borderRadius: BorderRadius.circular(s.sortHeight / 2),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: s.minTouchWidth,
              minHeight: s.sortHeight,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: s.sortPadding),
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
    );
  }
}

/// The first-load placeholder: header, composer line and four comments.
/// With [rowsOnly], just the comments (the header is real).
class CommentsSkeleton extends StatelessWidget {
  const CommentsSkeleton({super.key, this.rowsOnly = false});

  final bool rowsOnly;

  static const _widths = [
    (0.92, 0.60),
    (0.78, 0.45),
    (0.85, 0.70),
    (0.64, 0.30),
  ];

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
    Widget fraction(double f, double height) => FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: f,
      child: block(null, height),
    );
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: s.sectionGap,
        children: [
          if (!rowsOnly) ...[
            Row(children: [block(96, 20), const Spacer(), block(112, 32)]),
            Row(
              spacing: ComntoScale.space3,
              children: [
                block(
                  s.composerAvatar,
                  s.composerAvatar,
                  radius: s.composerAvatar / 2,
                ),
                Expanded(child: block(null, 12)),
              ],
            ),
          ],
          for (final (a, b) in _widths)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: s.avatarGap,
              children: [
                block(s.rootAvatar, s.rootAvatar, radius: s.rootAvatar / 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: ComntoScale.space2,
                    children: [
                      fraction(0.4, 10),
                      fraction(a, 12),
                      fraction(b, 12),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: block(120, 10),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// A centred icon, title and line, with an optional button.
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
          CommentsIconView(icon, size: s.stateIconSize, color: s.textMuted),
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
                style: OutlinedButton.styleFrom(
                  foregroundColor: s.text,
                  minimumSize: Size(0, s.buttonHeight),
                  padding: const EdgeInsets.symmetric(
                    horizontal: ComntoScale.space4,
                  ),
                  side: BorderSide(color: s.border),
                  shape: const StadiumBorder(),
                  textStyle: s.buttonText,
                ),
                child: Text(action),
              ),
            ),
        ],
      ),
    );
  }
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
          style: TextButton.styleFrom(foregroundColor: s.link),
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
            style: TextButton.styleFrom(foregroundColor: s.link),
            child: Text(scope.strings.retry),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}
