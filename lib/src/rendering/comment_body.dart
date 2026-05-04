// Renders a CommentDocument; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/tokens.dart';
import 'bidi.dart';
import 'body_style.dart';
import 'document.dart';
import 'image_viewer.dart';
import 'link_opener.dart';

/// How comments are laid out between left-to-right and right-to-left
/// (`ComntoComments.direction`; [auto] by default).
enum CommentTextDirection {
  /// Every comment lines up with the app's direction (its start side), and
  /// the text inside each paragraph is ordered by its own content: the first
  /// letter that has a direction decides, skipping mentions, links and inline
  /// code; a paragraph with none takes the app's. In the composer each line
  /// takes its own direction the same way.
  auto,

  /// Every comment, and every line in the composer, is right-to-left.
  rtl,

  /// Every comment, and every line in the composer, is left-to-right.
  ltr,
}

/// A comment body. Not selectable: selecting would expose hidden spoiler
/// text, compete with tap-to-reveal, link and image taps, and copy the
/// invisible isolate characters.
class CommentBody extends StatefulWidget {
  const CommentBody({
    super.key,
    required this.document,
    this.style,
    this.direction = CommentTextDirection.auto,
    this.strings,
    this.onOpenLink,
    this.onOpenImage,
    this.onTapMention,
    this.leading,
  });

  final CommentDocument document;

  /// Defaults to [CommentBodyStyle.fromTheme] of the ambient theme.
  final CommentBodyStyle? style;
  final CommentTextDirection direction;

  /// Defaults to the ambient locale's strings.
  final ComntoStrings? strings;

  /// Defaults to [openLinkExternally].
  final CommentLinkHandler? onOpenLink;

  /// Defaults to [showCommentImageViewer].
  final CommentImageHandler? onOpenImage;

  /// Called when a mention with a `userId` is tapped. When null, mentions
  /// stay styled as mentions without a tap target.
  final ValueChanged<MentionInline>? onTapMention;

  /// Shown before the text of the first paragraph (for example "replying to
  /// @name"), or on a line of its own when the body does not start with
  /// text. The caller isolates its direction.
  final InlineSpan? leading;

  @override
  State<CommentBody> createState() => _CommentBodyState();
}

class _CommentBodyState extends State<CommentBody> {
  late _Layout _layout = _Layout(widget.document);

  /// Revealed spoilers, by their index in the document. Kept while this
  /// widget lives, unless the body itself changes.
  final _revealed = <int>{};
  final _recognizers = <GestureRecognizer>[];

  /// The link or tappable mention under a mouse pointer: (true, link id) or
  /// (false, mention id). Only a mouse hovers.
  (bool, int)? _hovered;

  @override
  void didUpdateWidget(CommentBody old) {
    super.didUpdateWidget(old);
    if (!identical(old.document, widget.document)) {
      final next = _Layout(widget.document);
      if (old.document.toString() != widget.document.toString()) {
        _revealed.clear();
      }
      _layout = next;
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer _onTap(VoidCallback onTap) {
    final recognizer = TapGestureRecognizer()..onTap = onTap;
    _recognizers.add(recognizer);
    return recognizer;
  }

  void _reveal(int spoiler) => setState(() => _revealed.add(spoiler));

  bool _hidden(int? spoiler) => spoiler != null && !_revealed.contains(spoiler);

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final ambient = Directionality.of(context);
    final b = _Build(
      style: widget.style ?? CommentBodyStyle.fromTheme(Theme.of(context)),
      strings: widget.strings ?? ComntoStrings.of(context),
      fallback: ambient,
      align: switch (widget.direction) {
        CommentTextDirection.rtl => TextDirection.rtl,
        CommentTextDirection.ltr => TextDirection.ltr,
        CommentTextDirection.auto => ambient,
      },
    );
    final leading = widget.leading;
    final first = _layout.blocks.firstOrNull;
    final inline = first is _Paragraph && first.items.firstOrNull is _Run;
    b.leading = inline ? leading : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: b.style.paragraphSpacing,
      children: [
        if (leading != null && !inline)
          Text.rich(leading, style: b.style.textStyle),
        for (final (i, block) in _layout.blocks.indexed)
          switch (block) {
            _CodeBlock() => _codeBlock(block, b),
            _Paragraph() when block.items.isEmpty => ExcludeSemantics(
              child: Text(' ', style: b.style.textStyle),
            ),
            _Paragraph()
                when i == 0 &&
                    leading == null &&
                    block.items.first is _Image &&
                    b.style.leadingImageOffset > 0 =>
              Padding(
                padding: EdgeInsets.only(top: b.style.leadingImageOffset),
                child: _paragraph(block, b),
              ),
            _Paragraph() => _paragraph(block, b),
          },
      ],
    );
  }

