// Comment body <-> server HTML, independent of the editor library; internal.
//
// An editor adapter (flutter_quill today) only converts its own document to and
// from the draft model below. Normalising, writing HTML, counting length and
// reading stored HTML are shared, so swapping the editor library means
// writing one new adapter.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';

import '../rendering/document.dart';

/// Converts between an editor's document type [D] and the server's HTML
/// subset.
abstract interface class CommentBodyCodec<D> {
  /// Reads stored HTML into an editor document. Never throws.
  D decode(String html);

  /// The body as it will be sent.
  EncodedBody encode(D document);
}

/// A body ready to send: normalised blocks, their HTML and their length.
final class EncodedBody {
  EncodedBody(List<DraftBlock> blocks) : blocks = tidyDraft(blocks);

  final List<DraftBlock> blocks;

  /// Empty when the body has no content (an empty comment).
  late final String html = writeBodyHtml(blocks);

  /// The length the site's maximum applies to (see [visibleLength]).
  late final int visibleLength = visibleLengthOf(blocks);

  late final int imageCount = blocks
      .whereType<DraftParagraph>()
      .expand((p) => p.inlines)
      .whereType<DraftImage>()
      .length;

  bool get isEmpty => blocks.isEmpty;

  /// Whether anything is written, by the web editor's rule: text outside
  /// mentions that is not only whitespace, or an image. A body of mentions
  /// alone (a reply's prefill) has nothing written in it.
  late final bool hasContent = blocks.any(
    (block) => switch (block) {
      DraftCodeBlock(:final text) => jsTrim(text).isNotEmpty,
      DraftParagraph(:final inlines) => inlines.any(
        (inline) => switch (inline) {
          DraftText(:final text) => jsTrim(text).isNotEmpty,
          DraftImage() => true,
          DraftMention() => false,
        },
      ),
    },
  );
}

// ---------------------------------------------------------------------------
// Draft model: what the server can store, nothing more.
// ---------------------------------------------------------------------------

sealed class DraftBlock {
  const DraftBlock();
}

final class DraftParagraph extends DraftBlock {
  const DraftParagraph(this.inlines);

  final List<DraftInline> inlines;

  @override
  bool operator ==(Object other) =>
      other is DraftParagraph && listEquals(other.inlines, inlines);

  @override
  int get hashCode => Object.hashAll(inlines);

  @override
  String toString() => 'p$inlines';
}

final class DraftCodeBlock extends DraftBlock {
  const DraftCodeBlock(this.text);

  /// Lines joined by `\n`.
  final String text;

  @override
  bool operator ==(Object other) =>
      other is DraftCodeBlock && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'pre(${text.replaceAll('\n', r'\n')})';
}

sealed class DraftInline {
  const DraftInline(this.marks);

  final DraftMarks marks;
}

/// Text; a `\n` in it is a line break inside the paragraph (`<br>`).
final class DraftText extends DraftInline {
  const DraftText(this.text, [super.marks = DraftMarks.none]);

  final String text;

  @override
  bool operator ==(Object other) =>
      other is DraftText && other.text == text && other.marks == marks;

  @override
  int get hashCode => Object.hash(text, marks);

  @override
  String toString() => '"${text.replaceAll('\n', r'\n')}"$marks';
}

/// An image: `src` is shown, `href` (the original upload) wraps it in a link.
/// [marks] never carries a link: the image's own [href] is its link.
final class DraftImage extends DraftInline {
  const DraftImage(this.src, {this.href, DraftMarks marks = DraftMarks.none})
    : super(marks);

  final String src;
  final String? href;

  @override
  bool operator ==(Object other) =>
      other is DraftImage &&
      other.src == src &&
      other.href == href &&
      other.marks == marks;

  @override
  int get hashCode => Object.hash(src, href, marks);

  @override
  String toString() => 'img($src, $href)$marks';
}

/// A mention of a user, written as the web editor writes it:
/// `<span data-type="mention" data-id="{id}" data-label="{label}">@{label}</span>`,
/// with no `data-id` for a guest (the server notifies only by `data-id`). Like
/// an image, [marks] never carries a link.
final class DraftMention extends DraftInline {
  const DraftMention(this.label, {this.id, DraftMarks marks = DraftMarks.none})
    : super(marks);

