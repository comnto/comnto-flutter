import 'package:comnto/src/theming/sheet.dart';
import 'package:comnto/src/theming/tokens.dart';
import 'package:comnto/src/widgets/comments_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('colours', () {
    test('link follows the host primary unless given', () {
      final host = ThemeData(colorSchemeSeed: Colors.teal);
      expect(CommentsStyle.resolve(null, host).link, host.colorScheme.primary);
      const given = CommentsStyle.light(link: Color(0xFF123456));
      expect(CommentsStyle.resolve(given, host).link, const Color(0xFF123456));
    });

    test('a light and a dark style are picked by the host brightness', () {
      final light = ThemeData(brightness: Brightness.light);
      final dark = ThemeData(brightness: Brightness.dark);
      const day = CommentsStyle.light(primary: Color(0xFF111111));
      const night = CommentsStyle.dark(primary: Color(0xFF222222));
      Color primary(ThemeData t, CommentsStyle? s, CommentsStyle? d) =>
          CommentsStyle.resolve(s, t, darkStyle: d).primary;

      expect(primary(light, day, night), const Color(0xFF111111));
      expect(primary(dark, day, night), const Color(0xFF222222));
      // As MaterialApp's theme and darkTheme: only one given serves both.
      expect(primary(dark, day, null), const Color(0xFF111111));
      expect(primary(light, null, night), const Color(0xFF374151));
      expect(primary(dark, null, null), const Color(0xFF4B5563));
    });

    test('primary is the web widget grey, not the host primary', () {
      final host = ThemeData(colorSchemeSeed: Colors.teal);
      expect(
        CommentsStyle.resolve(null, host).primary,
        const Color(0xFF374151),
      );
      final dark = ThemeData(brightness: Brightness.dark);
      expect(
        CommentsStyle.resolve(null, dark).primary,
        const Color(0xFF4B5563),
      );
    });

    test(
      'muted text, borders and the alternate surface follow, as on the web',
      () {
        const s = CommentsStyle.light(text: Color(0xFF223344));
        expect(s.textMuted, const Color(0xFF223344).withValues(alpha: 0.7));
        expect(s.border, const Color(0xFF223344).withValues(alpha: 0.2));
        // color-mix(in oklab, #fff 93%, #000 5%) as a browser computes it.
        expect(const CommentsStyle.light().surfaceAlt.toARGB32(), 0xFFEEEEEE);
        expect(const CommentsStyle.dark().surfaceAlt.toARGB32(), 0xFF202736);
        const given = CommentsStyle.light(textMuted: Color(0xFF999999));
        expect(given.textMuted, const Color(0xFF999999));
      },
    );
  });

  group('hex colours', () {
    test('every form a site stores: #rgb, #rgba, #rrggbb, #rrggbbaa', () {
      expect(parseHexColor('#2563eb'), const Color(0xFF2563EB));
      expect(parseHexColor('#2563EB'), const Color(0xFF2563EB));
      expect(parseHexColor('#fff'), const Color(0xFFFFFFFF));
      expect(parseHexColor('#F0a'), const Color(0xFFFF00AA));
      // Alpha last, as in CSS.
      expect(parseHexColor('#f008'), const Color(0x88FF0000));
      expect(parseHexColor('#2563eb80'), const Color(0x802563EB));
      expect(parseHexColor('#2563EB00'), const Color(0x002563EB));
      expect(parseHexColor('  #fff\n'), const Color(0xFFFFFFFF));
    });

    test('anything else is not a colour', () {
      for (final bad in [
        '',
        '2563eb',
        '#',
        '#12',
        '#12345',
        '#1234567',
        '#123456789',
        '#ggg',
        '# fff',
        'rgb(0, 0, 0)',
        'red',
        '0xFF2563EB',
      ]) {
        expect(parseHexColor(bad), isNull, reason: bad);
      }
    });
  });

  group('fromMap', () {
    test('reads the web keys; what is missing keeps the defaults', () {
      final s = CommentsStyle.fromMap({
        'primary': '#2563eb',
        'onPrimary': '#fff',
        'link': '#1d4ed8',
        'danger': '#b00',
        'surfaceAlt': '#f1f5f9',
        'border': '#e2e8f0',
        'textMuted': '#64748b',
        'primaryHover': '#1e40af',
        'linkHover': '#1e3a8a',
        'successHover': '#166534',
        'dangerHover': '#991b1b',
        'warningHover': '#c2410c',
      });
      expect(s.primary, const Color(0xFF2563EB));
      expect(s.onPrimary, const Color(0xFFFFFFFF));
      expect(s.link, const Color(0xFF1D4ED8));
      expect(s.danger, const Color(0xFFBB0000));
      expect(s.surfaceAlt, const Color(0xFFF1F5F9));
      expect(s.border, const Color(0xFFE2E8F0));
      expect(s.textMuted, const Color(0xFF64748B));
      expect(s.primaryHover, const Color(0xFF1E40AF));
      expect(s.linkHover, const Color(0xFF1E3A8A));
      expect(s.successHover, const Color(0xFF166534));
      expect(s.dangerHover, const Color(0xFF991B1B));
      expect(s.warningHover, const Color(0xFFC2410C));
      const d = CommentsStyle.light();
      expect(s.brightness, Brightness.light);
      expect(s.success, d.success);
      expect(s.warning, d.warning);
      expect(s.surface, d.surface);
      expect(s.text, d.text);
    });

    test('an empty map is the defaults for the brightness; link from the '
        'host', () {
      final host = ThemeData(colorSchemeSeed: Colors.teal);
      final light = CommentsStyle.resolve(CommentsStyle.fromMap({}), host);
      expect(light.colors, CommentsStyle.resolve(null, host).colors);
      final darkHost = ThemeData(
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
      );
      final dark = CommentsStyle.resolve(
        CommentsStyle.fromMap({}, brightness: Brightness.dark),
        darkHost,
      );
      expect(dark.colors, CommentsStyle.resolve(null, darkHost).colors);
    });

    test('derived colours follow what was given, as with named arguments', () {
      final s = CommentsStyle.fromMap({'text': '#223344', 'primary': '#123'});
      expect(s.textMuted, const Color(0xFF223344).withValues(alpha: 0.7));
      expect(s.border, const Color(0xFF223344).withValues(alpha: 0.2));
      expect(
        s.primaryHover,
        const CommentsStyle.light(primary: Color(0xFF112233)).primaryHover,
      );
    });

    test('unknown keys and bad values are ignored, bad ones printed', () {
      final printed = <String?>[];
      final previous = debugPrint;
      debugPrint = (message, {wrapWidth}) => printed.add(message);
      addTearDown(() => debugPrint = previous);

      final s = CommentsStyle.fromMap({
        'accent': '#ff0000',
        'onSuccess': '#000',
        'primary': 'blue',
        'link': 42,
        'danger': '',
        'success': null,
        'warning': ['#fff'],
        'text': '#2563ebf',
      });
      const d = CommentsStyle.light();
      expect(s.primary, d.primary);
      expect(s.danger, d.danger);
      expect(s.success, d.success);
      expect(s.warning, d.warning);
      expect(s.text, d.text);
      expect(
        CommentsStyle.resolve(s, ThemeData()).link,
        ThemeData().colorScheme.primary,
      );
      expect(printed, hasLength(4));
      expect(
        printed.join('\n'),
        allOf(
          contains('"primary"'),
          contains('"link"'),
          contains('"warning"'),
          contains('"text"'),
        ),
      );
    });

    test('a surface without a text colour gets a readable one, as on the '
        'web', () {
      expect(
        CommentsStyle.fromMap({'surface': '#0b1020'}).text,
        const Color(0xFFE5E7EB),
      );
      expect(
        CommentsStyle.fromMap({
          'surface': '#fffbeb',
        }, brightness: Brightness.dark).text,
        const Color(0xFF111827),
      );
      expect(
        CommentsStyle.fromMap({'surface': '#0b1020', 'text': '#ffff00'}).text,
        const Color(0xFFFFFF00),
      );
    });

    test('light and dark are two maps, one per brightness', () {
      final dark = CommentsStyle.fromMap({
        'primary': '#3b82f6',
      }, brightness: Brightness.dark);
      expect(dark.brightness, Brightness.dark);
      expect(dark.primary, const Color(0xFF3B82F6));
      expect(dark.surface, const CommentsStyle.dark().surface);
      expect(dark.surfaceAlt, const CommentsStyle.dark().surfaceAlt);
    });
  });

  testWidgets('a sheet takes its sizes from the scale, not the host', (
    tester,
  ) async {
    const huge = TextStyle(fontSize: 30, fontFamily: 'HostFont');
    final host = ThemeData(
      textTheme: const TextTheme(
        bodyLarge: huge,
        bodyMedium: huge,
        labelLarge: huge,
        titleMedium: huge,
        titleLarge: huge,
      ),
    );
    final style = CommentsStyle.resolve(null, host);
    await tester.pumpWidget(
      MaterialApp(
        theme: host,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showComntoSheet<void>(
              context: context,
              style: style.sheetStyle,
              builder: (_) => ComntoSheet(
                style: style.sheetStyle,
                title: 'Title',
                closeLabel: 'Close',
                body: const TextField(),
                actions: [
                  ComntoSheetButton(
                    style: style.sheetStyle,
                    label: 'Send',
                    onPressed: () {},
                  ),
                ],
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.style.fontSize, ComntoScale.textBody);
    // The family is still the host's.
    expect(field.style.fontFamily, 'HostFont');
    final title = tester.renderObject<RenderParagraph>(find.text('Title'));
    expect(title.text.style!.fontSize, ComntoScale.textTitle);
    final send = tester.renderObject<RenderParagraph>(find.text('Send'));
    expect(send.text.style!.fontSize, ComntoScale.textLabel);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.style!.backgroundColor!.resolve({}), style.primary);
  });
}
