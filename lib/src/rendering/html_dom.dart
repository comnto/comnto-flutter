// A small, lenient HTML reader for comment bodies; internal, not exported.
//
// It reads the server's sanitised subset and degrades gracefully on anything
// else: it never throws, an unterminated tag is text, a stray end tag is
// ignored, and nesting is capped so later recursive walks stay shallow.
// ignore_for_file: public_member_api_docs

sealed class HtmlNode {}

final class HtmlText extends HtmlNode {
  HtmlText(this.data);

  final String data;
}

final class HtmlElement extends HtmlNode {
  HtmlElement(this.name, this.attributes);

  /// Lower case.
  final String name;

  /// Lower-case names, entity-decoded values; the first of duplicates wins.
  final Map<String, String> attributes;
  final List<HtmlNode> children = [];
}

/// Elements deeper than this are not created; their text is kept in the
/// deepest allowed element. The server clamps at 11; older rows may be deeper.
const maxHtmlDepth = 32;

const _voidElements = {
  'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', //
  'meta', 'param', 'source', 'track', 'wbr',
};

/// Elements whose content is not markup. Their content is skipped; the
/// element itself is still created (empty) so callers can see it.
const _rawTextElements = {
  'script', 'style', 'textarea', 'title', 'xmp', 'iframe', 'noembed', //
  'noframes', 'noscript', 'plaintext',
};

/// Start tags that close an open `<p>`, as a browser does.
const _closesParagraph = {
  'address', 'article', 'aside', 'blockquote', 'details', 'div', 'dl', //
  'fieldset', 'figcaption', 'figure', 'footer', 'form', 'h1', 'h2', 'h3',
  'h4', 'h5', 'h6', 'header', 'hgroup', 'hr', 'main', 'nav', 'ol', 'p',
  'pre', 'section', 'table', 'ul',
};

/// Parses `html` into a list of top-level nodes.
List<HtmlNode> parseHtmlFragment(String html) => _TreeBuilder(html).build();

class _TreeBuilder {
  _TreeBuilder(this._s);

  final String _s;
  int _i = 0;
  final _root = HtmlElement('#root', const {});
  late final List<HtmlElement> _stack = [_root];
  final _text = StringBuffer();

  /// Start tags ignored because of [maxHtmlDepth], so their end tags can be
  /// ignored too.
  final _skipped = <String, int>{};

  List<HtmlNode> build() {
    final s = _s;
    while (_i < s.length) {
      final lt = s.indexOf('<', _i);
      if (lt < 0) {
        _text.write(decodeEntities(s.substring(_i)));
        break;
      }
      if (lt > _i) _text.write(decodeEntities(s.substring(_i, lt)));
      _i = lt;
      if (!_markup()) {
        _text.write('<');
        _i++;
      }
    }
    _flushText();
    return _root.children;
  }

  /// Reads markup at `<`. False when it is not markup (the `<` is text).
  bool _markup() {
    final s = _s;
    final next = _i + 1 < s.length ? s.codeUnitAt(_i + 1) : -1;
    if (s.startsWith('<!--', _i)) {
      final end = s.indexOf('-->', _i + 4);
      _i = end < 0 ? s.length : end + 3;
      return true;
    }
    if (next == 0x21 /* ! */ || next == 0x3F /* ? */ ) {
      final end = s.indexOf('>', _i);
      _i = end < 0 ? s.length : end + 1;
      return true;
    }
    if (next == 0x2F /* / */ ) {
      if (_i + 2 >= s.length || !_isAsciiLetter(s.codeUnitAt(_i + 2))) {
        return false;
      }
      final end = s.indexOf('>', _i);
      if (end < 0) return false;
      final name = _readName(_i + 2, end);
      _i = end + 1;
      _endTag(name);
      return true;
    }
    if (!_isAsciiLetter(next)) return false;
    final tag = _readStartTag();
    if (tag == null) return false;
    _startTag(tag.$1, tag.$2, selfClosing: tag.$3);
    return true;
  }

  String _readName(int from, int limit) {
    var j = from;
    while (j < limit) {
      final c = _s.codeUnitAt(j);
      if (_isSpace(c) || c == 0x2F || c == 0x3E) break;
      j++;
    }
    return _s.substring(from, j).toLowerCase();
  }

