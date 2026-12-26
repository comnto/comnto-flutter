// The rich-text field of the composer; internal.
// ignore_for_file: public_member_api_docs

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../rendering/comment_body.dart' show CommentTextDirection, FitImage;
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/tokens.dart';
import 'composer_style.dart';
import 'editor_controller.dart';
import 'quill_codec.dart';

/// Builds an embed (an image or an upload placeholder) inside the editor:
/// a row of its own, or [inline] when it shares its line with text (a body
/// written elsewhere).
typedef CommentEmbedBuilder =
    Widget Function(
      BuildContext context,
      Embeddable embed, {
      required bool inline,
    });

/// A quill editor set up for comments:
/// - each line laid out in its own direction (see [CommentEditorController]);
/// - Left and Right arrows swapped on right-to-left lines, since quill
///   moves the caret in text order;
/// - Enter starts a new paragraph (quill's default; inside a code block it
///   adds a code line, and on an empty last code line it leaves the block);
/// - paste is plain text only;
/// - links do nothing on tap or long press (they are edited from the
///   toolbar; quill's link menu would also need its own localizations).
///
/// Theme, selection colours and the context menu come from the app, as
/// quill reads them from `package:flutter/material.dart`.
class CommentEditor extends StatefulWidget {
  const CommentEditor({
    super.key,
    required this.controller,
    this.focusNode,
    this.style,
    this.direction = CommentTextDirection.auto,
    this.placeholder,
    this.embedBuilder,
    this.readOnly = false,
    this.autofocus = false,
    this.quillKey,
    this.onKeyPressed,
  });

  final CommentEditorController controller;
  final FocusNode? focusNode;

  /// Defaults to [ComposerStyle.fromTheme].
  final ComposerStyle? style;
  final CommentTextDirection direction;

  /// Shown while the document is empty.
  final String? placeholder;

  /// Defaults to [defaultCommentEmbed].
  final CommentEmbedBuilder? embedBuilder;
  final bool readOnly;
  final bool autofocus;

  /// The quill editor's key, to find where the caret is.
  final GlobalKey<QuillEditorState>? quillKey;

  /// Sees keys before the editor does; a non-null result stops them.
  final KeyEventResult? Function(KeyEvent event)? onKeyPressed;

  @override
  State<CommentEditor> createState() => _CommentEditorState();
}

class _CommentEditorState extends State<CommentEditor> {
  final _scroll = ScrollController();
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  late final Map<Type, Action<Intent>> _arrowActions = {
    ExtendSelectionByCharacterIntent:
        _SwapOnRtl<ExtendSelectionByCharacterIntent>(
          () => widget.controller,
          (i) => ExtendSelectionByCharacterIntent(
            forward: !i.forward,
            collapseSelection: i.collapseSelection,
          ),
        ),
    ExtendSelectionToNextWordBoundaryIntent:
        _SwapOnRtl<ExtendSelectionToNextWordBoundaryIntent>(
          () => widget.controller,
          (i) => ExtendSelectionToNextWordBoundaryIntent(
            forward: !i.forward,
            collapseSelection: i.collapseSelection,
          ),
        ),
    ExtendSelectionToNextWordBoundaryOrCaretLocationIntent:
        _SwapOnRtl<ExtendSelectionToNextWordBoundaryOrCaretLocationIntent>(
          () => widget.controller,
          (i) => ExtendSelectionToNextWordBoundaryOrCaretLocationIntent(
            forward: !i.forward,
          ),
        ),
  };

  @override
  void initState() {
    super.initState();
    widget.controller.readOnly = widget.readOnly;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
  }

  @override
  void didUpdateWidget(CommentEditor old) {
    super.didUpdateWidget(old);
    widget.controller.readOnly = widget.readOnly;
    _configure();
  }

