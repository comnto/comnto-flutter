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
    this.focusFill,
    this.onFocusFill = const Color(0xFFFFFFFF),
    this.focusBorder,
    this.textOnly = false,
    this.maxLines,
    this.imageMaxHeight,
  });

  final CommentDocument document;

  /// Leaves the images out (with the lines they sat on), for a preview that
  /// shows them apart ([CommentFirstImage]).
  final bool textOnly;

  /// With [textOnly]: at most this many whole lines of text, the gaps
  /// between paragraphs not counted, ending in "…" when text is left out.
  /// Blank paragraphs are left out.
  final int? maxLines;

  /// The images' height cap, in place of the style's (and of half the
  /// screen with a remote); null keeps those.
  final double? imageMaxHeight;

  /// Whether [document] has any text to show, images aside.
  static bool hasText(CommentDocument document) => _Layout(document).blocks.any(
    (block) => switch (block) {
      _CodeBlock() => true,
      _Paragraph(:final items) => items.any(
        (i) => i is _Run && !i.isBreak && i.text.trim().isNotEmpty,
      ),
    },
  );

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

  /// Set when the body is read with a remote: every link, tappable mention,
  /// spoiler and image becomes a focus stop, filled with this colour (text on
  /// it in [onFocusFill]) while it has the focus. OK opens or reveals it. A
  /// revealed spoiler stays a stop, so the focus does not jump away.
  final Color? focusFill;
  final Color onFocusFill;

  /// The ring around a focused image; null uses [focusFill].
  final Color? focusBorder;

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

  /// The focus stop (see [CommentBody.focusFill]) that has the focus.
  Object? _focused;

  bool get _stops => widget.focusFill != null;

  void _focusChanged(Object key, bool focused) {
    if (!mounted) return;
    if (focused && _focused != key) {
      setState(() => _focused = key);
    } else if (!focused && _focused == key) {
      setState(() => _focused = null);
    }
  }

  /// The focus stop [piece] belongs to, if any: a hidden or revealed spoiler,
  /// a link, a mention that opens a profile.
  Object? _stopOf(_Piece piece) {
    final a = piece.a;
    if (piece.hidden) return ('spoiler', a.spoiler);
    if (a.linkId != null) return ('link', a.linkId);
    if (a.mentionId != null &&
        a.mention?.userId != null &&
        widget.onTapMention != null) {
      return ('mention', a.mentionId);
    }
    if (a.spoiler != null) return ('spoiler', a.spoiler);
    return null;
  }

  VoidCallback _activate(_Piece piece) {
    final a = piece.a;
    if (piece.hidden) return () => _reveal(a.spoiler!);
    final link = a.link;
    if (link != null) {
      return () => (widget.onOpenLink ?? openLinkExternally)(link);
    }
    final mention = a.mention;
    if (a.mentionId != null && mention != null && mention.userId != null) {
      final onTap = widget.onTapMention;
      if (onTap != null) return () => onTap(mention);
    }
    return () {};
  }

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

  /// A paragraph of images and nothing else.
  static bool _imagesOnly(_Block block) =>
      block is _Paragraph &&
      block.items.isNotEmpty &&
      block.items.every((i) => i is _Image);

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
    if (widget.maxLines case final maxLines?) {
      return LayoutBuilder(
        builder: (context, constraints) =>
            _limited(b, maxLines, constraints.maxWidth),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: b.style.paragraphSpacing,
      children: [
        if (leading != null && !inline)
          Text.rich(leading, style: b.style.textStyle),
        for (final (i, block) in _layout.blocks.indexed)
          if (!(widget.textOnly && _imagesOnly(block)))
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

  /// The blocks that fit in [maxLines] whole lines at [width], the last one
  /// cut with "…" when anything is left out ([CommentBody.maxLines]).
  Widget _limited(_Build b, int maxLines, double width) {
    final blocks = [
      for (final block in _layout.blocks)
        if (!_imagesOnly(block) &&
            !(block is _Paragraph &&
                !block.items.any((i) => i is _Run && !i.isBreak)))
          block,
    ];
    final limit = b.limit = _Limit(
      left: maxLines,
      width: width,
      style: DefaultTextStyle.of(context).style.merge(b.style.textStyle),
      scaler: MediaQuery.textScalerOf(context),
    );
    final children = <Widget>[];
    if (widget.leading case final leading? when b.leading == null) {
      children.add(Text.rich(leading, style: b.style.textStyle, maxLines: 1));
      limit.left--;
    }
    for (final (i, block) in blocks.indexed) {
      if (limit.left <= 0) break;
      limit.more = i < blocks.length - 1;
      children.add(switch (block) {
        _CodeBlock() => _codeBlock(block, b),
        _Paragraph() => _paragraph(block, b),
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: b.style.paragraphSpacing,
      children: children,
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
    var lines = block.lines;
    if (b.limit case final limit?) {
      final cut =
          lines.length > limit.left ||
          (lines.length == limit.left && limit.more);
      if (cut) {
        lines = [...lines.take(limit.left)];
        final (last, direction) = lines.last;
        // The end of a line wider than the card is out of sight, "…" with it,
        // as code reads in a scrolling block anyway.
        lines.last = ('$last…', direction);
      }
      limit.left = cut ? 0 : limit.left - lines.length;
    }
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
                for (final (text, direction) in lines)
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
          if (widget.textOnly) continue;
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

    final stops = <_Stop>[];
    if (_stops) {
      var offset =
          leading?.toPlainText(includeSemanticsLabels: false).length ?? 0;
      for (var i = 0; i < pieces.length; i++) {
        final end = offset + texts[i].length;
        final key = _stopOf(pieces[i]);
        if (key != null) {
          final last = stops.lastOrNull;
          if (last != null && last.key == key && last.end == offset) {
            last.end = end;
          } else {
            stops.add(_Stop(key, offset, end, _activate(pieces[i])));
          }
        }
        offset = end;
      }
    }

    var span = TextSpan(
      children: [
        ?leading,
        for (var i = 0; i < pieces.length; i++) _span(texts[i], pieces[i], b),
      ],
    );
    int? maxLines;
    if (b.limit case final limit?) {
      final painter = TextPainter(
        text: TextSpan(style: limit.style, children: [span]),
        textDirection: direction,
        textScaler: limit.scaler,
      )..layout(maxWidth: limit.width);
      final lines = painter.computeLineMetrics().length;
      painter.dispose();
      if (lines > limit.left || (lines == limit.left && limit.more)) {
        maxLines = limit.left;
        // Whole but with more after it: "…" still says so; if it does not
        // fit on the last line, the ellipsis below takes its place.
        if (lines <= limit.left) {
          span = TextSpan(
            children: [
              span,
              const TextSpan(text: '…'),
            ],
          );
        }
        limit.left = 0;
      } else {
        limit.left -= lines;
      }
    }
    final text = Text.rich(
      span,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: b.style.textStyle,
      // The paragraph's own direction orders its text (bidi, punctuation);
      // its lines line up with the rest of the app, as in social apps: an
      // English comment in an Arabic app starts at the right.
      textDirection: direction,
      textAlign: direction == b.align ? TextAlign.start : TextAlign.end,
    );
    if (stops.isEmpty) return text;
    return _StopsText(stops: stops, onFocusChange: _focusChanged, text: text);
  }

  TextSpan _span(String text, _Piece piece, _Build b) {
    final s = b.style;
    final a = piece.a;
    final lit = _stops && _focused != null && _stopOf(piece) == _focused;
    if (piece.hidden) {
      final spoiler = a.spoiler!;
      final color = lit ? widget.focusFill! : s.spoilerColor;
      return TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          backgroundColor: color,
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
    if (lit) {
      style = style.copyWith(
        color: widget.onFocusFill,
        decorationColor: widget.onFocusFill,
        backgroundColor: widget.focusFill,
      );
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
            _focusable(
              b,
              () => _reveal(image.spoiler!),
              _HiddenImage(
                style: b.style,
                label: b.strings.spoilerHidden,
                onTap: () => _reveal(image.spoiler!),
                maxHeight: widget.imageMaxHeight,
              ),
            )
          else
            _focusable(
              b,
              () => _openImage(image),
              _Thumbnail(
                image: image.image,
                style: b.style,
                strings: b.strings,
                onTap: () => _openImage(image),
                maxHeight: widget.imageMaxHeight,
              ),
            ),
      ],
    );
  }

  /// [child] as a focus stop for a remote (see [CommentBody.focusFill]): a
  /// ring of the fill colour just outside the image while it has the focus. The same
  /// stop before and after a spoiler is revealed, so the focus stays.
  Widget _focusable(_Build b, VoidCallback onActivate, Widget child) {
    final fill = widget.focusFill;
    if (fill == null) return child;
    return _ImageStop(
      fill: widget.focusBorder ?? fill,
      radius: b.style.imageRadius,
      onActivate: onActivate,
      child: child,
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

/// A run of text that is one focus stop: [start] to [end] in the paragraph.
class _Stop {
  _Stop(this.key, this.start, this.end, this.onActivate);

  final Object key;
  final int start;
  int end;
  final VoidCallback onActivate;
}

/// A paragraph with a focus stop laid over each of its [stops], where the
/// paragraph draws that text: a remote moves through them by where they are.
/// They paint nothing; the paragraph lights the focused run itself.
class _StopsText extends StatefulWidget {
  const _StopsText({
    required this.stops,
    required this.onFocusChange,
    required this.text,
  });

  final List<_Stop> stops;
  // ignore: avoid_positional_boolean_parameters
  final void Function(Object key, bool focused) onFocusChange;
  final Widget text;

  @override
  State<_StopsText> createState() => _StopsTextState();
}

class _StopsTextState extends State<_StopsText> {
  final _text = GlobalKey();
  Map<Object, Rect> _rects = const {};

  RenderParagraph? _paragraph() {
    RenderParagraph? found;
    void visit(RenderObject o) {
      if (found != null) return;
      if (o is RenderParagraph) {
        found = o;
      } else {
        o.visitChildren(visit);
      }
    }

    final root = _text.currentContext?.findRenderObject();
    if (root != null) visit(root);
    return found;
  }

  /// After each layout: where the paragraph drew each stop's text.
  void _measure() {
    if (!mounted) return;
    final paragraph = _paragraph();
    final stack = context.findRenderObject();
    if (paragraph == null || !paragraph.hasSize || stack is! RenderBox) {
      return;
    }
    final origin = paragraph.localToGlobal(Offset.zero, ancestor: stack);
    final rects = <Object, Rect>{};
    for (final stop in widget.stops) {
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: stop.start, extentOffset: stop.end),
      );
      if (boxes.isEmpty) continue;
      var rect = boxes.first.toRect();
      for (final box in boxes.skip(1)) {
        rect = rect.expandToInclude(box.toRect());
      }
      rects[stop.key] = rect.shift(origin);
    }
    if (!_same(rects, _rects)) setState(() => _rects = rects);
  }

  static bool _same(Map<Object, Rect> a, Map<Object, Rect> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return Stack(
      clipBehavior: Clip.none,
      children: [
        KeyedSubtree(key: _text, child: widget.text),
        for (final stop in widget.stops)
          if (_rects[stop.key] case final rect?)
            Positioned.fromRect(
              key: ValueKey(stop.key),
              rect: rect,
              child: Actions(
                actions: {
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) {
                      stop.onActivate();
                      return null;
                    },
                  ),
                },
                child: Focus(
                  onFocusChange: (focused) =>
                      widget.onFocusChange(stop.key, focused),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
      ],
    );
  }
}

/// An image (or a hidden one) as a focus stop.
class _ImageStop extends StatefulWidget {
  const _ImageStop({
    required this.fill,
    required this.radius,
    required this.onActivate,
    required this.child,
  });

  final Color fill;
  final BorderRadius radius;
  final VoidCallback onActivate;
  final Widget child;

  @override
  State<_ImageStop> createState() => _ImageStopState();
}

class _ImageStopState extends State<_ImageStop> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      onShowFocusHighlight: (lit) => setState(() => _lit = lit),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onActivate();
            return null;
          },
        ),
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.radius,
          // Outside the image and touching it: drawn over the picture it
          // could clash with it; outside, it is on the comment's surface.
          border: _lit
              ? Border.all(
                  color: widget.fill,
                  width: 3,
                  strokeAlign: BorderSide.strokeAlignOutside,
                )
              : null,
        ),
        child: widget.child,
      ),
    );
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

  /// Lines left for text ([CommentBody.maxLines]); null: no limit.
  _Limit? limit;
}

class _Limit {
  _Limit({
    required this.left,
    required this.width,
    required this.style,
    required this.scaler,
  });

  int left;
  final double width;
  final TextStyle style;
  final TextScaler scaler;

  /// Whether text follows the block being built.
  bool more = false;
}

class _Thumbnail extends StatefulWidget {
  const _Thumbnail({
    required this.image,
    required this.style,
    required this.strings,
    required this.onTap,
    this.maxHeight,
    this.hero = true,
  });

  final ImageInline image;
  final CommentBodyStyle style;
  final ComntoStrings strings;
  final VoidCallback onTap;

  /// Null: [_maxImageHeight].
  final double? maxHeight;

  /// Grows into the viewer; off for a preview that opens no viewer.
  final bool hero;

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  /// With a remote, the thumbnail's stream, to learn its shape.
  ImageStream? _stream;
  ImageStreamListener? _listener;

  /// The thumbnail is narrower than [remoteImageMinAspect].
  bool _tall = false;

  /// The original's preview of a tall image could not be loaded.
  bool _originalFailed = false;

  /// A frame has been shown: a later provider (the original's preview)
  /// keeps it until its own frame arrives, rather than the placeholder.
  bool _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watchShape();
  }

  @override
  void didUpdateWidget(_Thumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) {
      _tall = false;
      _originalFailed = false;
      _shown = false;
      _watchShape();
    }
  }

  @override
  void dispose() {
    _unwatch();
    super.dispose();
  }

  ImageProvider get _thumbnail => thumbnailImage(
    widget.image.src,
    widget.style,
    MediaQuery.devicePixelRatioOf(context),
  );

  // A cut preview of a very tall image shows its top at the full width of
  // the box; the thumbnail (at most 500 px on its long side) is only a few
  // pixels wide there, so the preview loads the original instead, decoded
  // at the box's width. Only with a remote, where previews are cut.
  void _watchShape() {
    final stream = _remote(context)
        ? _thumbnail.resolve(createLocalImageConfiguration(context))
        : null;
    if (stream?.key == _stream?.key) return;
    _unwatch();
    if (stream == null) return;
    _stream = stream;
    _listener = ImageStreamListener((info, _) {
      final tall = info.image.width / info.image.height < remoteImageMinAspect;
      if (tall != _tall && mounted) setState(() => _tall = tall);
    });
    stream.addListener(_listener!);
  }

  void _unwatch() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _stream = null;
    _listener = null;
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final image = widget.image;
    final remote = _remote(context);
    final maxHeight = widget.maxHeight ?? _maxImageHeight(context, style);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final original =
        remote && _tall && !_originalFailed && image.original != image.src;
    final provider = original
        ? ResizeImage(
            networkImageFor(image.original),
            width: _pixels(maxHeight * remoteImageMinAspect, dpr),
          )
        : _thumbnail;
    return Semantics(
      button: true,
      image: true,
      label: widget.strings.image,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          // Grows into the viewer and shrinks back into place when it closes.
          child: HeroMode(
            enabled: widget.hero,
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
                  // A cut preview starts the flight cut, from the top.
                  fit: _tall && remote ? BoxFit.cover : BoxFit.contain,
                  alignment: Alignment.topCenter,
                  excludeFromSemantics: true,
                ),
              ),
              child: ClipRRect(
                borderRadius: style.imageRadius,
                child: FitImage(
                  maxWidth: style.imageMaxWidth,
                  maxHeight: maxHeight,
                  minAspect: remote ? remoteImageMinAspect : null,
                  child: Image(
                    image: provider,
                    excludeFromSemantics: true,
                    // The box has the image's own shape, so this only scales;
                    // a cut preview (remote, very tall) shows the top.
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    // The thumbnail stays until the original's preview is in.
                    gaplessPlayback: true,
                    frameBuilder: (context, child, frame, sync) {
                      if (frame != null || sync) _shown = true;
                      return _shown
                          ? child
                          : _placeholder(style, null, size: _sizeOf(image));
                    },
                    errorBuilder: (context, error, stack) {
                      if (original) {
                        // Back to the thumbnail.
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) setState(() => _originalFailed = true);
                        });
                      }
                      return Semantics(
                        label: widget.strings.imageFailed,
                        child: _placeholder(style, style.icons.image),
                      );
                    },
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

