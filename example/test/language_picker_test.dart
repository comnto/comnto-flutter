import 'package:comnto_example/client_holder.dart';
import 'package:comnto_example/composer_screen.dart';
import 'package:comnto_example/languages.dart';
import 'package:comnto_example/settings.dart';
import 'package:comnto_example/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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

  Future<ExampleSettings> loadSettings() async {
    SharedPreferences.setMockInitialValues({
      'site_key': 'example-site',
      'topic': 'example-topic',
    });
    return ExampleSettings.load(bundle: emptyBundle);
  }

  Widget appFor(ExampleSettings settings, Widget home) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        locale: settings.language.locale,
        supportedLocales: supportedAppLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home,
      ),
    );
  }

  testWidgets(
    'sheet mode: top bar and settings row open bottom sheet and apply immediately',
    (tester) async {
      final settings = await loadSettings();
      final clients = ClientHolder(settings);
      addTearDown(clients.dispose);

      await tester.pumpWidget(
        appFor(
          settings,
          ComposerScreen(settings: settings, client: clients.client!),
        ),
      );
      await tester.pump();

      expect(find.text('EN'), findsOneWidget);
      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(MenuAnchor), findsNothing);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'English'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );

      final sheetList = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Français'),
        150,
        scrollable: sheetList,
      );
      await tester.tap(find.text('Français'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(settings.language.code, 'fr');
      expect(find.text('FR'), findsOneWidget);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).locale,
        const Locale('fr'),
      );

      await tester.pumpWidget(
        appFor(settings, SettingsScreen(settings: settings, clients: clients)),
      );
      await tester.pumpAndSettle();

      final languageRow = find.widgetWithText(ListTile, 'Language');
      await tester.scrollUntilVisible(
        languageRow,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.descendant(of: languageRow, matching: find.text('Français')),
        findsOneWidget,
      );

      await tester.tap(languageRow);
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Français'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );

      final settingsSheetList = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('繁體中文'),
        200,
        scrollable: settingsSheetList,
      );
      await tester.tap(find.text('繁體中文'));
      await tester.pumpAndSettle();

      expect(settings.language.code, 'zh-tw');
      expect(
        find.descendant(of: languageRow, matching: find.text('繁體中文')),
        findsOneWidget,
      );
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).locale,
        const Locale.fromSubtags(languageCode: 'zh', countryCode: 'TW'),
      );
    },
  );

  testWidgets(
    'dropdown mode: top bar and settings row open MenuAnchor and apply immediately',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final settings = await loadSettings();
      final clients = ClientHolder(settings);
      addTearDown(clients.dispose);

      await tester.pumpWidget(
        appFor(
          settings,
          ComposerScreen(settings: settings, client: clients.client!),
        ),
      );
      await tester.pump();

      expect(find.byType(MenuAnchor), findsOneWidget);
      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('العربية'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(MenuItemButton, 'English'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('العربية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();

      expect(settings.language.code, 'ar');
      expect(find.text('AR'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byType(ComposerScreen))),
        TextDirection.rtl,
      );

      await tester.pumpWidget(
        appFor(settings, SettingsScreen(settings: settings, clients: clients)),
      );
      await tester.pumpAndSettle();

      final languageRow = find.widgetWithText(ListTile, 'Language');
      await tester.scrollUntilVisible(
        languageRow,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(languageRow);
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.widgetWithText(MenuItemButton, 'English'), findsOneWidget);
      await tester.tap(find.widgetWithText(MenuItemButton, 'English'));
      await tester.pumpAndSettle();

      expect(settings.language.code, 'en');
      expect(
        Directionality.of(tester.element(find.byType(SettingsScreen))),
        TextDirection.ltr,
      );
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );
}
