// ignore_for_file: implementation_imports

import 'package:comnto/src/strings/locales/bundled.dart';
import 'package:comnto_example/client_holder.dart';
import 'package:comnto_example/languages.dart';
import 'package:comnto_example/main.dart';
import 'package:comnto_example/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyBundle extends AssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      throw FlutterError('Missing asset: $key');

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      throw FlutterError('Missing asset: $key');
}

void main() {
  final emptyBundle = _EmptyBundle();

  testWidgets('defaults to English when nothing is saved', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await ExampleSettings.load(bundle: emptyBundle);
    expect(settings.language.code, 'en');
    expect(settings.language.locale, const Locale('en'));
  });

  testWidgets('migrates legacy arabic=true once and keeps later choices', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'arabic': true});
    final settings = await ExampleSettings.load(bundle: emptyBundle);
    expect(settings.language.code, 'ar');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('language'), 'ar');
    expect(prefs.containsKey('arabic'), isFalse);

    await settings.setLanguage('fr');
    final reloaded = await ExampleSettings.load(bundle: emptyBundle);
    expect(reloaded.language.code, 'fr');
  });

  testWidgets('migrates legacy arabic=false once to English', (tester) async {
    SharedPreferences.setMockInitialValues({'arabic': false});
    final settings = await ExampleSettings.load(bundle: emptyBundle);
    expect(settings.language.code, 'en');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('language'), 'en');
    expect(prefs.containsKey('arabic'), isFalse);
  });

  testWidgets('existing language key is not overwritten by stray arabic key', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'language': 'ja', 'arabic': true});
    final settings = await ExampleSettings.load(bundle: emptyBundle);
    expect(settings.language.code, 'ja');
  });

  testWidgets('unknown persisted language falls back to English', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'language': 'xx-unknown'});
    final settings = await ExampleSettings.load(bundle: emptyBundle);
    expect(settings.language.code, 'en');
  });

  test(
    'covers every bundled locale, sorted English, Arabic, then native name',
    () {
      expect(
        appLanguages.map((l) => l.code).toSet(),
        equals(bundledStrings.keys.toSet()),
      );
      expect(appLanguages, hasLength(bundledStrings.length));
      expect(appLanguages[0].code, 'en');
      expect(appLanguages[1].code, 'ar');

      final rest = appLanguages.sublist(2);
      final sortedRest = [...rest]
        ..sort(
          (a, b) =>
              a.nativeName.toLowerCase().compareTo(b.nativeName.toLowerCase()),
        );
      expect(
        rest.map((l) => l.code).toList(),
        equals(sortedRest.map((l) => l.code).toList()),
      );

      for (final language in appLanguages) {
        expect(language.nativeName, isNotEmpty);
        expect(language.nativeName, isNot(language.code));
      }
      expect(
        appLanguages.map((l) => l.shortCode).toSet(),
        hasLength(appLanguages.length),
      );
    },
  );

  test('parseLocaleCode preserves region and script subtags', () {
    expect(parseLocaleCode('en'), const Locale('en'));

    final zhTw = parseLocaleCode('zh-tw');
    expect(zhTw.languageCode, 'zh');
    expect(zhTw.countryCode, 'TW');
    expect(zhTw.toLanguageTag(), 'zh-TW');

    final zhHantHk = parseLocaleCode('zh_Hant_HK');
    expect(zhHantHk.languageCode, 'zh');
    expect(zhHantHk.scriptCode, 'Hant');
    expect(zhHantHk.countryCode, 'HK');
  });

  testWidgets('ExampleApp supports all bundled locales and directionality', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await ExampleSettings.load(bundle: emptyBundle);

    await tester.pumpWidget(
      ExampleApp(settings: settings, clients: ClientHolder(settings)),
    );

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.supportedLocales, supportedAppLocales);
    expect(app.locale, const Locale('en'));
    expect(
      Directionality.of(tester.element(find.byType(HomeScreen))),
      TextDirection.ltr,
    );

    for (final language in appLanguages) {
      await settings.setLanguage(language.code);
      await tester.pump();

      final updatedApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(updatedApp.locale, language.locale);

      final expectedDirection = const {'ar', 'fa', 'he'}.contains(language.code)
          ? TextDirection.rtl
          : TextDirection.ltr;
      expect(
        Directionality.of(tester.element(find.byType(HomeScreen))),
        expectedDirection,
        reason: 'directionality for ${language.code}',
      );
    }
  });
}
