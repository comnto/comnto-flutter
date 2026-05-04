import 'package:comnto/src/data/models.dart' show EditorTool;
import 'package:comnto/src/editor/comment_editor.dart';
import 'package:comnto/src/editor/editor_controller.dart';
import 'package:comnto/src/editor/quill_codec.dart';
import 'package:comnto/src/rendering/comment_body.dart'
    show CommentTextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_test/flutter_test.dart';

CommentEditorController controllerFor(
  Delta delta, {
  CommentTextDirection direction = CommentTextDirection.auto,
  TextDirection fallback = TextDirection.ltr,
  Set<EditorTool> disabledTools = const {},
}) => CommentEditorController(
  document: Document.fromDelta(delta),
  direction: direction,
  fallback: fallback,
  disabledTools: disabledTools,
);

/// The direction of each line, as quill will lay it out: `direction: rtl`
/// is the opposite of the ambient direction (the fallback).
List<String> directions(CommentEditorController c) => [
  for (final node in c.document.root.children)
    for (final line in node is Block ? node.children : [node])
      (line.style.attributes[Attribute.direction.key]?.value == 'rtl') !=
              (c.fallback == TextDirection.rtl)
          ? 'rtl'
          : 'ltr',
];

void type(CommentEditorController c, String text) {
  for (final char in text.split('')) {
    final at = c.selection.extentOffset;
    c.replaceText(at, 0, char, TextSelection.collapsed(offset: at + 1));
  }
}

/// (direction, side) of every line with letters, as laid out.
List<(TextDirection, String)> laidOut(WidgetTester tester) => [
  for (final e
      in find
          .descendant(
            of: find.byType(QuillEditor),
            matching: find.byType(RichText),
          )
          .evaluate())
    if (RegExp(
      r'\p{L}',
      unicode: true,
    ).hasMatch((e.widget as RichText).text.toPlainText()))
      _line(e.widget as RichText, Directionality.of(e)),
];

(TextDirection, String) _line(RichText text, TextDirection ambient) {
  final direction = text.textDirection ?? ambient;
  final rtl = direction == TextDirection.rtl;
  return (
    direction,
    switch (text.textAlign) {
      TextAlign.left => 'left',
      TextAlign.right => 'right',
      TextAlign.start => rtl ? 'right' : 'left',
      TextAlign.end => rtl ? 'left' : 'right',
      _ => 'other',
    },
  );
}

