// Plural forms of whole numbers, after CLDR; internal.
// ignore_for_file: public_member_api_docs

/// A plural string holds its forms in one text, split by `" | "`, in the
/// order of [pluralCategories] for its language. One form serves every
/// number.
const pluralSeparator = ' | ';

/// The categories whole numbers fall in for [language], in the order its
/// plural strings list their forms. Languages not listed here use English's.
///
/// Spanish, French, Italian and Portuguese also have CLDR's `many` for exact
/// millions; it is folded into `other`.
List<String> pluralCategories(String language) => switch (language) {
  'ar' => const ['zero', 'one', 'two', 'few', 'many', 'other'],
  'he' => const ['one', 'two', 'other'],
  'ru' || 'uk' || 'pl' => const ['one', 'few', 'many'],
  'ja' || 'ko' || 'zh' || 'vi' || 'id' => const ['other'],
  _ => const ['one', 'other'],
};

/// The category of [n] (zero or more) in [language].
String pluralCategory(String language, int n) {
  final n10 = n % 10;
  final n100 = n % 100;
  switch (language) {
    case 'ar':
      if (n == 0) return 'zero';
      if (n == 1) return 'one';
      if (n == 2) return 'two';
      if (n100 >= 3 && n100 <= 10) return 'few';
      if (n100 >= 11 && n100 <= 99) return 'many';
      return 'other';
    case 'he':
      if (n == 1) return 'one';
      if (n == 2) return 'two';
      return 'other';
    case 'ru' || 'uk':
      if (n10 == 1 && n100 != 11) return 'one';
      if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return 'few';
      return 'many';
    case 'pl':
      if (n == 1) return 'one';
      if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return 'few';
      return 'many';
    case 'ja' || 'ko' || 'zh' || 'vi' || 'id':
      return 'other';
    // 0 and 1 are singular.
    case 'fr' || 'pt' || 'hi' || 'fa':
      return n <= 1 ? 'one' : 'other';
    default:
      return n == 1 ? 'one' : 'other';
  }
}

/// The form of [text] for [n] in [language]. A text with a different number
/// of forms than the language has gives its last form, `other` by
/// convention.
String pluralForm(String text, String language, int n) {
  final forms = text.split(pluralSeparator);
  if (forms.length == 1) return text;
  final categories = pluralCategories(language);
  if (forms.length != categories.length) return forms.last;
  return forms[categories.indexOf(pluralCategory(language, n))];
}
