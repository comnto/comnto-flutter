// The parsed form of a comment body; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'body_parser.dart';

/// A comment body: paragraphs and code blocks, parsed from the server's HTML.
final class CommentDocument {
  const CommentDocument(this.blocks);

  /// Parses server HTML. Never throws: anything unexpected becomes text.
  factory CommentDocument.parse(String html) => parseCommentBody(html);

  final List<BodyBlock> blocks;

  bool get isEmpty => blocks.isEmpty;

  /// Every image, in reading order.
  List<ImageInline> get images => [
    for (final block in blocks)
      if (block is ParagraphBlock) ...imagesIn(block.children),
  ];

  /// The text as written, one line per paragraph or code line. Images are left
  /// out; each spoiler becomes [spoiler], since its text may still be hidden on
  /// screen. Empty when there is nothing else.
  String plainText({String spoiler = ''}) {
    String inlineText(List<BodyInline> inlines) => inlines.map((inline) {
      return switch (inline) {
        TextInline(:final text) ||
        CodeInline(:final text) ||
        MentionInline(:final text) => text,
        LineBreakInline() => '\n',
        ImageInline() => '',
        SpoilerInline() => spoiler,
        ContainerInline(:final children) => inlineText(children),
      };
    }).join();

    final lines = <String>[];
    for (final block in blocks) {
      switch (block) {
        case CodeBlock(:final text):
          lines.add(text);
        case ParagraphBlock(:final children):
          final line = inlineText(children);
          // A paragraph of images only is not a blank line.
          if (children.isEmpty || line.trim().isNotEmpty) lines.add(line);
      }
    }
    return lines.join('\n').trim();
  }

  static Iterable<ImageInline> imagesIn(List<BodyInline> inlines) sync* {
    for (final inline in inlines) {
      switch (inline) {
        case ImageInline():
          yield inline;
        case ContainerInline(:final children):
          yield* imagesIn(children);
        default:
      }
    }
  }

  @override
  String toString() => blocks.join('\n');
}

sealed class BodyBlock {
  const BodyBlock();
}

/// A paragraph. One with no children is a blank line.
final class ParagraphBlock extends BodyBlock {
  const ParagraphBlock(this.children);

  final List<BodyInline> children;

  @override
  String toString() => 'p[${children.join(' ')}]';
}

/// A code block. Always laid out left to right, never wrapped.
final class CodeBlock extends BodyBlock {
  const CodeBlock(this.text);

  final String text;

  @override
  String toString() => 'pre[${_quote(text)}]';
}

sealed class BodyInline {
  const BodyInline();
}

final class TextInline extends BodyInline {
  const TextInline(this.text);

  final String text;

  @override
  String toString() => _quote(text);
}

final class CodeInline extends BodyInline {
  const CodeInline(this.text);

  final String text;

  @override
  String toString() => 'code[${_quote(text)}]';
}

final class LineBreakInline extends BodyInline {
  const LineBreakInline();

  @override
  String toString() => 'br';
}

/// A mention: `text` is what the server stored inside the span (`@Name`).
final class MentionInline extends BodyInline {
  const MentionInline(this.text, {this.userId, this.label, this.username});

  final String text;

  /// Null for a guest mention.
  final String? userId;

  /// The mentioned user's display name (`data-label`), if given.
  final String? label;

  /// The mentioned user's username (`data-username`), if given.
  final String? username;

  /// The display name from [label] or [text] without its leading `@`.
  String? get name {
    final stripped = (label ?? text).replaceFirst(_leadingAt, '').trim();
    return stripped.isEmpty ? null : stripped;
  }

  @override
  String toString() => 'mention[${_quote(text)}]';
}

final _leadingAt = RegExp(r'^@+');

/// An image: `src` is the thumbnail shown inline, `original` the full size
/// for the viewer (the surrounding link when it is on the image's own host,
/// otherwise `src` itself).
final class ImageInline extends BodyInline {
  const ImageInline({
    required this.src,
    required this.original,
    this.alt,
    this.width,
    this.height,
  }) : assert((width == null) == (height == null));

  final Uri src;
  final Uri original;
  final String? alt;

  /// The image's size in pixels from the `width` and `height` attributes, when
  /// both are positive whole numbers; null otherwise. Shapes the box shown
  /// while it loads.
  final int? width;
  final int? height;

  @override
  String toString() => original == src ? 'img[$src]' : 'img[$src => $original]';
}

/// An inline that holds others: formatting, a link or a spoiler.
sealed class ContainerInline extends BodyInline {
  const ContainerInline(this.children);

  final List<BodyInline> children;
}

enum InlineMark { bold, italic, underline, strike }

final class MarkInline extends ContainerInline {
  const MarkInline(this.mark, super.children);

  final InlineMark mark;

  @override
  String toString() => '${mark.name}[${children.join(' ')}]';
}

/// A link with a safe target (see `safe_urls.dart`).
final class LinkInline extends ContainerInline {
  const LinkInline(this.uri, super.children);

  final Uri uri;

  @override
  String toString() => 'a($uri)[${children.join(' ')}]';
}

/// A spoiler (`<mark>`), hidden until the reader reveals it.
final class SpoilerInline extends ContainerInline {
  const SpoilerInline(super.children);

  @override
  String toString() => 'spoiler[${children.join(' ')}]';
}

String _quote(String s) => '"${s.replaceAll('\n', r'\n')}"';