  final String? id;
  final String label;

  /// What readers see, and what the server counts.
  String get text => '@$label';

  @override
  bool operator ==(Object other) =>
      other is DraftMention &&
      other.id == id &&
      other.label == label &&
      other.marks == marks;

  @override
  int get hashCode => Object.hash(id, label, marks);

  @override
  String toString() => 'mention($id, $label)$marks';
}

@immutable
final class DraftMarks {
  const DraftMarks({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.spoiler = false,
    this.code = false,
    this.link,
  });

  static const none = DraftMarks();

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final bool spoiler;
  final bool code;
  final String? link;

  DraftMarks copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    bool? spoiler,
    bool? code,
    String? link,
  }) => DraftMarks(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
    spoiler: spoiler ?? this.spoiler,
    code: code ?? this.code,
    link: link ?? this.link,
  );

  DraftMarks withoutLink() => DraftMarks(
    bold: bold,
    italic: italic,
    underline: underline,
    strike: strike,
    spoiler: spoiler,
    code: code,
  );

  @override
  bool operator ==(Object other) =>
      other is DraftMarks &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline &&
      other.strike == strike &&
      other.spoiler == spoiler &&
      other.code == code &&
      other.link == link;

  @override
  int get hashCode =>
      Object.hash(bold, italic, underline, strike, spoiler, code, link);

  @override
  String toString() {
    final names = [
      if (link != null) 'a($link)',
      if (bold) 'b',
      if (italic) 'i',
      if (underline) 'u',
      if (strike) 's',
      if (spoiler) 'spoiler',
      if (code) 'code',
    ];
    return names.isEmpty ? '' : '{${names.join(' ')}}';
  }
}

// ---------------------------------------------------------------------------
// Normalising.
// ---------------------------------------------------------------------------

/// The blocks as they are sent:
/// - adjacent text with the same marks merged; a paragraph's trailing line
///   breaks dropped (a final `<br>` shows nothing);
/// - a paragraph with nothing but whitespace and line breaks is blank;
/// - a code block loses its leading blank lines and trailing whitespace, and
///   is blank when nothing is left;
/// - runs of blank paragraphs collapse to one, and none are kept at either
///   end. Nothing left means an empty comment.
List<DraftBlock> tidyDraft(List<DraftBlock> blocks) {
  final out = <DraftBlock>[];
  for (final block in blocks) {
    final tidy = switch (block) {
      DraftParagraph() => _tidyParagraph(block),
      DraftCodeBlock() => _tidyCode(block),
    };
    if (_isBlank(tidy) && (out.isEmpty || _isBlank(out.last))) continue;
    out.add(tidy);
  }
  while (out.isNotEmpty && _isBlank(out.last)) {
    out.removeLast();
  }
  return out;
}

const _blank = DraftParagraph([]);

bool _isBlank(DraftBlock block) =>
    block is DraftParagraph && block.inlines.isEmpty;

DraftBlock _tidyParagraph(DraftParagraph p) {
  final merged = <DraftInline>[];
  for (final inline in p.inlines) {
    if (inline is DraftText && inline.text.isEmpty) continue;
    final last = merged.isEmpty ? null : merged.last;
    if (inline is DraftText &&
        last is DraftText &&
        last.marks == inline.marks) {
      merged[merged.length - 1] = DraftText(
        last.text + inline.text,
        last.marks,
      );
    } else {
      merged.add(inline);
    }
  }
  // A final break ends the last line rather than starting a new one.
  while (merged.isNotEmpty) {
    final last = merged.last;
    if (last is! DraftText || !last.text.endsWith('\n')) break;
    final text = last.text.replaceFirst(RegExp(r'\n+$'), '');
    if (text.isEmpty) {
      merged.removeLast();
    } else {
      merged[merged.length - 1] = DraftText(text, last.marks);
    }
  }
  final hasContent = merged.any(
    (i) =>
        i is DraftImage ||
        i is DraftMention ||
        (i is DraftText && !isJsBlank(i.text)),
  );
  return hasContent ? DraftParagraph(List.unmodifiable(merged)) : _blank;
}

