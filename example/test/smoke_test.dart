import 'package:comnto_example/client_holder.dart';
import 'package:comnto_example/main.dart';
import 'package:comnto_example/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ExampleSettings settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'site_key': 'example-site',
      'topic': 'example-topic',
    });
    settings = await ExampleSettings.load();
  });

  Future<void> open(
    WidgetTester tester,
    String title, {
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      ExampleApp(settings: settings, clients: ClientHolder(settings)),
    );
    await tester.tap(find.text(title));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // A spinner keeps animating while a request is pending.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('settings screen opens and saves', (tester) async {
    // Tall enough for the form and its Save button.
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester, 'Settings');
    await tester.enterText(find.byType(TextFormField).first, 'other-site');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Topic URL (optional)'),
      'https://example.com/page',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(settings.siteKey, 'other-site');
    // Saved without the SSO token changing.
    expect(settings.topicUrl, 'https://example.com/page');
  });

  testWidgets('composer screen opens and loads a sample', (tester) async {
    await open(tester, 'Composer');
    await tester.tap(find.byTooltip('Load a sample'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1. Pure Arabic'));
    await tester.pumpAndSettle();
    expect(find.textContaining('<p>مرحبا بكم'), findsOneWidget);
  });

  testWidgets('comments screen opens', (tester) async {
    await open(tester, 'Comments', settle: false);
    expect(find.byTooltip('Reload'), findsOneWidget);
  });

  testWidgets('account screen opens', (tester) async {
    await open(tester, 'Account', settle: false);
    // Lets the settings request fail (tests answer every request with 400).
    await tester.runAsync(() => Future<void>.delayed(Durations.long2));
    await tester.pump();
    expect(find.text('Not signed in.'), findsOneWidget);
  });
}
