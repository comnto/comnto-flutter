// Topic summary widgets: a page's comment count, and a teaser of its top
// comments, shown without loading the comment list.

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/client.dart';
import '../data/models.dart';
import '../rendering/bidi.dart';
import '../rendering/comment_body.dart';
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/tokens.dart';
import '../widgets/comment_tile.dart';
import '../widgets/comments_style.dart';
import '../widgets/format.dart';
import '../widgets/skeleton.dart';
import 'count_loader.dart';

/// How [ComntoCommentCount] shows the count.
enum CommentCountLook {
  /// A comment bubble and the number: `💬 12`.
  icon,

  /// The count in words: `12 comments`.
  text,
}

/// The number of comments on a page, for beside each page in a list.
///
/// Every count of the same [client] asked for in the same frame is loaded
/// together, up to 50 pages per request, and kept for a minute; the host
/// does not need to batch anything. While loading, the count shows the icon
/// alone (or nothing for [CommentCountLook.text]); if loading fails it stays
/// that way.
///
/// The package does not navigate: tapping calls [onTap], when given.
class ComntoCommentCount extends StatefulWidget {
  /// Shows the comment count of [topic].
  const ComntoCommentCount({
    super.key,
    required this.client,
    required this.topic,
    this.look = CommentCountLook.icon,
    this.onTap,
    this.textStyle,
    this.style,
    this.darkStyle,
    this.strings = const {},
  });

  /// The client of the site the page belongs to.
  final ComntoClient client;

  /// The page's topic identifier, as given to `ComntoComments`.
  final String topic;

  /// Icon and number, or the count in words.
  final CommentCountLook look;

  /// Called when the count is tapped; null leaves it inert.
  final VoidCallback? onTap;

  /// Merged over the style's muted meta text (size 13, muted colour).
  final TextStyle? textStyle;

  /// As `ComntoComments.style`: colours, icons and font.
  final CommentsStyle? style;

  /// As `ComntoComments.darkStyle`.
  final CommentsStyle? darkStyle;

  /// As `ComntoComments.strings`; the count's key is
  /// `summary.commentsCount`.
  final Map<String, Map<String, String>> strings;

  @override
  State<ComntoCommentCount> createState() => _ComntoCommentCountState();
}

class _ComntoCommentCountState extends State<ComntoCommentCount> {
  int? _count;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ComntoCommentCount old) {
    super.didUpdateWidget(old);
    if (old.client != widget.client || old.topic != widget.topic) _load();
  }

  void _load() {
    final client = widget.client;
    final topic = widget.topic;
    final loader = CommentCountLoader.of(client);
    _count = loader.cached(topic);
    if (_count != null) return;
    unawaited(
      loader.count(topic).then<void>(
        (n) {
          if (!mounted || widget.client != client || widget.topic != topic) {
            return;
          }
          setState(() => _count = n);
        },
        // A count is decoration: on failure the icon stays without a number.
        onError: (Object _) {},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final s = CommentsStyle.resolve(
      w.style,
      Theme.of(context),
      darkStyle: w.darkStyle,
    );
    final strings = ComntoStrings.of(context, overrides: w.strings);
    final count = _count;
    final text = s.metaText
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()])
        .merge(w.textStyle);
    final Widget content = switch (w.look) {
      CommentCountLook.icon => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: s.actionIconGap,
        children: [
          CommentsIconView(
            s.icons.commentsCount,
            size: s.actionIconSize,
            color: text.color,
          ),
          if (count != null) Text(compactCount(count), style: text),
        ],
      ),
      CommentCountLook.text =>
        count == null
            ? SizedBox(height: text.fontSize! * (text.height ?? 1))
            : Text(strings.summaryCount(count), style: text),
    };
    Widget result = Semantics(
      label: count == null ? null : strings.summaryCount(count),
      button: w.onTap != null,
      excludeSemantics: true,
      child: content,
    );
    if (w.onTap case final onTap?) {
      result = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: result,
        ),
      );
    }
    return ComntoThemeScope(
      colors: null,
      fontFamily: s.fontFamily,
      fontFamilyFallback: s.fontFamilyFallback,
      child: result,
    );
  }
}