DraftBlock _tidyCode(DraftCodeBlock block) {
  final lines = block.text.split('\n');
  while (lines.isNotEmpty && isJsBlank(lines.first)) {
    lines.removeAt(0);
  }
  final text = jsTrimRight(lines.join('\n'));
  return text.isEmpty ? _blank : DraftCodeBlock(text);
}

// ---------------------------------------------------------------------------
// Length: exactly the server's `visibleTextLength`.
// ---------------------------------------------------------------------------

/// The server's rule for `max_comment_length`: the text a reader sees, with
/// entities decoded; markup, images, paragraph boundaries and `<br>` count
/// nothing; the text of spoilers, inline code and code blocks counts (a code
/// block's own line breaks included); a mention counts as its `@Label`;
/// U+00A0 is a space; the whole text is trimmed as JavaScript's `trim`
/// trims; Unicode code points are counted.
int visibleLengthOf(List<DraftBlock> blocks) {
  final text = StringBuffer();
  for (final block in blocks) {
    switch (block) {
      case DraftParagraph(:final inlines):
        for (final inline in inlines) {
          switch (inline) {
            case DraftText():
              text.write(inline.text.replaceAll('\n', ''));
            case DraftMention():
              text.write(inline.text);
            case DraftImage():
          }
        }
      case DraftCodeBlock(text: final code):
        text.write(code);
    }
  }
  // The server turns U+00A0 into a space first; that changes no count, and
  // trimming strips U+00A0 too.
  return jsTrim(text.toString()).runes.length;
}

/// JavaScript's whitespace for `String.prototype.trim` (WhiteSpace and
/// LineTerminator). Dart's `trim` also strips U+0085, which JavaScript keeps.
bool isJsSpace(int c) =>
    c == 0x09 ||
    c == 0x0A ||
    c == 0x0B ||
    c == 0x0C ||
    c == 0x0D ||
    c == 0x20 ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000 ||
    c == 0xFEFF;

bool isJsBlank(String s) => s.codeUnits.every(isJsSpace);

String jsTrim(String s) => jsTrimRight(_jsTrimLeft(s));

String _jsTrimLeft(String s) {
  var start = 0;
  while (start < s.length && isJsSpace(s.codeUnitAt(start))) {
    start++;
  }
  return s.substring(start);
}

String jsTrimRight(String s) {
  var end = s.length;
  while (end > 0 && isJsSpace(s.codeUnitAt(end - 1))) {
    end--;
  }
  return s.substring(0, end);
}

// ---------------------------------------------------------------------------
// Writing HTML.
// ---------------------------------------------------------------------------

/// Inline tags in their one nesting order, outermost first. `mark` is
/// outermost so a spoiler is one `<mark>` whatever formatting or links it
/// holds (readers reveal each `<mark>` separately); the rest is the web
/// editor's order.
enum _Tag { mark, a, strong, em, u, s, code }

const _linkAttrs = 'target="_blank" rel="noopener noreferrer nofollow"';

/// Writes tidy blocks as the server stores them: `<p>` and `<pre><code>`
/// at the top level, the inline tags of the subset, `<br />`, text escaped
/// (`& < >`, and `"` in attributes). Never a `dir`, class or style.
String writeBodyHtml(List<DraftBlock> blocks) {
  final out = StringBuffer();
  for (final block in blocks) {
    switch (block) {
      case DraftParagraph(:final inlines):
        out.write('<p>');
        _writeInlines(out, inlines);
        out.write('</p>');
      case DraftCodeBlock(:final text):
        out
          ..write('<pre><code>')
          ..write(escapeHtmlText(text))
          ..write('</code></pre>');
    }
  }
  return out.toString();
}

List<(_Tag, String?)> _tagsOf(DraftMarks m) => [
  if (m.spoiler) (_Tag.mark, null),
  if (m.link != null) (_Tag.a, m.link),
  if (m.bold) (_Tag.strong, null),
  if (m.italic) (_Tag.em, null),
  if (m.underline) (_Tag.u, null),
  if (m.strike) (_Tag.s, null),
  if (m.code) (_Tag.code, null),
];

