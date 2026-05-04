import 'package:comnto/src/strings/locales/bundled.dart';
import 'package:comnto/src/strings/plurals.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keys whose texts hold plural forms.
const _pluralKeys = {
  'replies.view',
  'replies.viewMore',
  'userProfile.commentsCount',
  'summary.commentsCount',
  'time.minutesAgo',
  'time.hoursAgo',
  'time.daysAgo',
  'time.weeksAgo',
  'time.monthsAgo',
  'time.yearsAgo',
};

Set<String> _placeholders(String text) => {
  for (final m in RegExp(r'\{(\w+)\}').allMatches(text)) m[1]!,
};

void main() {
  final english = bundledStrings['en']!;

  test('every locale has every English key, with the same placeholders', () {
    for (final MapEntry(key: locale, value: strings)
        in bundledStrings.entries) {
      expect(
        english.keys.where((k) => !strings.containsKey(k)),
        isEmpty,
        reason: '$locale lacks keys',
      );
      expect(
        strings.keys.where((k) => !english.containsKey(k)),
        isEmpty,
        reason: '$locale has keys English lacks',
      );
      for (final MapEntry(:key, :value) in english.entries) {
        expect(
          _placeholders(strings[key]!),
          _placeholders(value),
          reason: '$locale $key',
        );
      }
    }
  });

  test('plural texts have one form, or one per category of the language', () {
    for (final MapEntry(key: locale, value: strings)
        in bundledStrings.entries) {
      final categories = pluralCategories(locale.split('-').first).length;
      for (final MapEntry(:key, :value) in strings.entries) {
        final forms = value.split(pluralSeparator).length;
        if (_pluralKeys.contains(key)) {
          expect(
            forms == 1 || forms == categories,
            isTrue,
            reason: '$locale $key has $forms forms, the language $categories',
          );
        } else {
          expect(value, isNot(contains('|')), reason: '$locale $key');
        }
      }
    }
  });

  test('plural categories of whole numbers', () {
    String cats(String language, List<int> numbers) =>
        numbers.map((n) => pluralCategory(language, n)).join(' ');
    final numbers = [0, 1, 2, 3, 5, 11, 12, 21, 22, 25, 100, 102, 111, 112];
    expect(
      cats('ar', numbers),
      'zero one two few few many many many many many other other many many',
    );
    expect(
      cats('ru', numbers),
      'many one few few many many many one few many many few many many',
    );
    expect(cats('uk', numbers), cats('ru', numbers));
    expect(
      cats('pl', numbers),
      'many one few few many many many many few many many few many many',
    );
    expect(cats('he', [0, 1, 2, 3, 20]), 'other one two other other');
    for (final language in ['fr', 'pt', 'hi', 'fa']) {
      expect(cats(language, [0, 1, 2]), 'one one other', reason: language);
    }
    for (final language in ['en', 'de', 'es', 'it', 'nl', 'sv', 'tr']) {
      expect(cats(language, [0, 1, 2]), 'other one other', reason: language);
    }
    for (final language in ['ja', 'ko', 'zh', 'vi', 'id']) {
      expect(cats(language, [0, 1, 2]), 'other other other', reason: language);
    }
  });

  test('Arabic plurals: 0, 1, 2, 3, 11, 100', () {
    final ar = ComntoStrings.forLanguage('ar');
    expect([0, 1, 2, 3, 11, 100].map(ar.commentsCount), [
      '0 تعليق',
      '1 تعليق',
      '2 تعليقان',
      '3 تعليقات',
      '11 تعليقًا',
      '100 تعليق',
    ]);
    expect([1, 2, 3, 11, 100].map(ar.repliesView), [
      'عرض رد واحد',
      'عرض ردّين',
      'عرض 3 ردود',
      'عرض 11 ردًا',
      'عرض 100 رد',
    ]);
    expect([1, 2, 3, 11].map(ar.timeDays), [
      'منذ يوم',
      'منذ يومين',
      'منذ 3 أيام',
      'منذ 11 يومًا',
    ]);
  });

  test('the header count splits around its number', () {
    final en = ComntoStrings.forLanguage('en');
    expect(en.commentsCountAround(1), (before: '', after: ' comment'));
    expect(en.commentsCountAround(128), (before: '', after: ' comments'));
  });

  test('the locale is picked exactly, then by language, then English', () {
    String reply(Locale locale) => ComntoStrings.forLocale(locale).reply;
    expect(reply(const Locale('zh', 'TW')), '回覆');
    expect(
      reply(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')),
      '回覆',
    );
    expect(reply(const Locale('zh', 'HK')), '回覆');
    expect(reply(const Locale('zh', 'CN')), '回复');
    expect(reply(const Locale('zh')), '回复');
    expect(reply(const Locale('pt', 'BR')), 'Responder');
    expect(reply(const Locale('de', 'AT')), 'Antworten');
    expect(reply(const Locale('ar', 'EG')), 'رد');
    expect(reply(const Locale('ku')), 'Reply');
    expect(ComntoStrings.forLanguage('zh_TW').reply, '回覆');
    expect(ComntoStrings.forLanguage(null).reply, 'Reply');
  });

  test('plural forms in Russian, Polish, French and Hebrew', () {
    final ru = ComntoStrings.forLanguage('ru');
    expect([1, 2, 5, 11, 21, 22].map(ru.commentsCount), [
      '1 комментарий',
      '2 комментария',
      '5 комментариев',
      '11 комментариев',
      '21 комментарий',
      '22 комментария',
    ]);
    final pl = ComntoStrings.forLanguage('pl');
    expect([1, 2, 5, 12, 22].map(pl.timeMinutes), [
      '1 minutę temu',
      '2 minuty temu',
      '5 minut temu',
      '12 minut temu',
      '22 minuty temu',
    ]);
    final fr = ComntoStrings.forLanguage('fr');
    expect([0, 1, 2].map(fr.repliesView), [
      'Voir 0 réponse',
      'Voir 1 réponse',
      'Voir 2 réponses',
    ]);
    final he = ComntoStrings.forLanguage('he');
    expect([1, 2, 3].map(he.timeHours), [
      'לפני שעה',
      'לפני שעתיים',
      'לפני 3 שעות',
    ]);
    expect(ComntoStrings.forLanguage('ja').repliesView(1), '1 件の返信を表示');
  });
}
