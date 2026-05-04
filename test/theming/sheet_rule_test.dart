import 'package:comnto/src/theming/sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the web: sheets when narrow or on touch, else dropdowns', () {
    expect(webMenusOpenAsSheets(width: 1280, touch: false), isFalse);
    expect(webMenusOpenAsSheets(width: 600, touch: false), isFalse);
    expect(webMenusOpenAsSheets(width: 599, touch: false), isTrue);
    expect(webMenusOpenAsSheets(width: 1280, touch: true), isTrue);
    expect(webMenusOpenAsSheets(width: 390, touch: true), isTrue);
  });
}