void _writeInlines(StringBuffer out, List<DraftInline> inlines) {
  // Open tags, outermost first. Neighbours share the tags they have in
  // common: `<strong>a<em>b</em></strong>`.
  final open = <(_Tag, String?)>[];
  for (final inline in inlines) {
    final want = _tagsOf(
      inline is DraftText ? inline.marks : inline.marks.withoutLink(),
    );
    var common = 0;
    while (common < open.length &&
        common < want.length &&
        open[common] == want[common]) {
      common++;
    }
    while (open.length > common) {
      out.write('</${open.removeLast().$1.name}>');
    }
    for (final tag in want.skip(common)) {
      out.write(
        tag.$1 == _Tag.a
            ? '<a href="${escapeHtmlAttribute(tag.$2!)}" $_linkAttrs>'
            : '<${tag.$1.name}>',
      );
      open.add(tag);
    }
    switch (inline) {
      case DraftText(:final text):
        out.write(text.split('\n').map(escapeHtmlText).join('<br />'));
      case DraftImage(:final src, :final href):
        final img = '<img src="${escapeHtmlAttribute(src)}" alt="" />';
        out.write(
          href == null
              ? img
              : '<a href="${escapeHtmlAttribute(href)}" $_linkAttrs>$img</a>',
        );
      case DraftMention(:final id, :final label, :final text):
        out
          ..write('<span data-type="mention"')
          ..write(id == null ? '' : ' data-id="${escapeHtmlAttribute(id)}"')
          ..write(' data-label="${escapeHtmlAttribute(label)}">')
          ..write(escapeHtmlText(text))
          ..write('</span>');
    }
  }
  while (open.isNotEmpty) {
    out.write('</${open.removeLast().$1.name}>');
  }
}

String escapeHtmlText(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String escapeHtmlAttribute(String s) =>
    escapeHtmlText(s).replaceAll('"', '&quot;');

// ---------------------------------------------------------------------------
// Reading stored HTML: through the rendering parser, so the editor shows a
// body exactly as readers see it.
// ---------------------------------------------------------------------------

List<DraftBlock> draftFromHtml(String html) =>
    draftFromDocument(CommentDocument.parse(html));

List<DraftBlock> draftFromDocument(CommentDocument document) => [
  for (final block in document.blocks)
    switch (block) {
      ParagraphBlock(:final children) => DraftParagraph(
        _draftInlines(children, DraftMarks.none),
      ),
      CodeBlock(:final text) => DraftCodeBlock(text),
    },
];

List<DraftInline> _draftInlines(List<BodyInline> inlines, DraftMarks marks) => [
  for (final inline in inlines) ..._draftInline(inline, marks),
];

List<DraftInline> _draftInline(BodyInline inline, DraftMarks marks) {
  switch (inline) {
    case TextInline(:final text):
      return [DraftText(text, marks)];
    case CodeInline(:final text):
      return [DraftText(text, marks.copyWith(code: true))];
    case LineBreakInline():
      return [DraftText('\n', marks)];
    case MentionInline(:final text, :final userId, :final name):
      if (name == null) return [DraftText(text, marks)];
      return [DraftMention(name, id: userId, marks: marks.withoutLink())];
    case ImageInline(:final src):
      return [
        DraftImage(
          src.toString(),
          href: marks.link,
          marks: marks.withoutLink(),
        ),
      ];
    case MarkInline(:final mark, :final children):
      return _draftInlines(children, switch (mark) {
        InlineMark.bold => marks.copyWith(bold: true),
        InlineMark.italic => marks.copyWith(italic: true),
        InlineMark.underline => marks.copyWith(underline: true),
        InlineMark.strike => marks.copyWith(strike: true),
      });
    case LinkInline(:final uri, :final children):
      return _draftInlines(children, marks.copyWith(link: uri.toString()));
    case SpoilerInline(:final children):
      return _draftInlines(children, marks.copyWith(spoiler: true));
  }
}
