// Server HTML → CommentDocument; internal, not exported.
// ignore_for_file: public_member_api_docs

import '../data/mapping.dart' show plainName;
import 'document.dart';
import 'html_dom.dart';
import 'safe_urls.dart';

/// Parses a comment body. Never throws.
///
/// The server stores a sanitised subset (see docs). Anything outside it is
/// read the way the server's own sanitiser reads it: unknown tags are
/// unwrapped, block-level ones become paragraphs or line breaks, and code,
/// media and form elements are dropped with their content. Whitespace is
/// collapsed as a browser collapses it, since the web widget shows bodies
/// through the browser.
CommentDocument parseCommentBody(String html) {
  try {
    return CommentDocument(_tidy(_blocks(parseHtmlFragment(html))));
  } on Object {
    // Unreachable by design; never let a body break the comment list.
    final text = decodeEntities(html.replaceAll(RegExp('<[^>]*>'), ' '));
    final words = text.replaceAll(_spaceRun, ' ').trim();
    return CommentDocument([
      if (words.isNotEmpty) ParagraphBlock([TextInline(words)]),
    ]);
  }
}

/// Dropped with everything inside them, as the server drops them.
const _droppedWithContent = {
  'script', 'style', 'template', 'noscript', 'iframe', 'frame', 'frameset', //
  'noframes', 'noembed', 'object', 'embed', 'applet', 'svg', 'math', 'canvas',
  'audio', 'video', 'head', 'title', 'textarea', 'select', 'datalist',
  'button',
};

/// Block elements the server dissolves: their content becomes paragraphs at
/// the top level, or lines set off by breaks inside a paragraph.
const _dissolvedBlocks = {
  'address', 'article', 'aside', 'blockquote', 'caption', 'center', 'dd', //
  'details', 'div', 'dl', 'dt', 'fieldset', 'figcaption', 'figure', 'footer',
  'form', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'hgroup', 'hr', 'li',
  'main', 'nav', 'ol', 'section', 'summary', 'table', 'tbody', 'td', 'tfoot',
  'th', 'thead', 'tr', 'ul', 'p', 'pre',
};

const _marks = {
  'strong': InlineMark.bold,
  'b': InlineMark.bold,
  'em': InlineMark.italic,
  'i': InlineMark.italic,
  'u': InlineMark.underline,
  's': InlineMark.strike,
  'strike': InlineMark.strike,
  'del': InlineMark.strike,
};

final _spaceRun = RegExp('[ \t\n\r\f]+');
final _spaceOrWord = RegExp('[ \t\n\r\f]+|[^ \t\n\r\f]+');

List<BodyBlock> _blocks(List<HtmlNode> nodes) {
  final out = <BodyBlock>[];
  var run = <HtmlNode>[];
  void flush() {
    if (run.isEmpty) return;
    final paragraph = _InlineBuilder().paragraph(run);
    if (paragraph.children.isNotEmpty) out.add(paragraph);
    run = [];
  }

  for (final node in nodes) {
    if (node is! HtmlElement) {
      run.add(node);
      continue;
    }
    final name = node.name;
    if (_droppedWithContent.contains(name)) continue;
    if (name == 'p') {
      flush();
      out.add(_InlineBuilder().paragraph(node.children));
    } else if (name == 'pre') {
      flush();
      final text = _codeText(node);
      if (text.isNotEmpty) out.add(CodeBlock(text));
    } else if (_dissolvedBlocks.contains(name)) {
      flush();
      out.addAll(_blocks(node.children));
    } else if (name == 'img') {
      flush();
      run.add(node);
      flush();
    } else {
      run.add(node);
    }
  }
  flush();
  return out;
}

/// Blank paragraphs are the editor's blank lines: keep one between blocks,
/// none at either end.
List<BodyBlock> _tidy(List<BodyBlock> blocks) {
  bool blank(BodyBlock b) => b is ParagraphBlock && b.children.isEmpty;
  final out = <BodyBlock>[];
  for (final block in blocks) {
    if (blank(block) && (out.isEmpty || blank(out.last))) continue;
    out.add(block);
  }
  while (out.isNotEmpty && blank(out.last)) {
    out.removeLast();
  }
  return out;
}