  void _configure() {
    // During a build: update the document quietly (the editor below builds
    // with it), and let listeners above know after the frame. Quill reads
    // `direction: rtl` relative to the ambient direction, so a locale
    // switch rewrites it here.
    final changed = widget.controller.configure(
      direction: widget.direction,
      fallback: Directionality.of(context),
      notify: false,
    );
    if (!changed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.refresh();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _ownFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? ComposerStyle.fromTheme(Theme.of(context));
    final embed = widget.embedBuilder ?? defaultCommentEmbed(style);
    final minHeight = MediaQuery.textScalerOf(
      context,
    ).scale(style.editorMinHeight);
    // With a remote the editor is a stop until OK (see RemoteEditGate). It
    // starts out editing: it only gets the focus when OK opened it.
    return RemoteEditGate(
      editing: true,
      builder: (context, {required locked}) {
        widget.controller.readOnly = widget.readOnly || locked;
        return Actions(
          actions: _arrowActions,
          child: Stack(
            children: [
              QuillEditor(
                key: widget.quillKey,
                controller: widget.controller,
                focusNode: _focus,
                scrollController: _scroll,
                config: QuillEditorConfig(
                  padding: style.editorPadding,
                  // Room for the same lines at any text size.
                  minHeight: minHeight,
                  maxHeight: math.max(minHeight, style.editorMaxHeight),
                  autoFocus: widget.autofocus,
                  keyboardAppearance: Theme.of(context).brightness,
                  customStyles: style.quillStyles(),
                  customStyleBuilder: (attribute) => attribute.key == spoilerKey
                      ? TextStyle(backgroundColor: style.spoilerBackground)
                      : const TextStyle(),
                  showCodeBlockLineNumbers: false,
                  onLaunchUrl: _ignoreLink,
                  linkActionPickerDelegate: _noLinkMenu,
                  embedBuilders: [
                    _CommentEmbed(imageEmbed, embed),
                    _CommentEmbed(uploadEmbed, embed),
                    _MentionEmbed(style),
                  ],
                  // The one hook that sees Enter before the text input does
                  // (the mention picker picks with it). Check it on every quill
                  // upgrade.
                  // ignore: experimental_member_use
                  onKeyPressed: switch (widget.onKeyPressed) {
                    final onKey? => (event, _) => onKey(event),
                    null => null,
                  },
                  unknownEmbedBuilder: const _NoEmbed(),
                ),
              ),
              if (widget.placeholder case final placeholder?)
                _Placeholder(
                  controller: widget.controller,
                  text: placeholder,
                  style: style,
                ),
            ],
          ),
        );
      },
    );
  }
}

void _ignoreLink(String url) {}

Future<LinkMenuAction> _noLinkMenu(
  BuildContext context,
  String link,
  Node node,
) async => LinkMenuAction.none;

/// Images as previews; anything else takes no room.
CommentEmbedBuilder defaultCommentEmbed(ComposerStyle style) =>
    (context, embed, {required inline}) {
      final image = imageOf(embed.toJson());
      if (image == null) return const SizedBox.shrink();
      return inline
          ? EditorImage(source: image.source, style: style)
          : EditorImageRow(
              image: editorNetworkImage(image.source),
              style: style,
            );
    };

/// An uploaded image. The image host may send no CORS headers, so on the web
/// it can fall back to an `<img>` element.
ImageProvider editorNetworkImage(String source) => NetworkImage(
  source,
  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
);

/// Alone on its line, the whole line (quill's expanded embed); beside text,
/// inline. Copied as nothing (quill copies embeds as U+FFFC).
class _CommentEmbed extends EmbedBuilder {
  const _CommentEmbed(this.key, this.builder);

  @override
  final String key;
  final CommentEmbedBuilder builder;

  @override
  bool get expanded => true;

  @override
  String toPlainText(Embed node) => '';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      builder(context, embedContext.node.value, inline: embedContext.inline);
}

/// A mention: `@Name` in the link colour, semi-bold, as readers see it once
/// posted. One atom: the caret steps over it, Backspace takes it whole.
class _MentionEmbed extends EmbedBuilder {
  const _MentionEmbed(this.style);

  final ComposerStyle style;

  @override
  String get key => mentionEmbed;

  @override
  bool get expanded => false;

  /// On the text's baseline: quill's default (bottom) adds the atom's
  /// descent above the line, so its line would be taller than the others.
  @override
  WidgetSpan buildWidgetSpan(Widget widget) => WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: widget,
  );