/// A teaser of a page's comments, without loading the list: the count and
/// the top comments (pinned first, then the most engaging), up to
/// [previews] of them.
///
/// Shows a placeholder while loading, an invitation to comment when there
/// are none, and a message with "Retry" when loading fails. The package does
/// not navigate: tapping the teaser calls [onTap], and tapping a comment
/// calls [onOpenComment] (or [onTap] when that is null). Under the previews,
/// "View all comments" (also [onTap]) shows when the page has top-level
/// comments the teaser does not show.
class ComntoTopicTeaser extends StatefulWidget {
  /// Shows a teaser of [topic]'s comments.
  const ComntoTopicTeaser({
    super.key,
    required this.client,
    required this.topic,
    this.previews = ComntoClient.maxSummaryPreviews,
    this.onTap,
    this.onOpenComment,
    this.direction = CommentTextDirection.auto,
    this.style,
    this.darkStyle,
    this.strings = const {},
    this.frame = true,
    this.imageProvider,
    this.now,
  }) : assert(
         previews >= 1 && previews <= ComntoClient.maxSummaryPreviews,
         'previews is 1 to 3',
       );

  /// The client of the site the page belongs to.
  final ComntoClient client;

  /// The page's topic identifier, as given to `ComntoComments`.
  final String topic;

  /// How many comments to show at most: 1 to 3.
  final int previews;

  /// Called when the teaser is tapped, typically to open the comments.
  final VoidCallback? onTap;

  /// Called when a comment of the teaser is tapped; null calls [onTap].
  final ValueChanged<CommentPreview>? onOpenComment;

  /// The direction of the comments' text, as in `ComntoComments`.
  final CommentTextDirection direction;

  /// As `ComntoComments.style`.
  final CommentsStyle? style;

  /// As `ComntoComments.darkStyle`.
  final CommentsStyle? darkStyle;

  /// As `ComntoComments.strings`.
  final Map<String, Map<String, String>> strings;

  /// Whether the teaser draws its own card: background, border, rounded
  /// corners and the padding inside them. False draws the content alone, on
  /// a transparent background, for a host that wraps it in a card of its
  /// own (a `Card` with `clipBehavior: Clip.antiAlias` keeps the tap ripple
  /// inside its corners).
  final bool frame;

  /// Where the comments' image thumbnails come from, for a host with its own
  /// image cache (for example `CachedNetworkImageProvider.new`). Null loads
  /// them with `NetworkImage`.
  final ImageProvider Function(String url)? imageProvider;

  /// The clock relative times are measured against; for tests.
  final DateTime Function()? now;

  @override
  State<ComntoTopicTeaser> createState() => _ComntoTopicTeaserState();
}

class _ComntoTopicTeaserState extends State<ComntoTopicTeaser> {
  TopicSummary? _summary;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(ComntoTopicTeaser old) {
    super.didUpdateWidget(old);
    if (old.client != widget.client ||
        old.topic != widget.topic ||
        old.previews != widget.previews) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    if (_summary != null || _failed) {
      setState(() {
        _summary = null;
        _failed = false;
      });
    }
    try {
      final summaries = await widget.client.topicSummaries([
        widget.topic,
      ], previews: widget.previews);
      if (!mounted || request != _request) return;
      final summary = summaries.isEmpty
          ? TopicSummary(identifier: widget.topic, commentsCount: 0)
          : summaries.first;
      CommentCountLoader.of(
        widget.client,
      ).remember(widget.topic, summary.commentsCount);
      setState(() => _summary = summary);
    } on Object {
      if (!mounted || request != _request) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final s = CommentsStyle.resolve(
      w.style,
      Theme.of(context),
      darkStyle: w.darkStyle,
    );
    final strings = ComntoStrings.of(context, overrides: w.strings);
    final summary = _summary;
    final Widget body;
    if (_failed) {
      body = _Failed(style: s, strings: strings, onRetry: _load);
    } else if (summary == null) {
      body = _Skeleton(style: s, rows: w.previews);
    } else if (summary.commentsCount == 0 && summary.previews.isEmpty) {
      body = _Empty(style: s, strings: strings);
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(style: s, strings: strings, count: summary.commentsCount),
          for (final preview in summary.previews)
            _PreviewTile(
              preview: preview,
              style: s,
              strings: strings,
              direction: w.direction,
              imageProvider: w.imageProvider,
              now: (w.now ?? DateTime.now)(),
              onTap: switch ((w.onOpenComment, w.onTap)) {
                (final open?, _) => () => open(preview),
                (null, final tap?) => tap,
                _ => null,
              },
            ),
          // Only when some top-level comments are not previewed; replies
          // don't count.
          if (summary.rootCommentsCount > summary.previews.length)
            _ViewAll(style: s, strings: strings, onTap: w.onTap),
        ],
      );
    }
    return ComntoThemeScope(
      colors: s.colors,
      textTheme: s.materialTextTheme,
      fontFamily: s.fontFamily,
      fontFamilyFallback: s.fontFamilyFallback,
      child: Material(
        type: w.frame ? MaterialType.canvas : MaterialType.transparency,
        color: w.frame ? s.surface : null,
        shape: w.frame
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ComntoScale.space3),
                side: BorderSide(color: s.borderSoft),
              )
            : null,
        clipBehavior: w.frame ? Clip.antiAlias : Clip.none,
        child: InkWell(
          onTap: _failed ? null : w.onTap,
          hoverColor: s.surfaceAltSoft,
          child: w.frame
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: ComntoScale.space1,
                  ),
                  child: body,
                )
              : body,
        ),
      ),
    );
  }
}

