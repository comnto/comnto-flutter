// Text direction and Unicode isolates for comment text; internal.
//
// Flutter lays text out with ICU's bidi algorithm on every platform
// (SkParagraph, CanvasKit and skwasm on the web), which honours the Unicode
// isolates FSI/LRI/PDI. Isolating a span makes the surrounding paragraph see
// it as one neutral unit, so its edge punctuation cannot drift to the far
// side of the line (`@John` shown as `John@`, `C++` as `++C`).
// ignore_for_file: public_member_api_docs

import 'dart:ui' show TextDirection;

const lri = '\u2066';
const fsi = '\u2068';
const pdi = '\u2069';

final _letter = RegExp(r'\p{L}', unicode: true);

/// The bidi class of a code point, reduced to what the renderer needs:
/// strong left-to-right, strong right-to-left, or neither (null).
TextDirection? strongDirectionOf(int cp) {
  if (cp < 0x80) {
    final lower = cp | 0x20;
    return lower >= 0x61 && lower <= 0x7A ? TextDirection.ltr : null;
  }
  if (cp == 0x200E) return TextDirection.ltr; // LRM
  if (cp == 0x200F || cp == 0x061C) return TextDirection.rtl; // RLM, ALM
  if (!_letter.hasMatch(String.fromCharCode(cp))) return null;
  return _isRtlScript(cp) ? TextDirection.rtl : TextDirection.ltr;
}

bool _isRtlScript(int cp) =>
    (cp >= 0x0590 && cp <= 0x08FF) || // Hebrew … Arabic Extended-A
    (cp >= 0xFB1D && cp <= 0xFDFF) || // Hebrew and Arabic presentation A
    (cp >= 0xFE70 && cp <= 0xFEFE) || // Arabic presentation B
    (cp >= 0x10800 && cp <= 0x10FFF) ||
    (cp >= 0x1E800 && cp <= 0x1EFFF);

/// The direction of the first strong character, or null if there is none.
TextDirection? firstStrongDirection(String text) {
  for (final cp in text.runes) {
    final d = strongDirectionOf(cp);
    if (d != null) return d;
  }
  return null;
}

/// Inserts isolates into a paragraph made of `pieces` (styled text, in order).
///
/// Pieces with the same non-null `atoms` key are one unit (a link, a
/// mention, inline code, a hidden spoiler) and are wrapped in FSI…PDI, so
/// each takes the direction of its own first strong character. In a
/// right-to-left paragraph, left-to-right runs are also wrapped in LRI…PDI;
/// a run spans from its first to its last strong LTR unit (with the digits
/// that follow, as `Windows 11`), plus symbols attached to it with no space
/// (`C++`, `#tag`, `(note)`), but not sentence punctuation, which belongs
/// to the RTL sentence. Isolates never cross a line break.
///
/// Returns the new text of every piece; isolates are invisible.
List<String> isolatePieces(
  List<String> pieces,
  List<Object?> atoms,
  TextDirection direction,
) {
  final text = pieces.join();
  if (text.isEmpty) return pieces;
  final pieceAt = List<int>.filled(text.length, 0);
  final atomAt = List<Object?>.filled(text.length, null);
  var offset = 0;
  for (var i = 0; i < pieces.length; i++) {
    for (var k = 0; k < pieces[i].length; k++) {
      pieceAt[offset + k] = i;
      atomAt[offset + k] = atoms[i];
    }
    offset += pieces[i].length;
  }

  final units = <_Unit>[];
  var p = 0;
  while (p < text.length) {
    final atom = atomAt[p];
    var end = p + 1;
    if (atom != null) {
      while (end < text.length && atomAt[end] == atom) {
        end++;
      }
      units.add(
        _Unit(p, end, firstStrongDirection(text.substring(p, end)), atom: true),
      );
    } else {
      final cp = text.codeUnitAt(p);
      if (cp >= 0xD800 && cp <= 0xDBFF && end < text.length) end++;
      units.add(_Unit(p, end, strongDirectionOf(_codePoint(text, p, end))));
    }
    p = end;
  }

  // Opening marks before position p, outermost first; closing marks after
  // position p, innermost first.
  final opens = <int, List<String>>{};
  final closes = <int, List<String>>{};
  void wrap(int start, int end, String open, {required bool outer}) {
    final o = opens.putIfAbsent(start, () => []);
    final c = closes.putIfAbsent(end, () => []);
    if (outer) {
      o.insert(0, open);
      c.add(pdi);
    } else {
      o.add(open);
      c.insert(0, pdi);
    }
  }

  for (final unit in units) {
    if (unit.atom) wrap(unit.start, unit.end, fsi, outer: false);
  }
  if (direction == TextDirection.rtl) {
    for (final (from, to) in _ltrRuns(units, text)) {
      wrap(units[from].start, units[to].end, lri, outer: true);
    }
  }
  if (opens.isEmpty) return pieces;

  final out = List.generate(pieces.length, (_) => StringBuffer());
  for (var q = 0; q <= text.length; q++) {
    final close = closes[q];
    if (close != null) out[pieceAt[q == 0 ? 0 : q - 1]].writeAll(close);
    if (q == text.length) break;
    final open = opens[q];
    if (open != null) out[pieceAt[q]].writeAll(open);
    out[pieceAt[q]].writeCharCode(text.codeUnitAt(q));
  }
  return [for (final b in out) b.toString()];
}