/// The first image of [document] on its own, for a preview that shows the
/// text apart ([CommentBody.textOnly]); "+N" on it counts the rest. Not
/// interactive: the preview around it opens the comment. One in a spoiler
/// stays hidden.
class CommentFirstImage extends StatelessWidget {
  const CommentFirstImage({
    super.key,
    required this.document,
    required this.maxHeight,
    this.style,
    this.strings,
  });

  final CommentDocument document;
  final double maxHeight;
  final CommentBodyStyle? style;
  final ComntoStrings? strings;

  @override
  Widget build(BuildContext context) {
    final images = _Layout(document).images;
    if (images.isEmpty) return const SizedBox.shrink();
    final style = this.style ?? CommentBodyStyle.fromTheme(Theme.of(context));
    final strings = this.strings ?? ComntoStrings.of(context);
    final first = images.first;
    final Widget image = first.spoiler != null
        ? _HiddenImage(
            style: style,
            label: strings.spoilerHidden,
            onTap: () {},
            maxHeight: maxHeight,
          )
        : _Thumbnail(
            image: first.image,
            style: style,
            strings: strings,
            onTap: () {},
            maxHeight: maxHeight,
            hero: false,
          );
    if (images.length == 1) return image;
    // The total, beside an images icon, on a nearly opaque pill: "+6" read
    // as a sum to work out, and a lighter pill faded into bright pictures.
    const onPill = Colors.white;
    return Stack(
      children: [
        image,
        PositionedDirectional(
          end: ComntoScale.space2,
          bottom: ComntoScale.space2,
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              color: Color(0xE6101218),
              shape: StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ComntoScale.space2,
                vertical: ComntoScale.space1,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: ComntoScale.space1,
                children: [
                  CommentsIconView(
                    style.icons.image,
                    size: ComntoScale.iconList,
                    color: onPill,
                  ),
                  Text(
                    '${images.length}',
                    style: style.textStyle.copyWith(
                      color: onPill,
                      fontSize: ComntoScale.textSmall,
                      fontWeight: FontWeight.w600,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
/// than [maxHeight], to [maxHeight] instead. Never crops, unless the child is
/// narrower than [minAspect] (width / height): then the box takes that shape,
/// the child (shown with [BoxFit.cover] from the top) is cut at the bottom,
/// and the cut fades out. The child's natural size (its dry layout) only sets
/// the shape.
class FitImage extends SingleChildRenderObjectWidget {
  const FitImage({
    super.key,
    required this.maxWidth,
    required this.maxHeight,
    this.minAspect,
    required super.child,
  });

  final double maxWidth;
  final double maxHeight;
  final double? minAspect;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderFitImage(maxWidth, maxHeight, minAspect);

  @override
  void updateRenderObject(BuildContext context, RenderFitImage renderObject) =>
      renderObject
        ..maxWidth = maxWidth
        ..maxHeight = maxHeight
        ..minAspect = minAspect;
}

class RenderFitImage extends RenderProxyBox {
  RenderFitImage(this._maxWidth, this._maxHeight, this._minAspect);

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

  double? _minAspect;
  set minAspect(double? value) {
    if (value == _minAspect) return;
    _minAspect = value;
    markNeedsLayout();
  }

  /// The child is narrower than [_minAspect] and cut at the bottom.
  bool get cropped => _cropped;
  bool _cropped = false;

  (Size, bool) _fit(BoxConstraints constraints) {
    final child = this.child;
    // The dry layout is cached, so a new image (or the placeholder giving
    // way to it) lays this box out again.
    final natural = child?.getDryLayout(const BoxConstraints()) ?? Size.zero;
    var aspect = natural.isEmpty ? 4 / 3 : natural.width / natural.height;
    final min = _minAspect;
    final cropped = min != null && aspect < min;
    if (cropped) aspect = min;
    var width = math.min(constraints.maxWidth, _maxWidth);
    if (!width.isFinite) width = natural.isEmpty ? 0 : natural.width;
    var height = width / aspect;
    if (height > _maxHeight) {
      height = _maxHeight;
      width = height * aspect;
    }
    return (constraints.constrain(Size(width, height)), cropped);
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _fit(constraints).$1;

  @override
  void performLayout() {
    final (fitted, cropped) = _fit(constraints);
    size = fitted;
    if (cropped != _cropped) {
      _cropped = cropped;
      markNeedsCompositingBitsUpdate();
    }
    child?.layout(BoxConstraints.tight(size));
  }

  @override
  bool get alwaysNeedsCompositing => _cropped && child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_cropped || child == null) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    // The cut fades out, so it reads as "there is more".
    final shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
      stops: [0.7, 1],
    ).createShader(Offset.zero & size);
    final mask = layer is ShaderMaskLayer
        ? layer! as ShaderMaskLayer
        : ShaderMaskLayer();
    layer = mask
      ..shader = shader
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    context.pushLayer(mask, super.paint, offset);
  }
}

/// With a remote ([NavigationMode.directional]): images no taller than half
/// the screen, so one is seen whole with its text; a key press jumps from
/// item to item rather than scrolling through a tall picture. Elsewhere
/// unchanged.
bool _remote(BuildContext context) =>
    MediaQuery.maybeNavigationModeOf(context) == NavigationMode.directional;

double _maxImageHeight(BuildContext context, CommentBodyStyle style) =>
    _remote(context)
    ? math.min(style.imageMaxHeight, MediaQuery.sizeOf(context).height / 2)
    : style.imageMaxHeight;

class _HiddenImage extends StatelessWidget {
  const _HiddenImage({
    required this.style,
    required this.label,
    required this.onTap,
    this.maxHeight,
  });

  final CommentBodyStyle style;
  final String label;
  final VoidCallback onTap;

  /// Null: [_maxImageHeight].
  final double? maxHeight;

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
              maxHeight: maxHeight ?? _maxImageHeight(context, style),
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