  /// Reads `<name attr="v" …>` from `_i`; null when the tag never closes.
  (String, Map<String, String>, bool)? _readStartTag() {
    final s = _s;
    var j = _i + 1;
    final name = _readName(j, s.length);
    j += name.length;
    final attributes = <String, String>{};
    var selfClosing = false;
    while (true) {
      while (j < s.length && _isSpace(s.codeUnitAt(j))) {
        j++;
      }
      if (j >= s.length) return null;
      final c = s.codeUnitAt(j);
      if (c == 0x3E /* > */ ) {
        j++;
        break;
      }
      if (c == 0x2F /* / */ ) {
        j++;
        if (j < s.length && s.codeUnitAt(j) == 0x3E) {
          selfClosing = true;
          j++;
          break;
        }
        continue;
      }
      final nameStart = j;
      while (j < s.length) {
        final d = s.codeUnitAt(j);
        if (_isSpace(d) || d == 0x2F || d == 0x3E || d == 0x3D) break;
        j++;
      }
      if (j == nameStart) j++; // a lone `=`: skip it
      final attr = s.substring(nameStart, j).toLowerCase();
      while (j < s.length && _isSpace(s.codeUnitAt(j))) {
        j++;
      }
      var value = '';
      if (j < s.length && s.codeUnitAt(j) == 0x3D /* = */ ) {
        j++;
        while (j < s.length && _isSpace(s.codeUnitAt(j))) {
          j++;
        }
        if (j >= s.length) return null;
        final q = s.codeUnitAt(j);
        if (q == 0x22 || q == 0x27) {
          final end = s.indexOf(String.fromCharCode(q), j + 1);
          if (end < 0) return null;
          value = s.substring(j + 1, end);
          j = end + 1;
        } else {
          final start = j;
          while (j < s.length &&
              !_isSpace(s.codeUnitAt(j)) &&
              s.codeUnitAt(j) != 0x3E) {
            j++;
          }
          value = s.substring(start, j);
        }
      }
      if (attr.isNotEmpty && attr != '=') {
        attributes.putIfAbsent(attr, () => decodeEntities(value));
      }
    }
    _i = j;
    return (name, attributes, selfClosing);
  }

  void _startTag(
    String name,
    Map<String, String> attributes, {
    required bool selfClosing,
  }) {
    _flushText();
    if (_closesParagraph.contains(name)) _closeParagraph();
    if (_stack.length > maxHtmlDepth) {
      if (!_voidElements.contains(name) && !selfClosing) {
        _skipped[name] = (_skipped[name] ?? 0) + 1;
      }
      if (_rawTextElements.contains(name)) _skipRawText(name);
      return;
    }
    final element = HtmlElement(name, attributes);
    _stack.last.children.add(element);
    if (_rawTextElements.contains(name)) {
      _skipRawText(name);
      return;
    }
    if (!_voidElements.contains(name) && !selfClosing) _stack.add(element);
  }

  void _skipRawText(String name) {
    var end = _s.indexOf('</', _i);
    while (end >= 0 && !_endTagNamed(end, name)) {
      end = _s.indexOf('</', end + 2);
    }
    if (end < 0) {
      _i = _s.length;
      return;
    }
    final close = _s.indexOf('>', end);
    _i = close < 0 ? _s.length : close + 1;
  }

  bool _endTagNamed(int at, String name) {
    final from = at + 2;
    if (from + name.length > _s.length) return false;
    return _s.substring(from, from + name.length).toLowerCase() == name;
  }

  void _endTag(String name) {
    _flushText();
    // A browser reads `</br>` as `<br>`.
    if (name == 'br') {
      _startTag('br', const {}, selfClosing: true);
      return;
    }
    final skipped = _skipped[name];
    if (skipped != null && skipped > 0) {
      _skipped[name] = skipped - 1;
      return;
    }
    for (var k = _stack.length - 1; k > 0; k--) {
      if (_stack[k].name == name) {
        _stack.removeRange(k, _stack.length);
        return;
      }
    }
  }

  void _closeParagraph() {
    for (var k = _stack.length - 1; k > 0; k--) {
      if (_stack[k].name == 'p') {
        _stack.removeRange(k, _stack.length);
        return;
      }
    }
  }

  void _flushText() {
    if (_text.isEmpty) return;
    _stack.last.children.add(HtmlText(_text.toString()));
    _text.clear();
  }
}