  @override
  String toPlainText(Embed node) {
    final mention = mentionOf(node.value.toJson());
    return mention == null ? '' : '@${mention.label}';
  }

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final mention = mentionOf(embedContext.node.value.toJson());
    if (mention == null) return const SizedBox.shrink();
    return Text(
      // A name keeps its own direction inside the line.
      '\u2068@${mention.label}\u2069',
      style: style.textStyle.copyWith(
        color: style.linkColor,
        fontWeight: style.strongWeight,
      ),
      // One body line high whatever font draws the isolate marks, so the
      // line it sits in is as high as the others.
      strutStyle: StrutStyle.fromTextStyle(
        style.textStyle,
        forceStrutHeight: true,
        leadingDistribution: TextLeadingDistribution.proportional,
      ),
    );
  }
}

class _NoEmbed extends EmbedBuilder {
  const _NoEmbed();

  @override
  String get key => '';

  @override
  bool get expanded => false;

  @override
  String toPlainText(Embed node) => '';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const SizedBox.shrink();
}

/// An image on a row of its own: as wide as the line allows, keeping its
/// shape, at most [ComposerStyle.imagePreviewMaxHeight] high, at the start of
/// the line; [overlay] over it (progress, a remove button).
class EditorImageRow extends StatelessWidget {
  const EditorImageRow({
    super.key,
    required this.image,
    required this.style,
    this.overlay = const [],
    this.failed = false,
  });

  final ImageProvider image;
  final ComposerStyle style;
  final List<Widget> overlay;

  /// Outlined in the error colour.
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(ComntoScale.radiusField);
    final height = style.imagePreviewMaxHeight;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ComntoScale.space1),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: radius,
              child: FitImage(
                maxWidth: double.infinity,
                maxHeight: height,
                child: Image(
                  // A picked phone photo is decoded no larger than shown. A
                  // network image is the server's medium size already (and
                  // on the web may be an <img> element, which cannot be).
                  image: image is MemoryImage
                      ? ResizeImage.resizeIfNeeded(
                          null,
                          (height * dpr).round(),
                          image,
                        )
                      : image,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  frameBuilder: (context, child, frame, sync) =>
                      frame == null && !sync
                      ? ColoredBox(
                          color: style.imagePlaceholderColor,
                          child: child,
                        )
                      : child,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: style.imagePlaceholderColor,
                    child: Center(
                      child: CommentsIconView(
                        style.icons.image,
                        size: ComntoScale.iconTool,
                        color: style.toolbarIconColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ...overlay,
            if (failed)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(color: style.errorColor, width: 2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class EditorImage extends StatelessWidget {
  const EditorImage({super.key, required this.source, required this.style});

  final String source;
  final ComposerStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(ComntoScale.space1),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(ComntoScale.radiusSmall),
      child: Container(
        width: style.imageSize,
        height: style.imageSize,
        color: style.imagePlaceholderColor,
        child: Image.network(
          source,
          fit: BoxFit.cover,
          // The image host may send no CORS headers.
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          errorBuilder: (_, _, _) => Center(
            child: CommentsIconView(
              style.icons.image,
              size: ComntoScale.iconTool,
              color: style.toolbarIconColor,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.controller,
    required this.text,
    required this.style,
  });

  final CommentEditorController controller;
  final String text;
  final ComposerStyle style;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      // A new document is one empty line.
      if (controller.document.length > 1) return const SizedBox.shrink();
      return Positioned.fill(
        child: IgnorePointer(
          child: Padding(
            padding: style.editorPadding,
            child: Text(
              text,
              style: style.placeholderStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    },
  );
}

/// Overrides one of quill's caret-movement actions: on a right-to-left
/// line the key moves the other way in text order, so Left goes left.
class _SwapOnRtl<T extends Intent> extends Action<T> {
  _SwapOnRtl(this.controller, this.swap);

  final CommentEditorController Function() controller;
  final T Function(T intent) swap;

  @override
  bool isEnabled(T intent) => callingAction?.isEnabled(intent) ?? false;

  @override
  bool consumesKey(T intent) => callingAction?.consumesKey(intent) ?? false;

  @override
  Object? invoke(T intent) {
    final c = controller();
    final rtl = c.directionAt(c.selection.extentOffset) == TextDirection.rtl;
    return callingAction?.invoke(rtl ? swap(intent) : intent);
  }
}