/// A code block's text: line breaks kept, markup ignored. A newline right
/// after `<pre>` is not content (HTML), nor are trailing ones.
String _codeText(HtmlElement pre) {
  final buffer = StringBuffer();
  void walk(List<HtmlNode> nodes) {
    for (final node in nodes) {
      switch (node) {
        case HtmlText(:final data):
          buffer.write(data);
        case HtmlElement(:final name, :final children):
          if (name == 'br') {
            buffer.write('\n');
          } else if (!_droppedWithContent.contains(name)) {
            walk(children);
          }
      }
    }
  }

  walk(pre.children);
  var text = buffer.toString().replaceAll('\r\n', '\n');
  if (text.startsWith('\n')) text = text.substring(1);
  return text.replaceFirst(RegExp(r'\s+$'), '');
}

/// A paragraph's inline content while it is being built: text leaves stay
/// mutable so collapsed whitespace can be placed where a browser keeps it.
final class _Leaf {
  _Leaf({required this.code});

  final bool code;
  final text = StringBuffer();
}

enum _BoxKind { root, mark, link, spoiler }

final class _Box {
  _Box(this.kind, [this.mark, this.uri]);

  final _BoxKind kind;
  final InlineMark? mark;
  final Uri? uri;

  /// [_Leaf], [_Box] or an atom ([BodyInline]).
  final List<Object> children = [];
}

class _InlineBuilder {
  final _root = _Box(_BoxKind.root);
  late _Box _box = _root;
  int _codeDepth = 0;
  Uri? _link;
  bool _inSpoiler = false;

  /// No content on the current line yet: leading spaces are dropped.
  bool _lineStart = true;

  /// The leaf holding the first space of a collapsed run, written only when
  /// more content follows on the same line.
  _Leaf? _pendingSpace;

  /// A dissolved block ended; the next content starts a new line.
  bool _breakPending = false;
  int _breakRun = 0;
  (_Box, LineBreakInline)? _trailingBreak;

  ParagraphBlock paragraph(List<HtmlNode> nodes) {
    _walk(nodes);
    // A final `<br>` ends the last line rather than starting a new one.
    // Breaks are one const instance, so remove the last, not the first.
    final trailing = _trailingBreak;
    if (trailing != null) {
      final children = trailing.$1.children;
      children.removeAt(children.lastIndexOf(trailing.$2));
    }
    return ParagraphBlock(_freeze(_root));
  }

  void _walk(List<HtmlNode> nodes) {
    for (final node in nodes) {
      switch (node) {
        case HtmlText(:final data):
          _text(data);
        case HtmlElement():
          _element(node);
      }
    }
  }

  void _element(HtmlElement el) {
    final name = el.name;
    if (_droppedWithContent.contains(name)) return;
    switch (name) {
      case 'br':
        _lineBreak();
      case 'img':
        _image(el);
      case 'span' when el.attributes['data-type'] == 'mention':
        _mention(el);
      case 'code':
        _codeDepth++;
        _walk(el.children);
        _codeDepth--;
      case 'a':
        final uri = safeLinkUri(el.attributes['href']);
        if (uri == null || _link != null) {
          _walk(el.children);
        } else {
          _link = uri;
          _inBox(_Box(_BoxKind.link, null, uri), el.children);
          _link = null;
        }
      case 'mark':
        if (_inSpoiler) {
          _walk(el.children);
        } else {
          _inSpoiler = true;
          _inBox(_Box(_BoxKind.spoiler), el.children);
          _inSpoiler = false;
        }
      default:
        final mark = _marks[name];
        if (mark != null) {
          _inBox(_Box(_BoxKind.mark, mark), el.children);
        } else if (_dissolvedBlocks.contains(name)) {
          // A paragraph or code block nested in a paragraph: its own lines.
          if (!_lineStart) _lineBreak();
          if (name == 'pre') _codeDepth++;
          _walk(el.children);
          if (name == 'pre') _codeDepth--;
          if (!_lineStart) _breakPending = true;
        } else {
          _walk(el.children);
        }
    }
  }

  void _inBox(_Box box, List<HtmlNode> children) {
    final parent = _box;
    parent.children.add(box);
    _box = box;
    _walk(children);
    _box = parent;
  }

  void _text(String data) {
    for (final match in _spaceOrWord.allMatches(data)) {
      final part = match[0]!;
      if (_isSpace(part.codeUnitAt(0))) {
        if (!_lineStart && _pendingSpace == null) _pendingSpace = _leaf();
      } else {
        _beforeContent();
        _leaf().text.write(part);
      }
    }
  }