final class _Unit {
  _Unit(this.start, this.end, this.strong, {this.atom = false});

  final int start;
  final int end;
  final TextDirection? strong;
  final bool atom;
}

/// The code point at UTF-16 offsets [start, end) (one or two code units).
int _codePoint(String s, int start, int end) => end - start == 2
    ? 0x10000 +
          ((s.codeUnitAt(start) - 0xD800) << 10) +
          (s.codeUnitAt(start + 1) - 0xDC00)
    : s.codeUnitAt(start);

const _sentencePunctuation = {
  0x2E, 0x2C, 0x3A, 0x3B, 0x21, 0x3F, 0x2026, // . , : ; ! ? …
  0x060C, 0x061B, 0x061F, 0x06D4, // ، ؛ ؟ ۔
};

bool _isSpaceOrBreak(int c) =>
    c == 0x20 ||
    c == 0x09 ||
    c == 0x0A ||
    c == 0xA0 ||
    c == 0x2028 ||
    c == 0x2029 ||
    (c >= 0x2000 && c <= 0x200A);

bool _isDigit(int c) =>
    (c >= 0x30 && c <= 0x39) || (c >= 0x06F0 && c <= 0x06F9);

/// LTR runs as inclusive unit ranges.
Iterable<(int, int)> _ltrRuns(List<_Unit> units, String text) sync* {
  int cp(_Unit u) => _codePoint(text, u.start, u.end);
  bool isBreak(_Unit u) => !u.atom && cp(u) == 0x0A;
  bool attachable(_Unit u) {
    if (u.atom || u.strong != null) return false;
    final c = cp(u);
    return !_isSpaceOrBreak(c) && !_sentencePunctuation.contains(c);
  }

  var i = 0;
  while (i < units.length) {
    if (units[i].strong != TextDirection.ltr) {
      i++;
      continue;
    }
    final start = i;
    var end = i;
    var j = i + 1;
    while (j < units.length &&
        units[j].strong != TextDirection.rtl &&
        !isBreak(units[j])) {
      final u = units[j];
      if (u.strong == TextDirection.ltr || (!u.atom && _isDigit(cp(u)))) {
        end = j;
      }
      j++;
    }
    var back = start;
    while (back > 0 && attachable(units[back - 1])) {
      back--;
    }
    var forward = end;
    while (forward + 1 < units.length && attachable(units[forward + 1])) {
      forward++;
    }
    final range = [(back, forward), (start, forward), (back, end)].firstWhere(
      (r) =>
          _bracketsBalanced(text.substring(units[r.$1].start, units[r.$2].end)),
      orElse: () => (start, end),
    );
    yield range;
    i = j;
  }
}

const _brackets = {0x29: 0x28, 0x5D: 0x5B, 0x7D: 0x7B};

bool _bracketsBalanced(String s) {
  final stack = <int>[];
  for (final c in s.codeUnits) {
    if (c == 0x28 || c == 0x5B || c == 0x7B) {
      stack.add(c);
    } else {
      final open = _brackets[c];
      if (open != null && (stack.isEmpty || stack.removeLast() != open)) {
        return false;
      }
    }
  }
  return stack.isEmpty;
}
