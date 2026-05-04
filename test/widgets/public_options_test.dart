// Uses only the public library (besides the fake server), so a missing export
// fails here.
import 'package:comnto/comnto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30, 12);

  testWidgets('the composer can be pinned under the list', (tester) async {
    final server = FakeServer([
      FakeComment('a', 'Ana', '<p>Hello</p>', age: const Duration(hours: 1)),
    ], now: now);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComntoComments(
            client: server.client(),
            topic: 't',
            composerPosition: CommentsComposerPosition.bottom,
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final composer = find.byKey(const ValueKey('composer-collapsed'));
    expect(
      tester.getTopLeft(composer).dy,
      greaterThan(tester.getBottomLeft(find.text('Hello')).dy),
    );
  });

  testWidgets('a forced direction lays out every comment that way', (
    tester,
  ) async {
    final server = FakeServer([
      FakeComment('a', 'Ana', '<p>Hello</p>', age: const Duration(hours: 1)),
    ], now: now);
    Future<TextDirection?> bodyDirection(CommentTextDirection direction) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComntoComments(
              client: server.client(),
              topic: 't',
              direction: direction,
              now: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester
          .widget<RichText>(
            find.byWidgetPredicate(
              (w) => w is RichText && w.text.toPlainText().contains('Hello'),
            ),
          )
          .textDirection;
    }

    expect(await bodyDirection(CommentTextDirection.auto), TextDirection.ltr);
    expect(await bodyDirection(CommentTextDirection.rtl), TextDirection.rtl);
  });

  testWidgets('showFooter: false hides the footer only within the plan', (
    tester,
  ) async {
    Future<void> show({required bool plan, required bool footer}) async {
      final server = FakeServer(
        [FakeComment('a', 'Ana', '<p>Hi</p>', age: const Duration(hours: 1))],
        now: now,
        canHideBranding: plan,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComntoComments(
              key: UniqueKey(),
              client: server.client(),
              topic: 't',
              showFooter: footer,
              now: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final footer = find.text('Powered by Comnto');
    await show(plan: true, footer: false);
    expect(footer, findsNothing);
    await show(plan: false, footer: false);
    expect(footer, findsOneWidget);
    await show(plan: true, footer: true);
    expect(footer, findsOneWidget);
  });

  testWidgets('a host theme with a drag handle still gets one handle', (
    tester,
  ) async {
    final server = FakeServer([
      FakeComment('a', 'Ana', '<p>Hi</p>', age: const Duration(hours: 1)),
    ], now: now);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
        ),
        home: Scaffold(
          body: ComntoComments(
            client: server.client(),
            topic: 't',
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More options'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    // Only the package's own handle, not the theme's.
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,
      isFalse,
    );
  });
}