const _pad = EdgeInsets.symmetric(
  horizontal: ComntoScale.space3,
  vertical: ComntoScale.space2,
);

class _Header extends StatelessWidget {
  const _Header({
    required this.style,
    required this.strings,
    required this.count,
  });

  final CommentsStyle style;
  final ComntoStrings strings;
  final int count;

  @override
  Widget build(BuildContext context) {
    final s = style;
    return Container(
      margin: const EdgeInsets.only(bottom: ComntoScale.space1),
      padding: const EdgeInsets.all(ComntoScale.space3),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: s.borderSoft)),
      ),
      child: Row(
        spacing: ComntoScale.space2,
        children: [
          Container(
            width: ComntoScale.avatarComposer,
            height: ComntoScale.avatarComposer,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: s.surfaceAlt,
              shape: BoxShape.circle,
            ),
            child: CommentsIconView(
              s.icons.commentsCount,
              size: ComntoScale.iconList,
              color: s.text,
            ),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: strings.commentsTitle),
                  TextSpan(text: ' ($count)', style: s.countText),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: s.titleText,
            ),
          ),
          CommentsIconView(
            s.icons.next,
            size: ComntoScale.iconMenu,
            color: s.textMuted,
          ),
        ],
      ),
    );
  }
}

class _ViewAll extends StatelessWidget {
  const _ViewAll({
    required this.style,
    required this.strings,
    required this.onTap,
  });

