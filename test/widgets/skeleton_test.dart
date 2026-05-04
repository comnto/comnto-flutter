import 'package:comnto/src/widgets/skeleton.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, {required bool reduceMotion}) =>
      tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: const SkeletonPulse(child: SizedBox(width: 10, height: 10)),
        ),
      );

  double opacity(WidgetTester tester) =>
      tester.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value;

  testWidgets('the placeholder pulses', (tester) async {
    await show(tester, reduceMotion: false);
    expect(opacity(tester), 1);
    await tester.pump(const Duration(milliseconds: 900));
    expect(opacity(tester), lessThan(0.5));
    await tester.pump(const Duration(milliseconds: 900));
    expect(opacity(tester), 1);
  });

  testWidgets('still when the platform asks for no animations', (tester) async {
    await show(tester, reduceMotion: true);
    await tester.pump(const Duration(milliseconds: 450));
    expect(opacity(tester), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
