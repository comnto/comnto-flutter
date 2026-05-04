import 'package:comnto/comnto.dart';
import 'package:comnto/src/theming/sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The test screen is 800 x 600; the body is taller, so it scrolls.
  final overscrolls = <OverscrollNotification>[];

  Future<void> open(WidgetTester tester) async {
    overscrolls.clear();
    final sheet = CommentsStyle.light().sheetStyle;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showComntoSheet<void>(
                context: context,
                style: sheet,
                builder: (_) => NotificationListener<OverscrollNotification>(
                  onNotification: (n) {
                    overscrolls.add(n);
                    return false;
                  },
                  child: ComntoSheet(
                    style: sheet,
                    title: 'Sheet',
                    closeLabel: 'Close',
                    body: Column(
                      children: [
                        for (var i = 0; i < 40; i++)
                          SizedBox(height: 50, child: Text('row $i')),
                      ],
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  double scrolled(WidgetTester tester) => tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .pixels;

  testWidgets('dragging the list down from its top closes the sheet', (
    tester,
  ) async {
    await open(tester);
    await tester.timedDrag(
      find.text('row 3'),
      const Offset(0, 400),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(overscrolls, isEmpty);
  });

  testWidgets('a fast short flick down from the top closes it too', (
    tester,
  ) async {
    await open(tester);
    await tester.fling(find.text('row 3'), const Offset(0, 80), 1500);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('a short slow pull springs back', (tester) async {
    await open(tester);
    final top = tester.getTopLeft(find.text('row 0')).dy;
    await tester.timedDrag(
      find.text('row 3'),
      const Offset(0, 60),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(tester.getTopLeft(find.text('row 0')).dy, top);
    expect(overscrolls, isEmpty);
  });

  testWidgets('a scrolled list scrolls back first, and stays open', (
    tester,
  ) async {
    await open(tester);
    await tester.timedDrag(
      find.text('row 5'),
      const Offset(0, -300),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(scrolled(tester), greaterThan(250));
    await tester.timedDrag(
      find.text('row 8'),
      const Offset(0, 200),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(scrolled(tester), greaterThan(50));
  });

  testWidgets('pulled down, an upward drag lifts the sheet before scrolling', (
    tester,
  ) async {
    await open(tester);
    final top = tester.getTopLeft(find.text('row 0')).dy;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('row 3')),
    );
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Past the touch slop, the sheet has moved with the finger.
    expect(tester.getTopLeft(find.text('row 0')).dy, greaterThan(top + 50));
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(scrolled(tester), greaterThan(50));
  });
}