bool _isAsciiLetter(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

bool _isSpace(int c) =>
    c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0C || c == 0x0D;

/// Decodes character references: numeric ones, and the named ones in
/// [_namedEntities]. Unknown names stay as written, as in a browser.
String decodeEntities(String s) {
  var amp = s.indexOf('&');
  if (amp < 0) return s;
  final out = StringBuffer();
  var last = 0;
  while (amp >= 0) {
    final decoded = _entityAt(s, amp);
    if (decoded != null) {
      out
        ..write(s.substring(last, amp))
        ..write(decoded.$1);
      last = decoded.$2;
    }
    amp = s.indexOf('&', decoded?.$2 ?? amp + 1);
  }
  out.write(s.substring(last));
  return out.toString();
}

/// The text for a reference at `amp`, and the index after it.
(String, int)? _entityAt(String s, int amp) {
  var j = amp + 1;
  if (j >= s.length) return null;
  if (s.codeUnitAt(j) == 0x23 /* # */ ) {
    j++;
    var hex = false;
    if (j < s.length && (s.codeUnitAt(j) | 0x20) == 0x78 /* x */ ) {
      hex = true;
      j++;
    }
    final start = j;
    while (j < s.length && _isDigit(s.codeUnitAt(j), hex: hex)) {
      j++;
    }
    if (j == start) return null;
    final digits = s.substring(start, j);
    if (j < s.length && s.codeUnitAt(j) == 0x3B) j++;
    // Long digit runs overflow; they are invalid anyway.
    final value = digits.length > 8
        ? null
        : int.tryParse(digits, radix: hex ? 16 : 10);
    return (_codePoint(value), j);
  }
  final start = j;
  while (j < s.length && _isAlphanumeric(s.codeUnitAt(j))) {
    j++;
  }
  if (j == start) return null;
  final name = s.substring(start, j);
  if (j < s.length && s.codeUnitAt(j) == 0x3B) {
    final value = _namedEntities[name];
    return value == null ? null : (value, j + 1);
  }
  // Without `;` only the old, common ones are recognised, as browsers do.
  final value = _legacyEntities[name];
  return value == null ? null : (value, j);
}

String _codePoint(int? value) {
  if (value == null ||
      value == 0 ||
      value > 0x10FFFF ||
      (value >= 0xD800 && value <= 0xDFFF)) {
    return '\uFFFD';
  }
  return String.fromCharCode(value);
}

bool _isDigit(int c, {required bool hex}) =>
    (c >= 0x30 && c <= 0x39) ||
    (hex && ((c | 0x20) >= 0x61 && (c | 0x20) <= 0x66));

bool _isAlphanumeric(int c) => _isAsciiLetter(c) || (c >= 0x30 && c <= 0x39);

const _legacyEntities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'nbsp': '\u00A0',
};

const _namedEntities = {
  ..._legacyEntities,
  'apos': "'",
  'shy': '\u00AD',
  'zwnj': '\u200C',
  'zwj': '\u200D',
  'lrm': '\u200E',
  'rlm': '\u200F',
  'ensp': '\u2002',
  'emsp': '\u2003',
  'thinsp': '\u2009',
  'ndash': '\u2013',
  'mdash': '\u2014',
  'lsquo': '\u2018',
  'rsquo': '\u2019',
  'sbquo': '\u201A',
  'ldquo': '\u201C',
  'rdquo': '\u201D',
  'bdquo': '\u201E',
  'laquo': '\u00AB',
  'raquo': '\u00BB',
  'hellip': '\u2026',
  'middot': '\u00B7',
  'bull': '\u2022',
  'copy': '\u00A9',
  'reg': '\u00AE',
  'trade': '\u2122',
  'deg': '\u00B0',
  'plusmn': '\u00B1',
  'times': '\u00D7',
  'divide': '\u00F7',
  'frac12': '\u00BD',
  'frac14': '\u00BC',
  'frac34': '\u00BE',
  'sup1': '\u00B9',
  'sup2': '\u00B2',
  'sup3': '\u00B3',
  'micro': '\u00B5',
  'para': '\u00B6',
  'sect': '\u00A7',
  'cent': '\u00A2',
  'pound': '\u00A3',
  'euro': '\u20AC',
  'yen': '\u00A5',
  'iexcl': '\u00A1',
  'iquest': '\u00BF',
  'larr': '\u2190',
  'rarr': '\u2192',
  'uarr': '\u2191',
  'darr': '\u2193',
  'hearts': '\u2665',
};