  /// The text leaf at the end of the current box, for the current code state.
  _Leaf _leaf() {
    final code = _codeDepth > 0;
    final last = _box.children.isEmpty ? null : _box.children.last;
    if (last is _Leaf && last.code == code) return last;
    final leaf = _Leaf(code: code);
    _box.children.add(leaf);
    return leaf;
  }

  void _beforeContent() {
    if (_breakPending) {
      _breakPending = false;
      _lineBreak();
    }
    _pendingSpace?.text.write(' ');
    _pendingSpace = null;
    _lineStart = false;
    _breakRun = 0;
    _trailingBreak = null;
  }

  void _lineBreak() {
    _breakPending = false;
    _pendingSpace = null;
    _lineStart = true;
    // Rows saved before a server fix hold doubled runs (2, 4, 8, 16).
    // Two is a blank line; more only stretch the comment.
    if (_breakRun >= 2) return;
    _breakRun++;
    const br = LineBreakInline();
    _box.children.add(br);
    _trailingBreak = (_box, br);
  }

  void _image(HtmlElement el) {
    final src = safeImageUri(el.attributes['src']);
    if (src == null) return;
    _pendingSpace = null;
    _beforeContent();
    final alt = el.attributes['alt']?.trim();
    final width = _pixels(el.attributes['width']);
    final height = _pixels(el.attributes['height']);
    final sized = width != null && height != null;
    _box.children.add(
      ImageInline(
        src: src,
        original: originalImageUri(src, _link),
        alt: alt == null || alt.isEmpty ? null : alt,
        width: sized ? width : null,
        height: sized ? height : null,
      ),
    );
    // Images sit on their own line, so spaces around them do not show.
    _lineStart = true;
  }

  /// A positive whole number of pixels (`"640"`), else null.
  static int? _pixels(String? value) {
    final text = value?.trim();
    if (text == null || !RegExp(r'^[0-9]+$').hasMatch(text)) return null;
    final n = int.tryParse(text);
    return n == null || n <= 0 ? null : n;
  }

  void _mention(HtmlElement el) {
    final rawLabel = plainName(
      el.attributes['data-label'] ?? el.attributes['data-username'],
    )?.trim();
    final label = rawLabel == null || rawLabel.isEmpty ? null : rawLabel;
    var text = plainName(
      _plainText(el.children),
    )!.replaceAll(_spaceRun, ' ').trim();
    if (text.isEmpty) {
      if (label == null) return;
      text = label.startsWith('@') ? label : '@$label';
    }
    _beforeContent();
    final id = (el.attributes['data-id'] ?? el.attributes['data-uuid'])?.trim();
    final rawUsername = plainName(
      el.attributes['data-username'],
    )?.replaceFirst(_leadingAt, '').trim();
    final cleanLabel = label?.replaceFirst(_leadingAt, '').trim();
    _box.children.add(
      MentionInline(
        text,
        userId: id == null || id.isEmpty ? null : id,
        label: cleanLabel == null || cleanLabel.isEmpty ? null : cleanLabel,
        username: rawUsername == null || rawUsername.isEmpty
            ? null
            : rawUsername,
      ),
    );
  }

  static final _leadingAt = RegExp(r'^@+');

  String _plainText(List<HtmlNode> nodes) {
    final buffer = StringBuffer();
    void walk(List<HtmlNode> nodes) {
      for (final node in nodes) {
        switch (node) {
          case HtmlText(:final data):
            buffer.write(data);
          case HtmlElement(:final name, :final children):
            if (!_droppedWithContent.contains(name)) walk(children);
        }
      }
    }

    walk(nodes);
    return buffer.toString();
  }

  static List<BodyInline> _freeze(_Box box) {
    final out = <BodyInline>[];
    for (final child in box.children) {
      switch (child) {
        case _Leaf(:final code, :final text):
          if (text.isEmpty) continue;
          final s = text.toString();
          out.add(code ? CodeInline(s) : TextInline(s));
        case _Box():
          final children = _freeze(child);
          if (children.isEmpty) continue;
          out.add(switch (child.kind) {
            _BoxKind.mark => MarkInline(child.mark!, children),
            _BoxKind.link => LinkInline(child.uri!, children),
            _BoxKind.spoiler => SpoilerInline(children),
            _BoxKind.root => throw StateError('nested root'),
          });
        case BodyInline():
          out.add(child);
      }
    }
    return out;
  }
}

bool _isSpace(int c) =>
    c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0C || c == 0x0D;
