// Bundled locales are not exported from the package's public library.
// ignore_for_file: implementation_imports

import 'package:comnto/src/strings/locales/bundled.dart';
import 'package:flutter/widgets.dart';

const defaultLanguageCode = 'en';

const _nativeNames = <String, String>{
  'ar': 'العربية',
  'de': 'Deutsch',
  'en': 'English',
  'es': 'Español',
  'fa': 'فارسی',
  'fr': 'Français',
  'he': 'עברית',
  'hi': 'हिन्दी',
  'id': 'Bahasa Indonesia',
  'it': 'Italiano',
  'ja': '日本語',
  'ko': '한국어',
  'nl': 'Nederlands',
  'pl': 'Polski',
  'pt': 'Português',
  'ru': 'Русский',
  'sv': 'Svenska',
  'tr': 'Türkçe',
  'uk': 'Українська',
  'vi': 'Tiếng Việt',
  'zh': '简体中文',
  'zh-tw': '繁體中文',
};

/// One of the languages shipped by the `comnto` package.
class AppLanguage {
  const AppLanguage({
    required this.code,
    required this.locale,
    required this.nativeName,
    required this.shortCode,
  });

  final String code;
  final Locale locale;
  final String nativeName;
  final String shortCode;
}

/// Parses a BCP-47 locale tag such as `en`, `zh-tw`, or `zh-Hant-HK`.
Locale parseLocaleCode(String code) {
  final parts = code.trim().split(RegExp('[-_]'));
  final languageCode = parts.first.toLowerCase();
  String? scriptCode;
  String? countryCode;
  for (final part in parts.skip(1)) {
    if (part.length == 4) {
      scriptCode ??=
          '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}';
    } else if (part.length == 2 || part.length == 3) {
      countryCode ??= part.toUpperCase();
    }
  }
  return Locale.fromSubtags(
    languageCode: languageCode,
    scriptCode: scriptCode,
    countryCode: countryCode,
  );
}

int _compareLanguages(AppLanguage a, AppLanguage b) {
  const priority = {'en': 0, 'ar': 1};
  final rankA = priority[a.code];
  final rankB = priority[b.code];
  if (rankA != null && rankB != null) return rankA.compareTo(rankB);
  if (rankA != null) return -1;
  if (rankB != null) return 1;
  return a.nativeName.toLowerCase().compareTo(b.nativeName.toLowerCase());
}

/// Every bundled locale, ordered with English and Arabic first, then
/// alphabetically by native name.
final List<AppLanguage> appLanguages = List.unmodifiable(
  <AppLanguage>[
    for (final code in bundledStrings.keys)
      AppLanguage(
        code: code,
        locale: parseLocaleCode(code),
        nativeName: _nativeNames[code] ?? code,
        shortCode: code.toUpperCase(),
      ),
  ]..sort(_compareLanguages),
);

/// Every bundled locale as a [Locale], suitable for `MaterialApp.supportedLocales`.
final List<Locale> supportedAppLocales = List.unmodifiable([
  for (final language in appLanguages) language.locale,
]);

final Map<String, AppLanguage> _languagesByCode = {
  for (final language in appLanguages) language.code: language,
};

/// Returns the matching [AppLanguage] for [code], or English when unknown.
AppLanguage languageForCode(String? code) {
  final normalized = code?.trim().replaceAll('_', '-').toLowerCase();
  return _languagesByCode[normalized] ?? _languagesByCode[defaultLanguageCode]!;
}