  // The block starts from the app's side (scrolling starts there too); each
  // line keeps its own direction, so code keeps its punctuation and
  // indentation, and the lines line up with each other within the block.
  Widget _codeBlock(_CodeBlock block, _Build b) {
    final style = b.style.textStyle.merge(b.style.codeTextStyle);
    // A line with no letters (`}`, `= 1;`) follows the block's first line
    // that has one.
    final blockDirection =
        block.lines.map((l) => l.$2).nonNulls.firstOrNull ?? b.fallback;
    return Directionality(
      textDirection: b.align,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: b.style.codeBackground,
          borderRadius: b.style.codeBlockRadius,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: b.style.codeBlockPadding,
          // As wide as the longest line, so shorter lines line up by their
          // own start within the block.
          child: IntrinsicWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (text, direction) in block.lines)
                  Text(
                    // An empty line still takes a line's height.
                    text.isEmpty ? ' ' : text,
                    style: style,
                    softWrap: false,
                    textDirection: direction ?? blockDirection,
                    textAlign: TextAlign.start,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _paragraph(_Paragraph p, _Build b) {
    final direction = switch (widget.direction) {
      CommentTextDirection.rtl => TextDirection.rtl,
      CommentTextDirection.ltr => TextDirection.ltr,
      CommentTextDirection.auto => p.direction ?? b.fallback,
    };
    // Images sit on lines of their own; text runs between them.
    final parts = <Widget>[];
    var runs = <_Run>[];
    var images = <_Image>[];
    void flushRuns() {
      while (runs.isNotEmpty && runs.first.isBreak) {
        runs.removeAt(0);
      }
      while (runs.isNotEmpty && runs.last.isBreak) {
        runs.removeLast();
      }
      if (runs.isNotEmpty) parts.add(_text(runs, direction, b));
      runs = [];
    }

    void flushImages() {
      if (images.isNotEmpty) parts.add(_images(images, direction, b));
      images = [];
    }

    for (final item in p.items) {
      switch (item) {
        case _Run():
          flushImages();
          runs.add(item);
        case _Image():
          flushRuns();
          images.add(item);
      }
    }
    flushRuns();
    flushImages();
    if (parts.length == 1) return parts.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: b.style.imageSpacing,
      children: parts,
    );
  }

  Widget _text(List<_Run> runs, TextDirection direction, _Build b) {
    // A hidden spoiler is one piece: one tap target, one accessible label,
    // and nothing of its formatting to give it away.
    final pieces = <_Piece>[];
    for (final run in runs) {
      final hidden = !run.isBreak && _hidden(run.a.spoiler);
      final last = pieces.isEmpty ? null : pieces.last;
      if (hidden &&
          last != null &&
          last.hidden &&
          last.a.spoiler == run.a.spoiler) {
        last.text += run.text;
      } else {
        pieces.add(_Piece(run.text, run.a, hidden: hidden));
      }
    }

    var codeGroup = 0;
    final atoms = <Object?>[];
    for (final piece in pieces) {
      final a = piece.a;
      final Object? atom;
      if (piece.text == '\n') {
        atom = null;
      } else if (piece.hidden) {
        atom = ('spoiler', a.spoiler);
      } else if (a.linkId != null) {
        atom = ('link', a.linkId);
      } else if (a.mentionId != null) {
        atom = ('mention', a.mentionId);
      } else if (a.code) {
        atom = ('code', codeGroup);
      } else {
        atom = null;
      }
      if (!a.code) codeGroup++;
      atoms.add(atom);
    }
    final texts = isolatePieces(
      [for (final p in pieces) p.text],
      atoms,
      direction,
    );
    final leading = b.leading;
    b.leading = null;

    return Text.rich(
      TextSpan(
        children: [
          ?leading,
          for (var i = 0; i < pieces.length; i++) _span(texts[i], pieces[i], b),
        ],
      ),
      style: b.style.textStyle,
      // The paragraph's own direction orders its text (bidi, punctuation);
      // its lines line up with the rest of the app, as in social apps: an
      // English comment in an Arabic app starts at the right.
      textDirection: direction,
      textAlign: direction == b.align ? TextAlign.start : TextAlign.end,
    );
  }

  TextSpan _span(String text, _Piece piece, _Build b) {
    final s = b.style;
    final a = piece.a;
    if (piece.hidden) {
      final spoiler = a.spoiler!;
      return TextSpan(
        text: text,
        style: TextStyle(
          color: s.spoilerColor,
          backgroundColor: s.spoilerColor,
          decoration: TextDecoration.none,
        ),
        recognizer: _onTap(() => _reveal(spoiler)),
        mouseCursor: SystemMouseCursors.click,
        semanticsLabel: b.strings.spoilerHidden,
      );
    }
    var style = TextStyle(
      fontWeight: a.bold ? FontWeight.bold : null,
      fontStyle: a.italic ? FontStyle.italic : null,
      decoration: TextDecoration.combine([
        if (a.underline || (a.link != null && s.underlineLinks))
          TextDecoration.underline,
        if (a.strike) TextDecoration.lineThrough,
      ]),
    );
    if (a.spoiler != null) {
      style = style.copyWith(backgroundColor: s.spoilerRevealedBackground);
    }
    if (a.code) {
      style = style
          .merge(s.codeTextStyle)
          .copyWith(backgroundColor: s.codeBackground);
    }
    if (a.mentionId != null) {
      style = style.copyWith(
        color: s.mentionColor,
        fontWeight: a.bold ? FontWeight.bold : s.mentionWeight,
      );
    }
    final link = a.link;
    if (link != null) {
      style = style.copyWith(color: s.linkColor, decorationColor: s.linkColor);
    }
    final mention = a.mention;
    final onTapMention =
        link == null && mention != null && mention.userId != null
        ? widget.onTapMention
        : null;
    final onTap = link != null
        ? () => (widget.onOpenLink ?? openLinkExternally)(link)
        : onTapMention != null
        ? () => onTapMention(mention!)
        : null;
    // Every piece of one link (or mention) lights up together.
    final hoverColor = s.linkHoverColor;
    final key = onTap == null || hoverColor == null
        ? null
        : link != null
        ? (true, a.linkId!)
        : (false, a.mentionId!);
    if (key != null && key == _hovered) {
      style = style.copyWith(color: hoverColor, decorationColor: hoverColor);
    }
    return TextSpan(
      text: text,
      style: style,
      recognizer: onTap == null ? null : _onTap(onTap),
      mouseCursor: onTap == null ? null : SystemMouseCursors.click,
      onEnter: key == null
          ? null
          : (_) {
              if (mounted) setState(() => _hovered = key);
            },
      onExit: key == null
          ? null
          : (_) {
              if (mounted && _hovered == key) {
                setState(() => _hovered = null);
              }
            },
    );
  }

  Widget _images(List<_Image> images, TextDirection direction, _Build b) {
    return Wrap(
      textDirection: b.align,
      spacing: b.style.imageSpacing,
      runSpacing: b.style.imageSpacing,
      children: [
        for (final image in images)
          if (_hidden(image.spoiler))
            _HiddenImage(
              style: b.style,
              label: b.strings.spoilerHidden,
              onTap: () => _reveal(image.spoiler!),
            )
          else
            _Thumbnail(
              image: image.image,
              style: b.style,
              strings: b.strings,
              onTap: () => _openImage(image),
            ),
      ],
    );
  }

  /// Opens the viewer on the images the reader can see now; images in
  /// hidden spoilers are left out.
  void _openImage(_Image image) {
    final visible = [
      for (final i in _layout.images)
        if (!_hidden(i.spoiler)) i,
    ];
    final index = visible.indexOf(image);
    if (index < 0) return;
    final images = [for (final i in visible) i.image];
    final open = widget.onOpenImage;
    if (open != null) {
      open(context, images, index);
    } else {
      final style =
          widget.style ?? CommentBodyStyle.fromTheme(Theme.of(context));
      final dpr = MediaQuery.devicePixelRatioOf(context);
      unawaited(
        showCommentImageViewer(
          context,
          images,
          index,
          icons: style.icons,
          strings: widget.strings,
          // The very image the comment shows, so it is there at once from
          // the cache while the original loads.
          thumbnailFor: (src) => thumbnailImage(src, style, dpr),
        ),
      );
    }
  }
}

class _Build {
  _Build({
    required this.style,
    required this.strings,
    required this.fallback,
    required this.align,
  });