  final CommentsStyle style;
  final ComntoStrings strings;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = style;
    // Low-key on purpose: the page's own content stays the main thing.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ComntoScale.space3,
        ComntoScale.space2,
        ComntoScale.space3,
        ComntoScale.space2,
      ),
      child: Material(
        color: s.surfaceAlt,
        shape: s.buttonShape,
        clipBehavior: Clip.antiAlias,
        child: RemoteFocusFill(
          radius: s.buttonRadius,
          fill: s.focusFill,
          onFill: s.onFocusFill,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ComntoScale.space4,
                  vertical: ComntoScale.space2,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: ComntoScale.space2,
                  children: [
                    Flexible(
                      child: Text(
                        strings.summaryViewAll,
                        textAlign: TextAlign.center,
                        style: s.buttonText.copyWith(color: s.text),
                      ),
                    ),
                    CommentsIconView(
                      s.icons.viewAll,
                      size: ComntoScale.iconList,
                      color: s.text,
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

class _PreviewTile extends StatelessWidget {
  const _PreviewTile({
    required this.preview,
    required this.style,
    required this.strings,
    required this.direction,
    required this.imageProvider,
    required this.now,
    required this.onTap,
  });

  final CommentPreview preview;
  final CommentsStyle style;
  final ComntoStrings strings;
  final CommentTextDirection direction;
  final ImageProvider Function(String url)? imageProvider;
  final DateTime now;
  final VoidCallback? onTap;

  static const _thumbSize = 48.0;

  @override
  Widget build(BuildContext context) {
    final s = style;
    final p = preview;
    final author = p.author;
    final image = p.imageUrl;
    final meta = s.metaText;
    final text = _excerpt(context);
    final tile = Padding(
      padding: _pad,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (author is MemberAuthor)
            PersonAvatar.member(
              url: author.smallAvatarUrl,
              name: author.name ?? author.username,
              size: s.rootAvatar,
              style: s,
            )
          else
            PersonAvatar(url: null, size: s.rootAvatar, style: s),
          SizedBox(width: s.avatarGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: ComntoScale.space1,
              children: [
                Row(
                  spacing: s.metaGap,
                  children: [
                    Flexible(
                      child: Text(
                        authorName(author, strings),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: s.nameText,
                      ),
                    ),
                    Text('·', style: meta),
                    Text(relativeTime(p.createdAt, now, strings), style: meta),
                  ],
                ),
                ?text,
                _Counts(style: s, strings: strings, preview: p),
              ],
            ),
          ),
          if (image != null) ...[
            SizedBox(width: s.avatarGap),
            ClipRRect(
              borderRadius: BorderRadius.circular(ComntoScale.space2),
              child: ColoredBox(
                color: s.surfaceAlt,
                child: Image(
                  image: (imageProvider ?? _networkImage)(image),
                  width: _thumbSize,
                  height: _thumbSize,
                  fit: BoxFit.cover,
                  semanticLabel: strings.image,
                  errorBuilder: (_, _, _) => SizedBox.square(
                    dimension: _thumbSize,
                    child: Center(
                      child: CommentsIconView(
                        s.icons.image,
                        size: s.actionIconSize,
                        color: s.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return tile;
    return InkWell(onTap: onTap, hoverColor: s.surfaceAltSoft, child: tile);
  }

  /// The comment's text, with each `[spoiler]` the server put in its place
  /// shown as a muted, localized marker; for an image-only comment, "Image".
  Widget? _excerpt(BuildContext context) {
    final s = style;
    final excerpt = preview.excerpt.trim();
    final body = s.excerptText;
    final muted = body.copyWith(
      color: s.textMuted,
      fontStyle: FontStyle.italic,
    );
    if (excerpt.isEmpty) {
      if (!preview.imagesOnly) return null;
      return Row(
        spacing: s.actionIconGap,
        children: [
          CommentsIconView(
            s.icons.image,
            size: s.actionIconSize,
            color: s.textMuted,
          ),
          Text(strings.image, style: muted),
        ],
      );
    }
    final app = Directionality.of(context);
    final textDirection = switch (direction) {
      CommentTextDirection.rtl => TextDirection.rtl,
      CommentTextDirection.ltr => TextDirection.ltr,
      CommentTextDirection.auto => firstStrongDirection(excerpt) ?? app,
    };
    // Lines up with the app's start side in auto, like the comment list.
    final alignTo = direction == CommentTextDirection.auto
        ? app
        : textDirection;
    final parts = excerpt.split(_spoilerMarker);
    return Text.rich(
      TextSpan(
        style: body,
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0) TextSpan(text: strings.copiedSpoiler, style: muted),
            TextSpan(text: part),
          ],
        ],
      ),
      textDirection: textDirection,
      textAlign: alignTo == TextDirection.rtl
          ? TextAlign.right
          : TextAlign.left,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  static const _spoilerMarker = '[spoiler]';

  static ImageProvider _networkImage(String url) => NetworkImage(
    url,
    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
  );
}

class _Counts extends StatelessWidget {
  const _Counts({
    required this.style,
    required this.strings,
    required this.preview,
  });

  final CommentsStyle style;
  final ComntoStrings strings;
  final CommentPreview preview;

  @override
  Widget build(BuildContext context) {
    final s = style;
    final p = preview;
    final text = s.metaText.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget item(CommentsIcon icon, int n, String label) => Semantics(
      label: '$label, $n',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: s.actionIconGap,
        children: [
          CommentsIconView(icon, size: s.metaFontSize + 3, color: s.textMuted),
          Text(compactCount(n), style: text),
        ],
      ),
    );
    return Wrap(
      spacing: ComntoScale.space4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        item(s.icons.like, p.upvotes, strings.actionLike),
        if (p.repliesCount > 0)
          item(s.icons.reply, p.repliesCount, strings.reply),
        if (p.hasSpoiler)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: s.actionIconGap,
            children: [
              CommentsIconView(
                s.icons.spoiler,
                size: s.metaFontSize + 3,
                color: s.textMuted,
              ),
              Text(strings.toolSpoiler, style: s.metaText),
            ],
          ),
      ],
    );
  }
}

/// The header, [rows] previews and "View all", each the size of the real one.
class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.style, required this.rows});

  final CommentsStyle style;
  final int rows;

  @override
  Widget build(BuildContext context) {
    final s = style;
    Widget bar(double width, double height) =>
        SkeletonBlock(style: s, width: width, height: height);
    return SkeletonFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // As _Header.
          Container(
            margin: const EdgeInsets.only(bottom: ComntoScale.space1),
            padding: const EdgeInsets.all(ComntoScale.space3),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: s.borderSoft)),
            ),
            child: Row(
              spacing: ComntoScale.space2,
              children: [
                SkeletonBlock.circle(
                  style: s,
                  size: ComntoScale.avatarComposer,
                ),
                bar(112, 14),
              ],
            ),
          ),
          for (var i = 0; i < rows; i++)
            Padding(
              padding: _pad,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: s.avatarGap,
                children: [
                  SkeletonBlock.circle(style: s, size: s.rootAvatar),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: ComntoScale.space1,
                      children: [
                        SizedBox(
                          height: s.metaLineHeight,
                          child: Row(
                            spacing: s.metaGap,
                            children: [
                              bar(i.isEven ? 84 : 64, 12),
                              bar(48, 10),
                            ],
                          ),
                        ),
                        for (final f
                            in i.isEven ? const [0.95, 0.6] : const [0.75])
                          SkeletonLine(
                            style: s,
                            lineHeight: s.bodyLineHeight - 2,
                            widthFactor: f,
                          ),
                        // As _Counts.
                        SizedBox(
                          height: s.metaLineHeight,
                          child: Row(
                            spacing: ComntoScale.space4,
                            children: [bar(28, 10), bar(28, 10)],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          // As _ViewAll.
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ComntoScale.space3,
              vertical: ComntoScale.space2,
            ),
            child: Container(
              height: 40,
              decoration: ShapeDecoration(
                color: s.surfaceAlt,
                shape: s.buttonShape,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.style, required this.strings});

  final CommentsStyle style;
  final ComntoStrings strings;

  @override
  Widget build(BuildContext context) {
    final s = style;
    return Padding(
      padding: _pad,
      child: Row(
        spacing: ComntoScale.space3,
        children: [
          CommentsIconView(
            s.icons.empty,
            size: ComntoScale.iconTool,
            color: s.textMuted,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strings.listEmptyTitle, style: s.nameText),
                Text(strings.listEmptyText, style: s.metaText),
              ],
            ),
          ),
          CommentsIconView(
            s.icons.next,
            size: s.actionIconSize,
            color: s.textMuted,
          ),
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({
    required this.style,
    required this.strings,
    required this.onRetry,
  });

  final CommentsStyle style;
  final ComntoStrings strings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final s = style;
    return Padding(
      padding: _pad,
      child: Row(
        spacing: ComntoScale.space3,
        children: [
          CommentsIconView(
            s.icons.error,
            size: ComntoScale.iconTool,
            color: s.textMuted,
          ),
          Expanded(child: Text(strings.listErrorTitle, style: s.metaText)),
          TextButton(
            onPressed: onRetry,
            style: remoteFocusStyle(
              context,
              TextButton.styleFrom(
                foregroundColor: s.link,
                textStyle: buttonTextIn(context, s),
                shape: s.linkButtonShape,
              ),
              fill: s.focusFill,
              onFill: s.onFocusFill,
            ),
            child: Text(strings.retry),
          ),
        ],
      ),
    );
  }
}
