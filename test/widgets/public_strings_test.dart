// Uses only the public library (besides the fake server), so a missing export
// fails here.
import 'package:comnto/comnto.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

/// English Material texts for any locale, so the app can run in one Flutter
/// has no translations for.
class _AnyMaterial extends LocalizationsDelegate<MaterialLocalizations> {
  const _AnyMaterial();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      DefaultMaterialLocalizations.load(locale);

  @override
  bool shouldReload(_AnyMaterial old) => false;
}

/// The same for Cupertino.
class _AnyCupertino extends LocalizationsDelegate<CupertinoLocalizations> {
  const _AnyCupertino();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      DefaultCupertinoLocalizations.load(locale);

  @override
  bool shouldReload(_AnyCupertino old) => false;
}

void main() {
  final now = DateTime.utc(2026, 11, 30, 12);

  Future<void> pump(
    WidgetTester tester,
    Locale locale,
    Map<String, Map<String, String>> strings,
  ) async {
    final server = FakeServer(const [], now: now);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: [locale],
        localizationsDelegates: const [_AnyMaterial(), _AnyCupertino()],
        home: Scaffold(
          body: ComntoComments(
            client: server.client(),
            topic: 't',
            strings: strings,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const overrides = {
    'en': {'noComments.title': 'Nothing here yet'},
    'fr': {'noComments.title': 'Rien pour l’instant'},
    'fi': {'noComments.title': 'Ei vielä kommentteja'},
  };

  testWidgets('a host text replaces the bundled one in its locale', (
    tester,
  ) async {
    await pump(tester, const Locale('en'), overrides);
    expect(find.text('Nothing here yet'), findsOneWidget);
    expect(find.text('Be the first to share your thoughts'), findsOneWidget);

    await pump(tester, const Locale('fr'), overrides);
    expect(find.text('Rien pour l’instant'), findsOneWidget);
    expect(find.text('Soyez le premier à partager vos idées'), findsOneWidget);

    await pump(tester, const Locale('de'), overrides);
    expect(find.text('Noch keine Kommentare'), findsOneWidget);
  });

  testWidgets('an added locale falls back to English key by key', (
    tester,
  ) async {
    await pump(tester, const Locale('fi'), overrides);
    expect(find.text('Ei vielä kommentteja'), findsOneWidget);
    expect(find.text('Be the first to share your thoughts'), findsOneWidget);
  });

  testWidgets('an unknown key fails an assertion', (tester) async {
    final errors = <Object>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) => errors.add(details.exception);
    try {
      await pump(tester, const Locale('en'), const {
        'en': {'noComments.heading': 'x'},
      });
    } finally {
      FlutterError.onError = previous;
    }
    // Later errors follow from the failed build; the first is the cause.
    expect(
      errors.first,
      isA<AssertionError>().having(
        (e) => '${e.message}',
        'message',
        contains('noComments.heading'),
      ),
    );
  });
}
