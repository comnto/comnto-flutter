import 'package:comnto/src/data/models.dart' show EditorTool;
import 'package:comnto/src/editor/composer_style.dart';
import 'package:comnto/src/editor/editor_controller.dart';
import 'package:comnto/src/editor/link_sheet.dart';
import 'package:comnto/src/editor/quill_codec.dart';
import 'package:comnto/src/editor/toolbar.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:comnto/src/theming/sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, Document;
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_test/flutter_test.dart';

CommentEditorController controllerFor(
  Delta delta, {
  Set<EditorTool> disabledTools = const {},
}) => CommentEditorController(
  document: Document.fromDelta(delta),
  disabledTools: disabledTools,
);

/// The document without the editor-only direction attribute.
Delta contentOf(CommentEditorController c) {
  final out = Delta();
  for (final op in c.document.toDelta().toList()) {
    final attributes = {...?op.attributes}..remove('direction');
    out.insert(op.data, attributes.isEmpty ? null : attributes);
  }
  return out;
}

void main() {
  group('link address', () {
    String? href(String input) => resolveLinkHref(input).href;

    test('keeps http, https and mailto', () {
      expect(href(' https://example.com/a?b '), 'https://example.com/a?b');
      expect(href('http://example.com'), 'http://example.com');
      expect(href('mailto:me@example.com'), 'mailto:me@example.com');
      expect(href('HTTPS://Example.com'), 'HTTPS://Example.com');
    });

    test('adds https:// or mailto: when the scheme is missing', () {
      expect(href('example.com'), 'https://example.com');
      expect(href('www.example.com/path'), 'https://www.example.com/path');
      expect(href('example.com:8080/x'), 'https://example.com:8080/x');
      expect(href('localhost:3000'), 'https://localhost:3000');
      expect(href('me@example.com'), 'mailto:me@example.com');
    });

    test('refuses other schemes and non-addresses', () {
      for (final input in [
        '',
        '  ',
        'javascript:alert(1)',
        'ftp://example.com',
        'tel:123',
        'data:text/html,x',
        'http://',
        'not a link',
        'mailto:',
      ]) {
        expect(
          resolveLinkHref(input).problem,
          LinkProblem.invalid,
          reason: input,
        );
      }
    });

    test('refuses an address over 1000 characters', () {
      final long = 'https://example.com/${'a' * 980}';
      expect(href(long), long);
      expect(resolveLinkHref('${long}a').problem, LinkProblem.tooLong);
    });
  });

  group('link at the selection', () {
    final c = controllerFor(
      Delta()
        ..insert('see ')
        ..insert('the ', {'link': 'https://e.com'})
        ..insert('site', {'link': 'https://e.com', 'bold': true})
        ..insert(' now\n'),
    );

    test('is the whole link around a caret', () {
      c.updateSelection(
        const TextSelection.collapsed(offset: 6),
        ChangeSource.local,
      );
      expect(linkAt(c)?.range, const TextRange(start: 4, end: 12));
      expect(linkAt(c)?.href, 'https://e.com');
    });

    test('includes a caret just after it', () {
      c.updateSelection(
        const TextSelection.collapsed(offset: 12),
        ChangeSource.local,
      );
      expect(linkAt(c)?.range, const TextRange(start: 4, end: 12));
    });

    test('is null outside a link', () {
      c.updateSelection(
        const TextSelection.collapsed(offset: 2),
        ChangeSource.local,
      );
      expect(linkAt(c), isNull);
      c.updateSelection(
        const TextSelection.collapsed(offset: 14),
        ChangeSource.local,
      );
      expect(linkAt(c), isNull);
    });
  });

  group('toolbar', () {
    final toggle = find.byKey(const ValueKey('composer-formatting-toggle'));

    Future<CommentEditorController> pump(
      WidgetTester tester, {
      Delta? delta,
      Set<EditorTool> disabledTools = const {},
      TextDirection direction = TextDirection.ltr,
      ComntoStrings? strings,
      VoidCallback? onImage,
      bool formattingOpen = true,
      // Narrow puts spoiler among the formatting tools, so all are in one row.
      bool narrow = false,
    }) async {
      final c = controllerFor(
        delta ?? (Delta()..insert('hello world\n')),
        disabledTools: disabledTools,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: direction,
            child: Scaffold(
              body: Builder(
                builder: (context) => CommentToolbar(
                  key: ObjectKey(c),
                  controller: c,
                  style: ComposerStyle.fromTheme(Theme.of(context)),
                  strings: strings ?? ComntoStrings.forLanguage('en'),
                  onImage: onImage,
                  narrow: narrow,
                ),
              ),
            ),
          ),
        ),
      );
      if (formattingOpen && toggle.evaluate().isNotEmpty) {
        await tester.tap(toggle);
        await tester.pump();
      }
      return c;
    }

    bool selected(WidgetTester tester, ComposerTool tool) =>
        tester.widget<IconButton>(find.byKey(ValueKey(tool))).isSelected!;

    group('layout', () {
      Finder tool(ComposerTool t) => find.byKey(ValueKey(t));
      final row = find.byKey(const ValueKey('composer-formatting-row'));

      testWidgets(
        'one primary row: images, spoiler and the formatting button',
        (tester) async {
          await pump(tester, onImage: () {}, formattingOpen: false);
          expect(tool(ComposerTool.image), findsOneWidget);
          expect(tool(ComposerTool.spoiler), findsOneWidget);
          expect(toggle, findsOneWidget);
          expect(row, findsNothing);
          for (final t in ComposerTool.values) {
            if (t == ComposerTool.image || t == ComposerTool.spoiler) continue;
            expect(tool(t), findsNothing, reason: '$t');
          }
          final y = tester.getCenter(toggle).dy;
          expect(tester.getCenter(tool(ComposerTool.image)).dy, y);
          expect(tester.getCenter(tool(ComposerTool.spoiler)).dy, y);
        },
      );

      testWidgets(
        'the formatting button reveals the formatting row, and hides it again',
        (tester) async {
          await pump(tester, onImage: () {}, formattingOpen: false);
          await tester.tap(toggle);
          await tester.pump();
          expect(row, findsOneWidget);
          for (final t in const [
            ComposerTool.bold,
            ComposerTool.italic,
            ComposerTool.underline,
            ComposerTool.strike,
            ComposerTool.code,
            ComposerTool.codeBlock,
            ComposerTool.link,
          ]) {
            expect(
              find.descendant(of: row, matching: tool(t)),
              findsOneWidget,
              reason: '$t',
            );
          }
          // Spoiler is in one place: beside the button where there is room.
          expect(tool(ComposerTool.spoiler), findsNothing);
          // Not a dropdown: it takes the tools' place in the same row.
          expect(find.byType(MenuAnchor), findsNothing);
          expect(toggle, findsNothing);
          expect(tool(ComposerTool.image), findsNothing);
          final close = find.byKey(const ValueKey('composer-formatting-close'));
          expect(tester.getCenter(close).dy, tester.getCenter(row).dy);

          await tester.tap(close);
          await tester.pump();
          expect(row, findsNothing);
          expect(toggle, findsOneWidget);
        },
      );

      testWidgets('narrow: spoiler is only among the formatting tools', (
        tester,
      ) async {
        final c = controllerFor(Delta()..insert('hi\n'));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => CommentToolbar(
                  controller: c,
                  style: ComposerStyle.fromTheme(Theme.of(context)),
                  strings: ComntoStrings.forLanguage('en'),
                  narrow: true,
                ),
              ),
            ),
          ),
        );
        expect(tool(ComposerTool.spoiler), findsNothing);
        await tester.tap(toggle);
        await tester.pump();
        expect(
          find.descendant(of: row, matching: tool(ComposerTool.spoiler)),
          findsOneWidget,
        );
      });

      testWidgets('the formatting row scrolls sideways when narrow', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(200, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pump(tester);
        final link = tool(ComposerTool.link);
        expect(tester.getTopLeft(link).dx, greaterThan(200));
        await tester.drag(row, const Offset(-400, 0));
        await tester.pump();
        expect(tester.getTopRight(link).dx, lessThanOrEqualTo(200 + 1e-6));
        expect(tester.takeException(), isNull);
      });

      testWidgets('disabled tools are hidden in both rows', (tester) async {
        await pump(
          tester,
          disabledTools: {EditorTool.spoiler, EditorTool.bold},
        );
        expect(tool(ComposerTool.spoiler), findsNothing);
        expect(tool(ComposerTool.bold), findsNothing);
        expect(tool(ComposerTool.italic), findsOneWidget);
        // No image picker given: no image button.
        expect(tool(ComposerTool.image), findsNothing);
      });

      testWidgets(
        'with every formatting tool off there is no formatting button',
        (tester) async {
          await pump(
            tester,
            disabledTools: {
              EditorTool.bold,
              EditorTool.italic,
              EditorTool.underline,
              EditorTool.strike,
              EditorTool.code,
              EditorTool.codeBlock,
              EditorTool.link,
            },
            onImage: () {},
          );
          expect(toggle, findsNothing);
          expect(row, findsNothing);
          expect(tool(ComposerTool.spoiler), findsOneWidget);
          expect(tool(ComposerTool.image), findsOneWidget);
        },
      );

      testWidgets(
        'the formatting button lights up in formatted text, even with the row closed',
        (tester) async {
          final c = await pump(
            tester,
            delta: Delta()
              ..insert('bold', {'bold': true})
              ..insert(' plain\n'),
            formattingOpen: false,
          );
          c.updateSelection(
            const TextSelection.collapsed(offset: 2),
            ChangeSource.local,
          );
          await tester.pump();
          expect(tester.widget<IconButton>(toggle).isSelected, isTrue);
          c.updateSelection(
            const TextSelection.collapsed(offset: 7),
            ChangeSource.local,
          );
          await tester.pump();
          expect(tester.widget<IconButton>(toggle).isSelected, isFalse);
        },
      );

      testWidgets('spoiler beside the formatting button does not light it up', (
        tester,
      ) async {
        final c = await pump(
          tester,
          delta: Delta()
            ..insert('hidden', {spoilerKey: true})
            ..insert(' plain\n'),
          formattingOpen: false,
        );
        c.updateSelection(
          const TextSelection.collapsed(offset: 2),
          ChangeSource.local,
        );
        await tester.pump();
        expect(selected(tester, ComposerTool.spoiler), isTrue);
        expect(tester.widget<IconButton>(toggle).isSelected, isFalse);
      });
    });

    testWidgets('shows every tool, minus disabled ones', (tester) async {
      await pump(tester, narrow: true);
      for (final tool in ComposerTool.values) {
        expect(
          find.byKey(ValueKey(tool)),
          // These two show only with their callbacks.
          tool == ComposerTool.image || tool == ComposerTool.mention
              ? findsNothing
              : findsOneWidget,
        );
      }
      await pump(
        tester,
        disabledTools: {EditorTool.spoiler, EditorTool.codeBlock},
        onImage: () {},
        narrow: true,
      );
      expect(find.byKey(const ValueKey(ComposerTool.spoiler)), findsNothing);
      expect(find.byKey(const ValueKey(ComposerTool.codeBlock)), findsNothing);
      expect(find.byKey(const ValueKey(ComposerTool.bold)), findsOneWidget);
      // The image button is with the tools the formatting ones replace.
      await tester.tap(find.byKey(const ValueKey('composer-formatting-close')));
      await tester.pump();
      expect(find.byKey(const ValueKey(ComposerTool.image)), findsOneWidget);
    });

    testWidgets('toggles formats and highlights the active ones', (
      tester,
    ) async {
      final c = await pump(tester, narrow: true);
      c.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 5),
        ChangeSource.local,
      );
      await tester.tap(find.byKey(const ValueKey(ComposerTool.bold)));
      await tester.tap(find.byKey(const ValueKey(ComposerTool.spoiler)));
      await tester.pump();
      expect(
        contentOf(c),
        Delta()
          ..insert('hello', {'bold': true, spoilerKey: true})
          ..insert(' world\n'),
      );
      expect(selected(tester, ComposerTool.bold), isTrue);
      expect(selected(tester, ComposerTool.spoiler), isTrue);
      expect(selected(tester, ComposerTool.italic), isFalse);

      await tester.tap(find.byKey(const ValueKey(ComposerTool.bold)));
      await tester.pump();
      expect(selected(tester, ComposerTool.bold), isFalse);

      await tester.tap(find.byKey(const ValueKey(ComposerTool.codeBlock)));
      await tester.pump();
      expect(selected(tester, ComposerTool.codeBlock), isTrue);
      // Inline formats do not apply inside a code block.
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey(ComposerTool.bold)))
            .onPressed,
        isNull,
      );
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('spoiler stays on while typing, like bold, as one mark', (
      tester,
    ) async {
      final c = await pump(
        tester,
        delta: Delta()..insert('hi\n'),
        narrow: true,
      );
      c.updateSelection(
        const TextSelection.collapsed(offset: 2),
        ChangeSource.local,
      );
      Future<void> type(String text) async {
        for (final char in text.split('')) {
          final at = c.selection.start;
          c.replaceText(at, 0, char, TextSelection.collapsed(offset: at + 1));
          await tester.pump();
          expect(
            selected(tester, ComposerTool.spoiler),
            isTrue,
            reason: 'after "$char"',
          );
        }
      }

      String html() => const QuillBodyCodec().encode(c.document).html;

      await tester.tap(find.byKey(const ValueKey(ComposerTool.spoiler)));
      await tester.tap(find.byKey(const ValueKey(ComposerTool.bold)));
      await tester.pump();
      await type(' big');
      await tester.tap(find.byKey(const ValueKey(ComposerTool.bold)));
      await tester.pump();
      await type(' news');
      // Bold and plain spoiler text share one <mark>.
      expect(html(), '<p>hi<mark><strong> big</strong> news</mark></p>');

      // On a new line the spoiler carries on, as bold does.
      final at = c.selection.start;
      c.replaceText(at, 0, '\n', TextSelection.collapsed(offset: at + 1));
      await type('x');
      expect(
        html(),
        '<p>hi<mark><strong> big</strong> news</mark></p><p><mark>x</mark></p>',
      );

      await tester.tap(find.byKey(const ValueKey(ComposerTool.spoiler)));
      await tester.pump();
      final end = c.selection.start;
      c.replaceText(end, 0, '!', TextSelection.collapsed(offset: end + 1));
      await tester.pump();
      expect(selected(tester, ComposerTool.spoiler), isFalse);
      expect(html(), endsWith('<p><mark>x</mark>!</p>'));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('has accessible labels, in Arabic too', (tester) async {
      await pump(tester, narrow: true);
      expect(find.byTooltip('Bold'), findsOneWidget);
      expect(find.byTooltip('Spoiler'), findsOneWidget);
      expect(find.byTooltip('Code block'), findsOneWidget);
      final handle = tester.ensureSemantics();
      // The tooltip is what screen readers announce.
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey(ComposerTool.bold)))
            .tooltip,
        'Bold',
      );
      handle.dispose();

      await pump(
        tester,
        strings: ComntoStrings.forLanguage('ar'),
        narrow: true,
      );
      expect(find.byTooltip('غامق'), findsOneWidget);
      expect(find.byTooltip('حرق'), findsOneWidget);
    });

    testWidgets('lays the buttons out from the right in RTL', (tester) async {
      await pump(tester, direction: TextDirection.rtl);
      final bold = tester.getCenter(
        find.byKey(const ValueKey(ComposerTool.bold)),
      );
      final link = tester.getCenter(
        find.byKey(const ValueKey(ComposerTool.link)),
      );
      expect(bold.dx, greaterThan(link.dx));
    });

    group('link dialog', () {
      testWidgets('links the selected text', (tester) async {
        final c = await pump(tester);
        c.updateSelection(
          const TextSelection(baseOffset: 6, extentOffset: 11),
          ChangeSource.local,
        );
        await tester.tap(find.byKey(const ValueKey(ComposerTool.link)));
        await tester.pumpAndSettle();
        expect(find.text('Add link'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'world'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, 'example.com');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          contentOf(c),
          Delta()
            ..insert('hello ')
            ..insert('world', {'link': 'https://example.com'})
            ..insert('\n'),
        );
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('inserts the address when nothing is selected', (
        tester,
      ) async {
        final c = await pump(tester);
        c.updateSelection(
          const TextSelection.collapsed(offset: 6),
          ChangeSource.local,
        );
        await tester.tap(find.byKey(const ValueKey(ComposerTool.link)));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'me@example.com');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          contentOf(c),
          Delta()
            ..insert('hello ')
            ..insert('mailto:me@example.com', {'link': 'mailto:me@example.com'})
            ..insert('world\n'),
        );
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('uses the typed text', (tester) async {
        final c = await pump(tester);
        c.updateSelection(
          const TextSelection.collapsed(offset: 11),
          ChangeSource.local,
        );
        await tester.tap(find.byKey(const ValueKey(ComposerTool.link)));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'https://e.com');
        await tester.enterText(find.byType(TextField).last, ' site');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          contentOf(c),
          Delta()
            ..insert('hello world')
            ..insert(' site', {'link': 'https://e.com'})
            ..insert('\n'),
        );
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('edits and removes an existing link', (tester) async {
        final c = await pump(
          tester,
          delta: Delta()
            ..insert('go ')
            ..insert('here', {'link': 'https://old.example'})
            ..insert('\n'),
        );
        c.updateSelection(
          const TextSelection.collapsed(offset: 5),
          ChangeSource.local,
        );
        await tester.tap(find.byKey(const ValueKey(ComposerTool.link)));
        await tester.pumpAndSettle();
        expect(find.text('Edit link'), findsOneWidget);
        expect(
          find.widgetWithText(TextField, 'https://old.example'),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextField).first, 'new.example');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          contentOf(c),
          Delta()
            ..insert('go ')
            ..insert('here', {'link': 'https://new.example'})
            ..insert('\n'),
        );

        c.updateSelection(
          const TextSelection.collapsed(offset: 4),
          ChangeSource.local,
        );
        await tester.tap(find.byKey(const ValueKey(ComposerTool.link)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();
        expect(contentOf(c), Delta()..insert('go here\n'));
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets('opens as a bottom sheet above the keyboard', (tester) async {
        addTearDown(tester.view.reset);
        final c = await pump(tester);
        c.updateSelection(
          const TextSelection(baseOffset: 6, extentOffset: 11),
          ChangeSource.local,
        );
        await tester.tap(find.byKey(const ValueKey(ComposerTool.link)));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
        final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
        final save = find.widgetWithText(FilledButton, 'Save');
        // Full width inside the sheet's padding (sheets stop at 640 wide).
        expect(
          tester.getSize(save).width,
          tester.getSize(find.byType(ComntoSheet)).width - 32,
        );

        final ratio = tester.view.devicePixelRatio;
        tester.view.padding = FakeViewPadding(bottom: 34 * ratio);
        tester.view.viewPadding = FakeViewPadding(bottom: 34 * ratio);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(save).bottom,
          lessThanOrEqualTo(screen.height - 34),
        );

        // The keyboard takes the bottom 300: the sheet moves above it.
        tester.view.viewInsets = FakeViewPadding(bottom: 300 * ratio);
        tester.view.padding = FakeViewPadding.zero;
        await tester.pumpAndSettle();
        expect(
          tester.getRect(save).bottom,
          lessThanOrEqualTo(screen.height - 300),
        );
        expect(find.text('Add link'), findsOneWidget);
        await tester.tap(find.byTooltip('Cancel'));
        await tester.pumpAndSettle();
      });

      testWidgets('the link field reads left to right in Arabic', (
        tester,
      ) async {
        final c = controllerFor(Delta()..insert('مرحبا\n'));
        // An Arabic app: the dialog opens in the app's overlay, so the
        // locale, not a Directionality around the toolbar, sets RTL.
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: Builder(
                builder: (context) => CommentToolbar(
                  key: ObjectKey(c),
                  controller: c,
                  style: ComposerStyle.fromTheme(Theme.of(context)),
                  strings: ComntoStrings.forLanguage('ar'),
                ),
              ),
            ),
          ),
        );
        c.updateSelection(
          const TextSelection.collapsed(offset: 5),
          ChangeSource.local,
        );
        await tester.tap(toggle);
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey(ComposerTool.link)));
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        final url = tester.widget<TextField>(fields.first);
        expect(url.decoration!.labelText, 'الرابط');
        expect(url.textDirection, TextDirection.ltr);
        final hint = tester.renderObject<RenderParagraph>(
          find.text('https://'),
        );
        expect(hint.textDirection, TextDirection.ltr);
        expect(
          tester.widget<TextField>(fields.last).decoration!.labelText,
          'العنوان',
        );
        await tester.tap(find.byTooltip('إلغاء'));
        await tester.pumpAndSettle();
      });

      testWidgets('refuses an address it cannot link', (tester) async {
        final c = await pump(tester);
        c.updateSelection(
          const TextSelection(baseOffset: 0, extentOffset: 5),
          ChangeSource.local,
        );
        await tester.tap(find.byKey(const ValueKey(ComposerTool.link)));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).first,
          'javascript:alert(1)',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            "javascript:alert(1) isn't a web or email address, so it can't be "
            'added as a link.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Cancel'));
        await tester.pumpAndSettle();
        expect(contentOf(c), Delta()..insert('hello world\n'));
      });
    });
  });
}
