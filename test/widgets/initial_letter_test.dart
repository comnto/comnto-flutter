
import 'package:comnto/src/widgets/initial_letter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/golden_fonts.dart';

void main() {
  setUpAll(loadGoldenFonts);
  tearDown(debugClearInitialLetters);

  /// The ink's centre in a 64 box, relative to the box's centre.
  Future<Offset> inkOffset(WidgetTester tester, String letter) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.square(
              dimension: 64,
              child: Center(
                child: InitialLetter(
                  letter,
                  style: const TextStyle(
                    fontFamily: goldenFont,
                    fontSize: 35,
                    height: 1,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.widget<Opacity>(find.byType(Opacity)).opacity,
      0,
      reason: 'hidden until measured',
    );
    await tester.runAsync(debugInitialLettersMeasured);
    await tester.pump();
    expect(find.byType(Opacity), findsNothing);
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = (await tester.runAsync(boundary.toImage))!;
    final bytes = (await tester.runAsync(image.toByteData))!;
    var left = image.width, right = -1, top = image.height, bottom = -1;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        if (bytes.getUint8((y * image.width + x) * 4 + 3) == 0) continue;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        bottom = y;
      }
    }
    image.dispose();
    return Offset((left + right + 1) / 2 - 32, (top + bottom + 1) / 2 - 32);
  }

  for (final letter in ['ع', 'أ', 'ي', 'A', 'g', '9', '李']) {
    testWidgets('$letter is centred by its ink', (tester) async {
      final off = await inkOffset(tester, letter);
      expect(off.dx.abs(), lessThanOrEqualTo(1), reason: 'x $off');
      expect(off.dy.abs(), lessThanOrEqualTo(1), reason: 'y $off');
    });
  }

  testWidgets('a measured letter shows at once the next time', (tester) async {
    await inkOffset(tester, 'ع');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.rtl,
        child: InitialLetter(
          'ع',
          style: TextStyle(fontFamily: goldenFont, fontSize: 20, height: 1),
        ),
      ),
    );
    expect(find.byType(Opacity), findsNothing);
    expect(find.byType(Transform), findsOneWidget);
  });
}
