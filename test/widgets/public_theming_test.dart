// Uses only the public library (besides the fake server), so a missing export
// fails here.
import 'package:comnto/comnto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

void main() {
  final now = DateTime.utc(2026, 11, 29, 12);
  const lightSurface = Color(0xFFFFFBEB);
  const darkSurface = Color(0xFF0B1020);

  Future<void> pump(WidgetTester tester, ThemeMode mode) async {
    final server = FakeServer(const [], now: now);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        darkTheme: ThemeData(brightness: Brightness.dark),
        themeMode: mode,
        home: Scaffold(
          body: ComntoComments(
            client: server.client(),
            topic: 't',
            style: const CommentsStyle.light(
              surface: lightSurface,
              icons: CommentsIcons(more: CommentsIcon.data(Icons.more_vert)),
            ),
            darkStyle: const CommentsStyle.dark(surface: darkSurface),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder surface(Color color) => find.byWidgetPredicate(
    (w) => w is Material && w.color == color,
    description: 'Material in $color',
  );

  testWidgets('the comments pick the style for the host brightness', (
    tester,
  ) async {
    await pump(tester, ThemeMode.light);
    expect(surface(lightSurface), findsOneWidget);
    expect(surface(darkSurface), findsNothing);

    await pump(tester, ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(surface(darkSurface), findsOneWidget);
    expect(surface(lightSurface), findsNothing);
  });
  testWidgets('the host sets the padding around the list, in light and dark', (
    tester,
  ) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final server = FakeServer(const [], now: now);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.light),
          darkTheme: ThemeData(brightness: Brightness.dark),
          themeMode: mode,
          home: Scaffold(
            body: ComntoComments(
              client: server.client(),
              topic: 't',
              style: const CommentsStyle.light(
                sidePadding: 4,
                topPadding: 0,
                bottomPadding: 24,
              ),
              darkStyle: const CommentsStyle.dark(
                sidePadding: 4,
                topPadding: 0,
                bottomPadding: 24,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is SliverPadding &&
              w.padding == const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 24),
        ),
        findsOneWidget,
      );
    }
  });
  testWidgets('each text role takes the host\'s style, in light and dark', (
    tester,
  ) async {
    const roles = (
      name: TextStyle(fontWeight: FontWeight.w500),
      count: TextStyle(fontSize: 12),
      sort: TextStyle(fontWeight: FontWeight.w700),
      placeholder: TextStyle(fontStyle: FontStyle.italic),
    );
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      final server = FakeServer([
        FakeComment('a', 'Sam', '<p>Hi</p>', age: const Duration(hours: 1)),
      ], now: now);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.light),
          darkTheme: ThemeData(brightness: Brightness.dark),
          themeMode: mode,
          home: Scaffold(
            body: ComntoComments(
              client: server.client(),
              topic: 't',
              now: () => now,
              style: CommentsStyle.light(
                nameTextStyle: roles.name,
                countTextStyle: roles.count,
                sortTextStyle: roles.sort,
                placeholderTextStyle: roles.placeholder,
              ),
              darkStyle: CommentsStyle.dark(
                nameTextStyle: roles.name,
                countTextStyle: roles.count,
                sortTextStyle: roles.sort,
                placeholderTextStyle: roles.placeholder,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Text text(String data) => tester.widget<Text>(find.text(data));
      expect(text('Sam').style?.fontWeight, FontWeight.w500);
      expect(text('Popular').style?.fontWeight, FontWeight.w700);
      expect(text('Write something …').style?.fontStyle, FontStyle.italic);
      final count = tester.widget<Text>(
        find.byWidgetPredicate(
          (w) =>
              w is Text && (w.textSpan?.toPlainText() ?? '') == 'Comments (1)',
        ),
      );
      expect(count.style?.fontSize, 12);
    }
  });
}
