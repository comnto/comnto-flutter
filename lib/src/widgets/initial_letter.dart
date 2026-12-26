import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// One letter centred in its box by its ink, not by the font's line box.
///
/// `Center(child: Text(...))` centres the line box (the font's ascent and
/// descent), so the letter itself sits off centre by an amount that differs
/// per letter and per font: a Latin capital rides high, an Arabic ع or ي low.
/// Flutter exposes no ink bounds, so the letter is drawn once off screen and
/// its pixels measured; the shift, as a fraction of the font size, is kept
/// per letter and font for the rest of the run. The letter stays hidden until
/// then (about a frame), so it never jumps.
class InitialLetter extends StatefulWidget {
  /// [letter] in [style], over the ambient text style.
  const InitialLetter(this.letter, {super.key, required this.style});

  /// One user-perceived character.
  final String letter;

  /// Merged over the ambient text style, as a [Text]'s is.
  final TextStyle style;

  @override
  State<InitialLetter> createState() => _InitialLetterState();
}

class _InitialLetterState extends State<InitialLetter> {
  Offset? _shift;
  String? _key;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(InitialLetter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.letter != widget.letter || oldWidget.style != widget.style) {
      _resolve();
    }
  }

  void _resolve() {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final direction = Directionality.of(context);
    final key = _cacheKey(widget.letter, style);
    if (key == _key) return;
    _key = key;
    _shift = _shifts[key];
    if (_shift != null) return;
    final pending = _pending[key] ??= _track(
      key,
      widget.letter,
      style,
      direction,
    );
    unawaited(
      pending.then((s) {
        if (mounted && _key == key) setState(() => _shift = s);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(
      widget.letter,
      maxLines: 1,
      softWrap: false,
      textScaler: TextScaler.noScaling,
      textAlign: TextAlign.center,
      style: widget.style,
    );
    final shift = _shift;
    if (shift == null) return Opacity(opacity: 0, child: text);
    final size =
        DefaultTextStyle.of(context).style.merge(widget.style).fontSize ?? 14;
    return Transform.translate(offset: shift * size, child: text);
  }
}

final _shifts = <String, Offset>{};

Future<Offset> _track(
  String key,
  String letter,
  TextStyle style,
  TextDirection direction,
) async {
  final shift = await _measure(letter, style, direction);
  _shifts[key] = shift;
  unawaited(_pending.remove(key));
  return shift;
}

final _pending = <String, Future<Offset>>{};

String _cacheKey(String letter, TextStyle s) => [
  letter,
  s.fontFamily,
  s.fontFamilyFallback?.join(','),
  s.fontWeight,
  s.fontStyle,
  s.height,
  s.locale,
].join('|');

/// Completes when every letter being measured is done; for tests, which must
/// let real time pass (`tester.runAsync`) for the off-screen drawing.
@visibleForTesting
Future<void> debugInitialLettersMeasured() => Future.wait(_pending.values);

/// Forgets every measured letter.
@visibleForTesting
void debugClearInitialLetters() => _shifts.clear();

/// How far to move [letter] so its ink centre meets its box's centre, as a
/// fraction of the font size. Zero when it cannot be measured.
Future<Offset> _measure(
  String letter,
  TextStyle style,
  TextDirection direction,
) async {
  // Measured once at this size; the shift scales with the font size.
  const size = 100.0;
  // Room for ink that spills past the line box (tails, marks).
  const pad = 50.0;
  final painter = TextPainter(
    text: TextSpan(
      text: letter,
      style: style.copyWith(fontSize: size, color: const Color(0xFFFFFFFF)),
    ),
    textDirection: direction,
    textScaler: TextScaler.noScaling,
    maxLines: 1,
  )..layout();
  ui.Image? image;
  try {
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), const Offset(pad, pad));
    final picture = recorder.endRecording();
    final w = (painter.width + 2 * pad).ceil();
    final h = (painter.height + 2 * pad).ceil();
    image = await picture.toImage(w, h);
    picture.dispose();
    final bytes = await image.toByteData();
    if (bytes == null) return Offset.zero;
    var left = w, right = -1, top = h, bottom = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (bytes.getUint8((y * w + x) * 4 + 3) == 0) continue;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        bottom = y;
      }
    }
    if (right < 0) return Offset.zero;
    final inkX = (left + right + 1) / 2 - pad;
    final inkY = (top + bottom + 1) / 2 - pad;
    return Offset(
      (painter.width / 2 - inkX) / size,
      (painter.height / 2 - inkY) / size,
    );
  } on Object catch (e) {
    if (kDebugMode) debugPrint('comnto: measuring "$letter" failed: $e');
    return Offset.zero;
  } finally {
    image?.dispose();
    painter.dispose();
  }
}
