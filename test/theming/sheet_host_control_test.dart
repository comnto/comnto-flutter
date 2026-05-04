import 'package:comnto/comnto.dart';
import 'package:comnto/src/theming/sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The test screen is 800 x 600.
  Future<int Function()> open(
    WidgetTester tester,
    CommentsStyle style, {
    bool passThrough = false,
    bool list = false,
  }) async {
    var behindTaps = 0;
    final sheet = style.sheetStyle;
    // A fresh navigator each time, with no sheet left open.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => behindTaps++,
                  child: const Text('behind'),
                ),
                TextButton(
                  onPressed: () => showComntoSheet<void>(
                    context: context,
                    style: sheet,
                    passThrough: passThrough,
                    builder: (_) => list
                        ? ComntoListSheet(
                            style: sheet,
                            heightFactor: 0.85,
                            dialog: false,
                            hiddenTitle: 'List',
                            builder: (_, controller) => ListView(
                              controller: controller,
                              children: const [Text('row')],
                            ),
                          )
                        : ComntoSheet(
                            style: sheet,
                            title: 'Sheet',
                            closeLabel: 'Close',
                            body: const SizedBox(height: 40),
                          ),
                  ),
                  child: const Text('open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => behindTaps;
  }

  double sheetHeight(WidgetTester tester) =>
      tester.getSize(find.byType(BottomSheet)).height;

  testWidgets('by default a tap outside closes the sheet and stops there', (
    tester,
  ) async {
    final taps = await open(
      tester,
      const CommentsStyle.light(sheetPassThrough: true),
    );
    await tester.tap(find.text('behind'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps(), 0);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('a pass-through sheet lets the tap reach what is behind', (
    tester,
  ) async {
    final taps = await open(
      tester,
      const CommentsStyle.light(
        sheetPassThrough: true,
        sheetBarrierColor: Colors.transparent,
      ),
      passThrough: true,
    );
    await tester.tap(find.text('behind'));
    await tester.pumpAndSettle();
    expect(taps(), 1);
    expect(find.byType(BottomSheet), findsOneWidget);

    // Back still closes it.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('a sheet that allows it keeps its barrier unless the host asks', (
    tester,
  ) async {
    final taps = await open(
      tester,
      const CommentsStyle.light(),
      passThrough: true,
    );
    await tester.tap(find.text('behind'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps(), 0);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('only the sheets that allow it take the host colour', (
    tester,
  ) async {
    const style = CommentsStyle.light(sheetBarrierColor: Color(0x11223344));
    Color? barrier() => tester
        .widget<AnimatedModalBarrier>(find.byType(AnimatedModalBarrier).last)
        .color
        .value;
    await open(tester, style, passThrough: true);
    expect(barrier(), const Color(0x11223344));

    // The composer, menus and forms dim as usual.
    await open(tester, style);
    expect(barrier(), Colors.black54);
  });

  testWidgets('a transparent host barrier leaves other sheets dimmed and '
      'closing on a tap outside', (tester) async {
    final taps = await open(
      tester,
      const CommentsStyle.light(
        sheetBarrierColor: Colors.transparent,
        sheetPassThrough: true,
      ),
    );
    final barrier = tester.widget<AnimatedModalBarrier>(
      find.byType(AnimatedModalBarrier).last,
    );
    expect(barrier.color.value, Colors.black54);
    await tester.tap(find.text('behind'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps(), 0);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('a list sheet is 85% high, or fills the host cap', (
    tester,
  ) async {
    await open(tester, const CommentsStyle.light(), list: true);
    expect(sheetHeight(tester), closeTo(600 * 0.85, 0.5));

    await open(
      tester,
      CommentsStyle.light(sheetMaxHeight: (_) => 300),
      list: true,
    );
    expect(sheetHeight(tester), closeTo(300, 0.5));
  });

  testWidgets('a short sheet stays as tall as its content under the cap', (
    tester,
  ) async {
    await open(tester, const CommentsStyle.light());
    final natural = sheetHeight(tester);
    await open(
      tester,
      CommentsStyle.light(sheetMaxHeight: (_) => natural + 100),
    );
    expect(sheetHeight(tester), closeTo(natural, 0.5));
  });

  testWidgets('the cap counts above the keyboard', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 250 * 3);
    addTearDown(tester.view.resetViewInsets);
    await open(
      tester,
      CommentsStyle.light(sheetMaxHeight: (_) => 100),
      list: true,
    );
    expect(sheetHeight(tester), closeTo(350, 0.5));
  });

  testWidgets('a sheet on top of another keeps the default barrier', (
    tester,
  ) async {
    const host = Color(0x11223344);
    final sheet = const CommentsStyle.light(
      sheetBarrierColor: host,
      sheetPassThrough: true,
    ).sheetStyle;
    var behindTaps = 0;
    Widget sheetWith(String title, {Widget? body}) => ComntoSheet(
      style: sheet,
      title: title,
      closeLabel: 'Close',
      body: body ?? const SizedBox(height: 40),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => behindTaps++,
                  child: const Text('behind'),
                ),
                TextButton(
                  onPressed: () => showComntoSheet<void>(
                    context: context,
                    style: sheet,
                    passThrough: true,
                    builder: (_) => sheetWith(
                      'Lower',
                      body: Builder(
                        builder: (context) => TextButton(
                          onPressed: () => showComntoSheet<void>(
                            context: context,
                            style: sheet,
                            passThrough: true,
                            builder: (_) => sheetWith('Upper'),
                          ),
                          child: const Text('stack'),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('stack'));
    await tester.pumpAndSettle();

    final colors = tester
        .widgetList<AnimatedModalBarrier>(find.byType(AnimatedModalBarrier))
        .map((b) => b.color.value)
        .toList();
    // The lower sheet passes taps through and has no barrier; the upper one
    // dims as usual.
    expect(colors, [Colors.black54]);

    // No pass-through on top: the tap closes the upper sheet only.
    await tester.tap(find.text('behind'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(behindTaps, 0);
    expect(find.text('Upper'), findsNothing);
    expect(find.text('Lower'), findsOneWidget);
  });
}
