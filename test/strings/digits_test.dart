import 'package:comnto/src/strings/strings.dart';
import 'package:comnto/src/widgets/format.dart';
import 'package:flutter_test/flutter_test.dart';

/// Arabic-Indic and Extended Arabic-Indic digits.
final _easternDigits = RegExp('[٠-٩۰-۹]');

void main() {
  final ar = ComntoStrings.forLanguage('ar');
  final now = DateTime.utc(2026, 11, 4, 12);

  test('Arabic relative times use Western digits', () {
    expect(
      relativeTime(now.subtract(const Duration(days: 3)), now, ar),
      'منذ 3 أيام',
    );
    for (final elapsed in [
      const Duration(minutes: 5),
      const Duration(minutes: 45),
      const Duration(hours: 11),
      const Duration(days: 5),
      const Duration(days: 25),
      const Duration(days: 200),
      const Duration(days: 4000),
    ]) {
      final text = relativeTime(now.subtract(elapsed), now, ar);
      expect(text, isNot(contains(_easternDigits)), reason: text);
      expect(text, contains(RegExp('[0-9]')), reason: text);
    }
  });

  test('Arabic counts and the character counter use Western digits', () {
    for (final n in [3, 11, 99, 100, 128, 1000]) {
      for (final text in [
        ar.commentsCount(n),
        ar.repliesView(n),
        ar.repliesMore(n),
        ar.composerCounter(n, 1000),
        ar.composerCounterLabel(n, 1000),
        compactCount(n * 1000),
      ]) {
        expect(text, isNot(contains(_easternDigits)), reason: text);
      }
    }
    expect(ar.composerCounter(128, 1000), '128/1000');
  });
}