void main() {
  group('direction', () {
    test('an empty line follows the fallback', () {
      expect(directions(controllerFor(Delta()..insert('\n'))), ['ltr']);
      final rtl = controllerFor(
        Delta()..insert('\n'),
        fallback: TextDirection.rtl,
      );
      expect(directions(rtl), ['rtl']);
      // Nothing to write: the line takes the ambient direction.
      expect(rtl.document.toDelta(), Delta()..insert('\n'));
    });

    test('is recomputed on every edit', () {
      final c = controllerFor(Delta()..insert('\n'));
      type(c, '2026 ');
      expect(directions(c), ['ltr']); // neutral: the fallback
      type(c, 'كانت');
      expect(directions(c), ['rtl']);
      // The first strong character decides, wherever it is typed.
      c.replaceText(0, 0, 'Hi ', const TextSelection.collapsed(offset: 3));
      expect(directions(c), ['ltr']);
      c.replaceText(0, 3, '', const TextSelection.collapsed(offset: 0));
      expect(directions(c), ['rtl']);
    });

    test('neutral lines follow a new fallback', () {
      final c = controllerFor(Delta()..insert('123\nabc\nمرحبا\n'));
      expect(directions(c), ['ltr', 'ltr', 'rtl']);
      c.configure(fallback: TextDirection.rtl);
      expect(directions(c), ['rtl', 'ltr', 'rtl']);
      // Not an undo step.
      expect(c.hasUndo, isFalse);
    });

    test('links and inline code do not decide', () {
      final c = controllerFor(
        Delta()
          ..insert('Flutter', {'link': 'https://flutter.dev'})
          ..insert(' رائع\n')
          ..insert('npm i', {'code': true})
          ..insert(' ثم شغّل\n')
          ..insert('@sam شكراً\n'),
      );
      // A typed @name is text, as it will be once sent (the renderer
      // skips only real mention spans).
      expect(directions(c), ['rtl', 'rtl', 'ltr']);
    });

    test('code block lines take their own text, whatever the host forces', () {
      final c = controllerFor(
        Delta()
          ..insert('مرحبا')
          ..insert('\n', {'code-block': true})
          ..insert('x = 1;')
          ..insert('\n', {'code-block': true})
          ..insert('}')
          ..insert('\n', {'code-block': true})
          ..insert('Hello\n'),
        direction: CommentTextDirection.rtl,
        fallback: TextDirection.ltr,
      );
      // `}` has no letter: the block's first line (Arabic) decides.
      expect(directions(c), ['rtl', 'ltr', 'rtl', 'rtl']);
    });

    test('a code line with no letters follows its block', () {
      final c = controllerFor(
        Delta()
          ..insert('if (x) {')
          ..insert('\n', {'code-block': true})
          ..insert('}')
          ..insert('\n', {'code-block': true}),
        fallback: TextDirection.rtl,
      );
      expect(directions(c), ['ltr', 'ltr']);
    });

    test('the host setting overrides the text', () {
      final delta = Delta()..insert('Hello\nمرحبا\n');
      expect(
        directions(controllerFor(delta, direction: CommentTextDirection.rtl)),
        ['rtl', 'rtl'],
      );
      expect(
        directions(controllerFor(delta, direction: CommentTextDirection.ltr)),
        ['ltr', 'ltr'],
      );
    });

    test('a paste is laid out per line', () {
      final c = controllerFor(Delta()..insert('\n'));
      c.replaceText(
        0,
        0,
        'first line\nالسطر الثاني\nthird',
        const TextSelection.collapsed(offset: 29),
      );
      expect(directions(c), ['ltr', 'rtl', 'ltr']);
    });

    test('one undo reverts an edit with its direction change', () {
      final c = controllerFor(Delta()..insert('abc\n'));
      c.replaceText(0, 3, 'مرحبا', const TextSelection.collapsed(offset: 5));
      expect(directions(c), ['rtl']);
      c.undo();
      expect(c.document.toDelta(), Delta()..insert('abc\n'));
    });
  });

  group('an image is alone on its line', () {
    final img = imageEmbedFor('https://i.example/a.jpg').toJson();
    // "ab", the image, "cd": three lines.
    CommentEditorController threeLines() => controllerFor(
      Delta()
        ..insert('ab\n')
        ..insert(img)
        ..insert('\ncd\n'),
    );

    test('typing after it goes on a new line under it', () {
      final c = controllerFor(
        Delta()
          ..insert(img)
          ..insert('\n'),
      );
      c.replaceText(1, 0, 'x', const TextSelection.collapsed(offset: 2));
      expect(
        c.document.toDelta(),
        Delta()
          ..insert(img)
          ..insert('\nx\n'),
      );
      expect(c.selection, const TextSelection.collapsed(offset: 3));
    });

    test('typing before it goes on a new line above it', () {
      final c = controllerFor(
        Delta()
          ..insert(img)
          ..insert('\n'),
      );
      c.replaceText(0, 0, 'x', const TextSelection.collapsed(offset: 1));
      expect(
        c.document.toDelta(),
        Delta()
          ..insert('x\n')
          ..insert(img)
          ..insert('\n'),
      );
      expect(c.selection, const TextSelection.collapsed(offset: 1));
    });

    test('pasted text beside it is split off', () {
      final c = controllerFor(
        Delta()
          ..insert(img)
          ..insert('\n'),
      );
      c.replaceText(1, 0, 'x\ny', const TextSelection.collapsed(offset: 4));
      expect(
        c.document.toDelta(),
        Delta()
          ..insert(img)
          ..insert('\nx\ny\n'),
      );
    });

    test('Backspace under it takes the image, not the line break', () {
      final c = threeLines();
      c.updateSelection(
        const TextSelection.collapsed(offset: 5),
        ChangeSource.local,
      );
      c.replaceText(4, 1, '', const TextSelection.collapsed(offset: 4));
      expect(c.document.toDelta(), Delta()..insert('ab\ncd\n'));
      expect(c.selection, const TextSelection.collapsed(offset: 3));
    });

    test('Delete above it takes the image', () {
      final c = threeLines();
      c.updateSelection(
        const TextSelection.collapsed(offset: 2),
        ChangeSource.local,
      );
      c.replaceText(2, 1, '', const TextSelection.collapsed(offset: 2));
      expect(c.document.toDelta(), Delta()..insert('ab\ncd\n'));
      expect(c.selection, const TextSelection.collapsed(offset: 2));
    });

    test('Backspace on an empty line under it just removes the line', () {
      final c = controllerFor(
        Delta()
          ..insert(img)
          ..insert('\n\n'),
      );
      c.updateSelection(
        const TextSelection.collapsed(offset: 2),
        ChangeSource.local,
      );
      c.replaceText(1, 1, '', const TextSelection.collapsed(offset: 1));
      expect(
        c.document.toDelta(),
        Delta()
          ..insert(img)
          ..insert('\n'),
      );
    });
  });

  group('formats', () {
    test('only the server formats, minus disabled tools', () {
      final c = controllerFor(
        Delta()..insert('abc\n'),
        disabledTools: {EditorTool.bold},
      );
      c.formatText(0, 3, Attribute.bold);
      c.formatText(0, 3, Attribute.h1);
      c.formatText(0, 3, Attribute.indentL1);
      c.formatText(0, 3, Attribute.ul);
      c.formatText(0, 3, const BackgroundAttribute('#ff0000'));
      c.formatText(0, 3, Attribute.rtl);
      expect(c.document.toDelta(), Delta()..insert('abc\n'));

      c.formatText(0, 3, Attribute.italic);
      c.formatText(0, 3, spoilerAttribute);
      expect(
        c.document.toDelta(),
        Delta()
          ..insert('abc', {'italic': true, spoilerKey: true})
          ..insert('\n'),
      );
    });

    test('a typed address becomes a link unless links are disabled', () {
      final c = controllerFor(Delta()..insert('\n'));
      type(c, 'https://example.com and www.example.org ');
      expect(
        [
          for (final op in c.document.toDelta().toList())
            if (op.attributes?['link'] case final String link) link,
        ],
        ['https://example.com', 'https://www.example.org'],
      );

      final off = controllerFor(
        Delta()..insert('\n'),
        disabledTools: {EditorTool.link},
      );
      type(off, 'https://example.com and www.example.org ');
      expect(
        off.document.toDelta().toList().where((op) => op.attributes != null),
        isEmpty,
      );
    });
  });

  test('a loaded comment puts the cursor at its end; a new one at 0', () {
    final edit = CommentEditorController(
      document: const QuillBodyCodec().decode('<p>one</p><p>two</p>'),
    );
    addTearDown(edit.dispose);
    expect(edit.selection, const TextSelection.collapsed(offset: 7));
    final empty = CommentEditorController();
    addTearDown(empty.dispose);
    expect(empty.selection, const TextSelection.collapsed(offset: 0));
  });

  test("link handling does not reach a host app's quill editors", () {
    // Quill's rules are process-wide; ours live in the controller.
    final c = controllerFor(
      Delta()..insert('\n'),
      disabledTools: {EditorTool.link},
    );
    type(c, 'x ');
    final host = QuillController.basic();
    addTearDown(host.dispose);
    for (final char in 'www.example.org https://example.com '.split('')) {
      final at = host.selection.extentOffset;
      host.replaceText(at, 0, char, TextSelection.collapsed(offset: at + 1));
    }
    expect(
      [
        for (final op in host.document.toDelta().toList())
          if (op.attributes?['link'] case final String link) link,
      ],
      ['https://example.com'],
    );
  });

  group('editor widget', () {
    Future<CommentEditorController> pump(
      WidgetTester tester,
      Delta delta, {
      Locale locale = const Locale('en'),
    }) async {
      final c = controllerFor(delta);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: CommentEditor(
              controller: c,
              focusNode: focus,
              placeholder: 'Write a comment',
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      return c;
    }

    testWidgets('arrow keys are swapped on right-to-left lines', (
      tester,
    ) async {
      final c = await pump(tester, Delta()..insert('abcd\nابجد\n'));

      c.updateSelection(
        const TextSelection.collapsed(offset: 2),
        ChangeSource.local,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(c.selection, const TextSelection.collapsed(offset: 1));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(c.selection, const TextSelection.collapsed(offset: 2));

      // The Arabic line starts at 5. Left moves on in text order there.
      c.updateSelection(
        const TextSelection.collapsed(offset: 7),
        ChangeSource.local,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(c.selection, const TextSelection.collapsed(offset: 8));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(c.selection, const TextSelection.collapsed(offset: 6));

      // Shift extends the same way.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(c.selection, const TextSelection(baseOffset: 6, extentOffset: 7));
    });

    testWidgets('paste inserts plain text', (tester) async {
      String? clipboard = 'one\r\ntwo\u2028three\u0007';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => switch (call.method) {
          'Clipboard.getData' => {'text': clipboard},
          'Clipboard.hasStrings' => {'value': true},
          _ => null,
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final c = await pump(
        tester,
        Delta()
          ..insert('bold', {'bold': true})
          ..insert('\n'),
      );
      c.updateSelection(
        const TextSelection.collapsed(offset: 2),
        ChangeSource.local,
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(
        c.document.toDelta(),
        Delta()
          ..insert('bo', {'bold': true})
          ..insert('one\ntwo\nthree')
          ..insert('ld', {'bold': true})
          ..insert('\n'),
      );
      clipboard = null;
    });

    testWidgets('shows the placeholder only while empty', (tester) async {
      final c = await pump(tester, Delta()..insert('\n'));
      expect(find.text('Write a comment'), findsOneWidget);
      c.replaceText(0, 0, 'x', const TextSelection.collapsed(offset: 1));
      await tester.pump();
      expect(find.text('Write a comment'), findsNothing);
    });

    testWidgets("the context menu uses the app's localizations", (
      tester,
    ) async {
      // Quill's menu is Flutter's, so a plain MaterialApp is enough. It
      // shows once the editor has focus (pump focuses it); a long press on
      // an unfocused editor selects a word without a menu.
      await pump(tester, Delta()..insert('hello world\n'));
      await tester.longPress(find.text('hello world', findRichText: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Select all'), findsOneWidget);

      await pump(
        tester,
        Delta()..insert('مرحبا بكم\n'),
        locale: const Locale('ar'),
      );
      await tester.longPress(find.text('مرحبا بكم', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.text('اختيار الكل'), findsOneWidget);
    });

    testWidgets('a long press on a link needs no quill localizations', (
      tester,
    ) async {
      await pump(
        tester,
        Delta()
          ..insert('link', {'link': 'https://example.com'})
          ..insert('\n'),
      );
      await tester.longPress(find.text('link', findRichText: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('lays lines out in their own direction', (tester) async {
      final c = await pump(tester, Delta()..insert('مرحبا\nhello\n'));
      expect(laidOut(tester), [
        (TextDirection.rtl, 'right'),
        (TextDirection.ltr, 'left'),
      ]);
      expect(c.directionAt(0), TextDirection.rtl);

      // Under an RTL app the attribute marks the other line instead.
      final ar = await pump(
        tester,
        Delta()
          ..insert('مرحبا\nhello\n')
          ..insert('code')
          ..insert('\n', {'code-block': true}),
        locale: const Locale('ar'),
      );
      await tester.pump();
      expect(laidOut(tester), [
        (TextDirection.rtl, 'right'),
        (TextDirection.ltr, 'left'),
        (TextDirection.ltr, 'left'),
      ]);
      expect(ar.fallback, TextDirection.rtl);
    });
  });

  test('pasted text is normalised', () {
    expect(
      plainPasteText('a\r\nb\rc\u2028d\u2029e\u0000f\tg'),
      'a\nb\nc\nd\nef\tg',
    );
  });

  group('sample bodies round-trip through the editor', () {
    // Stored bodies mixing Arabic and English. Loaded with the direction
    // pass under either ambient direction, they encode back byte for byte.
    const rel = 'target="_blank" rel="noopener noreferrer nofollow"';
    const samples = {
      'pure Arabic':
          '<p>مرحبا بكم في التعليقات، هذا نص عربي بالكامل.</p>'
          '<p>سطر فيه <strong>خط عريض</strong> و<em>مائل</em> و<u>تسطير</u>.</p>'
          '<p>سطر أول<br />سطر ثانٍ في الفقرة نفسها</p>',
      'Arabic starting with an English word':
          '<p>Flutter إطار عمل رائع لبناء التطبيقات.</p>'
          '<p>React أو Vue؟ <s>الاختيار سهل</s> الاختيار صعب.</p>'
          '<p>هذا السطر يبدأ بالعربية ثم Flutter ثم عربي.</p>',
      'digits and an @-handle first':
          '<p>@sam شكراً على الرد!</p>'
          '<p>2026 كانت سنة جيدة، وحصلنا على 15 تعليقاً.</p>'
          '<p>١٢٣ أرقام هندية في البداية.</p>'
          '<p>123 456</p>',
      'link and spoiler':
          '<p>شاهد <a href="https://example.com/ar" $rel>الموقع</a> للتعليقات.</p>'
          '<p>تحذير: <mark>البطل يموت في النهاية</mark> 😅</p>'
          '<p></p>'
          '<p>English paragraph with a <a href="https://example.com/?a=1&amp;b=2" $rel>link</a>'
          ' and a <mark><strong>bold spoiler</strong></mark>.</p>'
          '<p>كلمة <strong><em>عريضة مائلة</em></strong> ثم <code>inline_code()</code> هنا.</p>',
      'code block with Arabic around it':
          '<p>جرّب هذا الكود وأخبرني بالنتيجة:</p>'
          '<pre><code>// تعليق بالعربية\n'
          "final name = 'ضيف';\n"
          'if (a &lt; b &amp;&amp; c &gt; d) {\n'
          '  print(name);\n'
          '}</code></pre>'
          '<p>استخدم <code>print</code> للتجربة.</p>',
    };
    const codec = QuillBodyCodec();
    for (final MapEntry(key: name, value: html) in samples.entries) {
      for (final fallback in TextDirection.values) {
        test('$name (${fallback.name})', () {
          final c = CommentEditorController(
            document: codec.decode(html),
            fallback: fallback,
          );
          expect(codec.encode(c.document).html, html);
        });
      }
    }
  });

  test('images round-trip through the editor document', () {
    final c = controllerFor(
      Delta()
        ..insert(
          imageEmbedFor(
            'https://i.example/m.jpg',
            href: 'https://i.example/o.jpg',
          ).toJson(),
        )
        ..insert('\n'),
    );
    expect(
      const QuillBodyCodec().encode(c.document).html,
      '<p><a href="https://i.example/o.jpg" target="_blank" '
      'rel="noopener noreferrer nofollow"><img src="https://i.example/m.jpg" alt="" /></a></p>',
    );
  });
}