  final CommentBodyStyle style;
  final ComntoStrings strings;
  final TextDirection fallback;

  /// The side every paragraph starts from: the ambient direction, or the
  /// host's forced one.
  final TextDirection align;

  /// Taken by the first text part built.
  InlineSpan? leading;
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.image,
    required this.style,
    required this.strings,
    required this.onTap,
  });

  final ImageInline image;
  final CommentBodyStyle style;
  final ComntoStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final provider = thumbnailImage(image.src, style, dpr);
    return Semantics(
      button: true,
      image: true,
      label: strings.image,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          // Grows into the viewer and shrinks back into place when it closes.
          child: Hero(
            tag: CommentImageHeroTag(image),
            flightShuttleBuilder: (_, animation, _, _, _) => AnimatedBuilder(
              animation: animation,
              builder: (_, child) => ClipRRect(
                borderRadius: BorderRadius.lerp(
                  style.imageRadius,
                  BorderRadius.zero,
                  animation.value,
                )!,
                child: child,
              ),
              child: Image(
                image: provider,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
            ),
            child: ClipRRect(
              borderRadius: style.imageRadius,
              child: FitImage(
                maxWidth: style.imageMaxWidth,
                maxHeight: style.imageMaxHeight,
                child: Image(
                  image: provider,
                  excludeFromSemantics: true,
                  // The box has the image's own shape, so this only scales.
                  fit: BoxFit.fill,
                  frameBuilder: (context, child, frame, sync) =>
                      frame == null && !sync
                      ? _placeholder(style, null, size: _sizeOf(image))
                      : child,
                  errorBuilder: (context, error, stack) => Semantics(
                    label: strings.imageFailed,
                    child: _placeholder(style, style.icons.image),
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

/// An inline image as a comment shows it: decoded no larger than the box it
/// can fill, so a huge image cannot take all memory. The viewer starts from
/// the same provider, which the image cache then already holds.
ImageProvider thumbnailImage(Uri src, CommentBodyStyle style, double dpr) =>
    ResizeImage(
      networkImageFor(src),
      width: _pixels(style.imageMaxWidth, dpr),
      height: _pixels(style.imageMaxHeight, dpr),
      policy: ResizeImagePolicy.fit,
    );

/// [logical] in device pixels; an unbounded side is capped at 4096.
int _pixels(double logical, double dpr) =>
    logical.isFinite ? (logical * dpr).round().clamp(1, 4096) : 4096;

/// The size the body gives for [image], if any.
Size? _sizeOf(ImageInline image) => switch ((image.width, image.height)) {
  (final int w, final int h) => Size(w.toDouble(), h.toDouble()),
  _ => null,
};

/// A grey box (scaled by [FitImage]) while an image loads, when it failed,
/// or while it is hidden in a spoiler: of [size] when the body gives the
/// image's size, else 4:3.
Widget _placeholder(
  CommentBodyStyle style,
  CommentsIcon? icon, {
  Size? size,
  Color? color,
  Color? iconColor,
}) => SizedBox(
  width: size?.width ?? 400,
  height: size?.height ?? 300,
  child: ColoredBox(
    color: color ?? style.imagePlaceholderColor,
    child: icon == null
        ? null
        : Center(
            child: CommentsIconView(
              icon,
              size: ComntoScale.iconTool,
              color: iconColor ?? style.imageIconColor,
            ),
          ),
  ),
);

/// Sizes its child (an image, or a placeholder) to the width it is given,
/// at most [maxWidth], keeping the child's own shape; if that is taller
/// than [maxHeight], to [maxHeight] instead. Never crops: the child's
/// natural size (its dry layout) only sets the shape.
class FitImage extends SingleChildRenderObjectWidget {
  const FitImage({
    super.key,
    required this.maxWidth,
    required this.maxHeight,
    required super.child,
  });

  final double maxWidth;
  final double maxHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderFitImage(maxWidth, maxHeight);

  @override
  void updateRenderObject(BuildContext context, RenderFitImage renderObject) =>
      renderObject
        ..maxWidth = maxWidth
        ..maxHeight = maxHeight;
}

class RenderFitImage extends RenderProxyBox {
  RenderFitImage(this._maxWidth, this._maxHeight);

  double _maxWidth;
  set maxWidth(double value) {
    if (value == _maxWidth) return;
    _maxWidth = value;
    markNeedsLayout();
  }

  double _maxHeight;
  set maxHeight(double value) {
    if (value == _maxHeight) return;
    _maxHeight = value;
    markNeedsLayout();
  }

  Size _fit(BoxConstraints constraints) {
    final child = this.child;
    // The dry layout is cached, so a new image (or the placeholder giving
    // way to it) lays this box out again.
    final natural = child?.getDryLayout(const BoxConstraints()) ?? Size.zero;
    final aspect = natural.isEmpty ? 4 / 3 : natural.width / natural.height;
    var width = math.min(constraints.maxWidth, _maxWidth);
    if (!width.isFinite) width = natural.isEmpty ? 0 : natural.width;
    var height = width / aspect;
    if (height > _maxHeight) {
      height = _maxHeight;
      width = height * aspect;
    }
    return constraints.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _fit(constraints);

  @override
  void performLayout() {
    size = _fit(constraints);
    child?.layout(BoxConstraints.tight(size));
  }
}

class _HiddenImage extends StatelessWidget {
  const _HiddenImage({
    required this.style,
    required this.label,
    required this.onTap,
  });

  final CommentBodyStyle style;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: style.imageRadius,
            child: FitImage(
              maxWidth: style.imageMaxWidth,
              maxHeight: style.imageMaxHeight,
              child: _placeholder(
                style,
                style.icons.hiddenImage,
                color: style.spoilerColor,
                iconColor: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The document flattened for rendering: styled runs and images per
/// paragraph, with spoilers, links and mentions numbered.
class _Layout {
  _Layout(CommentDocument document) {
    for (final block in document.blocks) {
      switch (block) {
        case CodeBlock(:final text):
          blocks.add(_CodeBlock(text));
        case ParagraphBlock(:final children):
          final items = <_Item>[];
          _flatten(children, const _Attrs(), items);
          blocks.add(_Paragraph(items));
      }
    }
  }

  final blocks = <_Block>[];
  final images = <_Image>[];
  int _spoilers = 0;
  int _links = 0;
  int _mentions = 0;

  void _flatten(List<BodyInline> inlines, _Attrs a, List<_Item> out) {
    for (final inline in inlines) {
      switch (inline) {
        case TextInline(:final text):
          out.add(_Run(text, a));
        case CodeInline(:final text):
          out.add(_Run(text, a.copyWith(code: true)));
        case LineBreakInline():
          out.add(_Run('\n', a));
        case MentionInline(:final text):
          out.add(
            _Run(text, a.copyWith(mention: inline, mentionId: _mentions++)),
          );
        case ImageInline():
          final image = _Image(inline, a.spoiler);
          images.add(image);
          out.add(image);
        case MarkInline(:final mark, :final children):
          _flatten(children, a.withMark(mark), out);
        case LinkInline(:final uri, :final children):
          _flatten(children, a.copyWith(link: uri, linkId: _links++), out);
        case SpoilerInline(:final children):
          _flatten(
            children,
            a.spoiler == null ? a.copyWith(spoiler: _spoilers++) : a,
            out,
          );
      }
    }
  }
}

sealed class _Block {}

class _CodeBlock extends _Block {
  _CodeBlock(String text)
    : lines = [
        for (final line in text.split('\n')) (line, firstStrongDirection(line)),
      ];

  /// Each line with its first strong direction (null: none).
  final List<(String, TextDirection?)> lines;
}

class _Paragraph extends _Block {
  _Paragraph(this.items)
    : direction = firstStrongDirection(
        items
            .whereType<_Run>()
            .where(
              (r) => !r.a.code && r.a.link == null && r.a.mentionId == null,
            )
            .map((r) => r.text)
            .join(),
      );

  final List<_Item> items;

  /// From the first strong character outside mentions, links and code.
  final TextDirection? direction;
}

sealed class _Item {}

class _Run extends _Item {
  _Run(this.text, this.a);

  final String text;
  final _Attrs a;

  bool get isBreak => text == '\n';
}

class _Image extends _Item {
  _Image(this.image, this.spoiler);

  final ImageInline image;
  final int? spoiler;
}

class _Piece {
  _Piece(this.text, this.a, {required this.hidden});

  String text;
  final _Attrs a;
  final bool hidden;
}

class _Attrs {
  const _Attrs({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.code = false,
    this.link,
    this.linkId,
    this.mention,
    this.mentionId,
    this.spoiler,
  });

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final bool code;
  final Uri? link;
  final int? linkId;
  final MentionInline? mention;
  final int? mentionId;
  final int? spoiler;

  _Attrs withMark(InlineMark mark) => copyWith(
    bold: bold || mark == InlineMark.bold,
    italic: italic || mark == InlineMark.italic,
    underline: underline || mark == InlineMark.underline,
    strike: strike || mark == InlineMark.strike,
  );

  _Attrs copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    bool? code,
    Uri? link,
    int? linkId,
    MentionInline? mention,
    int? mentionId,
    int? spoiler,
  }) => _Attrs(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
    code: code ?? this.code,
    link: link ?? this.link,
    linkId: linkId ?? this.linkId,
    mention: mention ?? this.mention,
    mentionId: mentionId ?? this.mentionId,
    spoiler: spoiler ?? this.spoiler,
  );
}
