import 'dart:async';
import 'dart:math' as math;

import 'package:comnto/src/rendering/body_style.dart';
import 'package:comnto/src/rendering/comment_body.dart';
import 'package:comnto/src/rendering/document.dart';
import 'package:comnto/src/rendering/image_viewer.dart';
import 'package:comnto/src/rendering/link_opener.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:comnto/src/theming/icons.dart';
import 'package:comnto/src/widgets/comments_style.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const mention =
    '<span data-type="mention" data-id="u1" data-label="John">@John</span>';
final strings = ComntoStrings.forLanguage('en');

Future<void> pumpBody(
  WidgetTester tester,
  String html, {
  TextDirection ambient = TextDirection.ltr,
  CommentTextDirection direction = CommentTextDirection.auto,
  CommentLinkHandler? onOpenLink,
  CommentImageHandler? onOpenImage,
  CommentBodyStyle? style,
  InlineSpan? leading,
  ComntoStrings? bodyStrings,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: ambient,
        child: Scaffold(
          body: SizedBox(
            width: 600,
            child: CommentBody(
              document: CommentDocument.parse(html),
              direction: direction,
              strings: bodyStrings ?? strings,
              onOpenLink: onOpenLink,
              onOpenImage: onOpenImage,
              style: style,
              leading: leading,
            ),
          ),
        ),
      ),
    ),
  );
}

List<RenderParagraph> paragraphs(WidgetTester tester) => tester
    .renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(CommentBody),
        matching: find.byType(RichText),
      ),
    )
    .toList();

String plain(RenderParagraph p) => p.text.toPlainText(
  includeSemanticsLabels: false,
  includePlaceholders: false,
);

/// Left edge of the character at `index` in the paragraph's text.
double left(RenderParagraph p, int index) => p
    .getBoxesForSelection(
      TextSelection(baseOffset: index, extentOffset: index + 1),
    )
    .first
    .left;

double leftOf(RenderParagraph p, String char, [int from = 0]) {
  final i = plain(p).indexOf(char, from);
  expect(i, isNonNegative, reason: 'no "$char" in "${plain(p)}"');
  return left(p, i);
}

Future<void> tapText(
  WidgetTester tester,
  RenderParagraph p,
  String text,
) async {
  final i = plain(p).indexOf(text);
  expect(i, isNonNegative, reason: 'no "$text" in "${plain(p)}"');
  final box = p
      .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
      .first;
  await tester.tapAt(p.localToGlobal(box.toRect().center));
  await tester.pump();
}

/// A bare paragraph with no isolates, to show what isolation fixes.
Future<RenderParagraph> pumpRaw(WidgetTester tester, String text) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.rtl,
      child: Center(child: Text(text, textDirection: TextDirection.rtl)),
    ),
  );
  return tester.renderObject<RenderParagraph>(find.byType(RichText));
}

void main() {
  group('direction', () {
    testWidgets('each paragraph takes its first strong character', (
      tester,
    ) async {
      await pumpBody(
        tester,
        '<p>Hello world</p><p>مرحبا بالعالم</p>'
        '<p>مرحبا Flutter</p><p>Flutter مرحبا</p><p>123 !!</p>',
      );
      expect(paragraphs(tester).map((p) => p.textDirection), [
        TextDirection.ltr,
        TextDirection.rtl,
        TextDirection.rtl,
        TextDirection.ltr,
        TextDirection.ltr, // no strong character: the ambient direction
      ]);
    });

    testWidgets('no strong character follows the ambient direction', (
      tester,
    ) async {
      await pumpBody(tester, '<p>123 !!</p>', ambient: TextDirection.rtl);
      expect(paragraphs(tester).single.textDirection, TextDirection.rtl);
    });

    testWidgets('leading mentions, links and code are skipped', (tester) async {
      await pumpBody(
        tester,
        '<p>$mention مرحبا</p>'
        '<p><a href="https://example.com">https://example.com</a> رابط</p>'
        '<p><code>npm i</code> للتثبيت</p>'
        '<p><span data-type="mention" data-label="أحمد">@أحمد</span> hello</p>',
      );
      expect(paragraphs(tester).map((p) => p.textDirection), [
        TextDirection.rtl,
        TextDirection.rtl,
        TextDirection.rtl,
        TextDirection.ltr,
      ]);
    });

    testWidgets('the host setting forces every paragraph', (tester) async {
      const html = '<p>Hello</p><p>مرحبا</p>';
      await pumpBody(tester, html, direction: CommentTextDirection.rtl);
      expect(paragraphs(tester).map((p) => p.textDirection), [
        TextDirection.rtl,
        TextDirection.rtl,
      ]);
      await pumpBody(tester, html, direction: CommentTextDirection.ltr);
      expect(paragraphs(tester).map((p) => p.textDirection), [
        TextDirection.ltr,
        TextDirection.ltr,
      ]);
    });

    testWidgets('code lines take their own direction, the block the app side', (
      tester,
    ) async {
      await pumpBody(
        tester,
        '<pre><code>if (x) {\n  y();\n}\nمرحبا = 1\n\n</code></pre>',
        ambient: TextDirection.rtl,
        direction: CommentTextDirection.rtl,
      );
      final lines = paragraphs(tester);
      expect(lines.map(plain), ['if (x) {', '  y();', '}', 'مرحبا = 1']);
      // `}` has no letter: the block's first line decides.
      expect(lines.map((p) => p.textDirection), [
        TextDirection.ltr,
        TextDirection.ltr,
        TextDirection.ltr,
        TextDirection.rtl,
      ]);
      // The lines share the block's width; it starts from the app's side.
      final body = tester.getRect(find.byType(CommentBody));
      final rects = [
        for (final p
            in find
                .descendant(
                  of: find.byType(CommentBody),
                  matching: find.byType(RichText),
                )
                .evaluate())
          tester.getRect(find.byWidget(p.widget)),
      ];
      expect(rects.map((r) => r.width).toSet(), hasLength(1));
      expect(body.right - rects.first.right, lessThan(20));
      expect(rects.first.left - body.left, greaterThan(100));
    });

    testWidgets('paragraphs line up with the app, whatever their direction', (
      tester,
    ) async {
      // The text's own left and right edges, in the 600-wide body.
      (double, double) edges(RenderParagraph p) {
        final boxes = p.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: plain(p).length),
        );
        return (
          boxes.map((b) => b.left).reduce(math.min),
          boxes.map((b) => b.right).reduce(math.max),
        );
      }

      // An English comment in an Arabic app starts at the right…
      await pumpBody(
        tester,
        '<p>Hello world, see v2.0 (beta).</p><p>مرحبا بالعالم</p>',
        ambient: TextDirection.rtl,
      );
      var [en, ar] = paragraphs(tester);
      expect(en.textDirection, TextDirection.ltr);
      expect(edges(en).$2, closeTo(600, 1));
      expect(edges(ar).$2, closeTo(600, 1));
      // …and still reads left to right inside: the full stop ends it at the
      // right, the brackets and version stay in order.
      final text = plain(en);
      expect(
        left(en, text.length - 1),
        greaterThan(left(en, text.indexOf(')'))),
      );
      expect(left(en, 0), lessThan(left(en, text.indexOf('('))));
      expect(
        left(en, text.indexOf('v')),
        lessThan(left(en, text.indexOf('0'))),
      );

      // An Arabic comment in an English app starts at the left.
      await pumpBody(tester, '<p>Hi</p><p>مرحبا بالعالم.</p>');
      [en, ar] = paragraphs(tester);
      expect(ar.textDirection, TextDirection.rtl);
      expect(edges(en).$1, closeTo(0, 1));
      expect(edges(ar).$1, closeTo(0, 1));
      // The Arabic full stop is at its paragraph's end, on the left.
      final arabic = plain(ar);
      expect(left(ar, arabic.length - 1), lessThan(left(ar, 0)));

      // A direction forced by the host also sets the side.
      await pumpBody(tester, '<p>Hi</p>', direction: CommentTextDirection.rtl);
      expect(edges(paragraphs(tester).single).$2, closeTo(600, 1));
    });
  });

  group('isolation in RTL paragraphs', () {
    testWidgets('a mention keeps its @ in front', (tester) async {
      final raw = await pumpRaw(tester, 'مرحبا @John كيف');
      // Without isolation the engine puts the @ after the name.
      expect(leftOf(raw, '@'), greaterThan(leftOf(raw, 'J')));

      await pumpBody(tester, '<p>مرحبا $mention كيف</p>');
      final p = paragraphs(tester).single;
      expect(p.textDirection, TextDirection.rtl);
      expect(leftOf(p, '@'), lessThan(leftOf(p, 'J')));
      expect(leftOf(p, 'J'), lessThan(leftOf(p, 'n')));
    });

    testWidgets('inline code keeps its punctuation in place', (tester) async {
      final raw = await pumpRaw(tester, 'استخدم --help هنا');
      // Without isolation the leading dashes jump behind the word.
      expect(leftOf(raw, '-'), greaterThan(leftOf(raw, 'h')));

      await pumpBody(
        tester,
        '<p>استخدم <code>--help</code> أو <code>f(x)</code> هنا</p>',
      );
      final p = paragraphs(tester).single;
      expect(leftOf(p, '-'), lessThan(leftOf(p, 'h')));
      final xs = [for (final c in 'f(x)'.split('')) leftOf(p, c)];
      expect(xs, orderedEquals([...xs]..sort()));
    });

    testWidgets('a plain LTR run keeps attached symbols', (tester) async {
      final raw = await pumpRaw(tester, 'أحب C++ كثيرا');
      expect(leftOf(raw, '+'), lessThan(leftOf(raw, 'C')));

      await pumpBody(tester, '<p>أحب C++ كثيرا</p>');
      final p = paragraphs(tester).single;
      expect(leftOf(p, 'C'), lessThan(leftOf(p, '+')));
    });

    testWidgets('sentence punctuation stays with the RTL sentence', (
      tester,
    ) async {
      await pumpBody(tester, '<p>أستخدم Flutter.</p>');
      final p = paragraphs(tester).single;
      // The full stop ends the Arabic sentence: the far left.
      expect(leftOf(p, '.'), lessThan(leftOf(p, 'F')));
    });

    testWidgets('an LTR phrase stays in order, digits and code included', (
      tester,
    ) async {
      await pumpBody(
        tester,
        '<p>جرّب Windows 11 الآن</p><p>استخدم git <code>push</code> now ثم</p>',
      );
      final [a, b] = paragraphs(tester);
      expect(leftOf(a, 'W'), lessThan(leftOf(a, '1')));
      expect(leftOf(b, 'g'), lessThan(leftOf(b, 'p')));
      expect(leftOf(b, 'p'), lessThan(leftOf(b, 'w')));
    });

    testWidgets('a link with a URL reads left to right', (tester) async {
      await pumpBody(
        tester,
        '<p>راجع <a href="https://example.com/a">example.com/a</a> هنا</p>',
      );
      final p = paragraphs(tester).single;
      expect(leftOf(p, 'e'), lessThan(leftOf(p, '/')));
    });
  });

  group('spoilers', () {
    TextSpan spanOf(RenderParagraph p, String text) {
      TextSpan? found;
      p.text.visitChildren((span) {
        if (span is TextSpan && (span.text?.contains(text) ?? false)) {
          found = span;
          return false;
        }
        return true;
      });
      return found!;
    }

    testWidgets('hidden until tapped, one spoiler at a time', (tester) async {
      await pumpBody(
        tester,
        '<p>a <mark>first secret</mark> b <mark>second</mark></p>',
      );
      final style = CommentBodyStyle.fromTheme(ThemeData());
      var p = paragraphs(tester).single;
      expect(spanOf(p, 'first').style?.color, style.spoilerColor);
      expect(spanOf(p, 'first').semanticsLabel, strings.spoilerHidden);
      expect(spanOf(p, 'second').style?.color, style.spoilerColor);

      await tapText(tester, p, 'first');
      p = paragraphs(tester).single;
      expect(spanOf(p, 'first').style?.color, isNot(style.spoilerColor));
      expect(spanOf(p, 'first').semanticsLabel, isNull);
      expect(spanOf(p, 'second').style?.color, style.spoilerColor);
    });

    testWidgets('a hidden spoiler is one piece with no formatting or link', (
      tester,
    ) async {
      final opened = <Uri>[];
      await pumpBody(
        tester,
        '<p><mark><strong>bold</strong> <a href="https://x.example">link</a></mark></p>',
        onOpenLink: opened.add,
      );
      final p = paragraphs(tester).single;
      final span = spanOf(p, 'bold');
      expect(span.text, contains('link'));
      expect(span.style?.fontWeight, isNull);

      await tapText(tester, p, 'link');
      expect(opened, isEmpty); // the tap revealed the spoiler
      await tapText(tester, paragraphs(tester).single, 'link');
      expect(opened, [Uri.parse('https://x.example')]);
    });

    testWidgets('revealed state survives a rebuild with the same body', (
      tester,
    ) async {
      const html = '<p><mark>secret</mark></p>';
      await pumpBody(tester, html);
      await tapText(tester, paragraphs(tester).single, 'secret');
      await pumpBody(tester, html); // a new, equal document
      expect(
        spanOfLabel(paragraphs(tester).single, strings.spoilerHidden),
        isNull,
      );
    });

    testWidgets('images fill the width up to 400 by 400, keeping their shape', (
      tester,
    ) async {
      Future<Size> fit(Size natural, {double width = 300}) async {
        await tester.pumpWidget(
          Center(
            child: SizedBox(
              width: width,
              child: Align(
                alignment: Alignment.topLeft,
                child: FitImage(
                  maxWidth: 400,
                  maxHeight: 400,
                  child: SizedBox.fromSize(size: natural),
                ),
              ),
            ),
          ),
        );
        return tester.getSize(find.byType(FitImage));
      }

      // Wide: the column's width.
      expect(await fit(const Size(1000, 500)), const Size(300, 150));
      // Small ones grow to the width too.
      expect(await fit(const Size(100, 50)), const Size(300, 150));
      // Never past 400 wide, however wide the column.
      expect(
        await fit(const Size(1000, 500), width: 700),
        const Size(400, 200),
      );
      // Tall: 400 high, narrower, not cropped.
      expect(await fit(const Size(500, 1000)), const Size(200, 400));
      expect(await fit(const Size(300, 300)), const Size(300, 300));
    });

    testWidgets(
      'the box takes the shape of the image once it loads, whatever the body said',
      (tester) async {
        final pixels = (await tester.runAsync(
          () => createTestImage(width: 40, height: 20),
        ))!;
        final provider = _LaterImage();
        await tester.pumpWidget(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              child: Align(
                alignment: Alignment.topLeft,
                child: FitImage(
                  maxWidth: 400,
                  maxHeight: 400,
                  child: Image(
                    image: provider,
                    fit: BoxFit.fill,
                    // A loading box from the body's width and height (4:1).
                    frameBuilder: (_, child, frame, sync) => frame == null
                        ? const SizedBox(width: 800, height: 200)
                        : child,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.getSize(find.byType(FitImage)), const Size(300, 75));
        provider.info.complete(ImageInfo(image: pixels));
        await tester.pump();
        await tester.pump();
        expect(tester.getSize(find.byType(FitImage)), const Size(300, 150));
      },
    );

    testWidgets('while loading, width and height in the body shape the box', (
      tester,
    ) async {
      var n = 0;
      Future<Size> loading(String attributes) async {
        // A new image each time: a failed one is cached and shows at once,
        // and a kept Image state remembers the failure.
        await tester.pumpWidget(const SizedBox());
        await pumpBody(
          tester,
          '<p><img src="https://i.example/${n++}.jpg" $attributes></p>',
        );
        return tester.getSize(find.byType(FitImage));
      }

      // Scaled to the 400 × 400 cap, like the image itself would be.
      expect(await loading('width="800" height="200"'), const Size(400, 100));
      expect(await loading('width="100" height="400"'), const Size(100, 400));
      expect(await loading('width="300" height="300"'), const Size(400, 400));
      // Anything else: the 4:3 box.
      for (final attributes in [
        '',
        'width="800"',
        'height="200"',
        'width="0" height="200"',
        'width="-800" height="200"',
        'width="800px" height="200"',
        'width="80.5" height="200"',
        'width="wide" height="200"',
      ]) {
        expect(
          await loading(attributes),
          const Size(400, 300),
          reason: attributes,
        );
      }
    });

    testWidgets('a thumbnail that cannot load keeps a 4:3 box at full width', (
      tester,
    ) async {
      await pumpBody(tester, '<p><img src="https://i.example/m.jpg"></p>');
      await tester.pumpAndSettle();
      // The test HTTP client fails every request: the placeholder shows.
      expect(tester.getSize(find.byType(FitImage)), const Size(400, 300));
    });

    testWidgets('an image that starts the body sits as low as text would', (
      tester,
    ) async {
      final style = const CommentsStyle.light().bodyStyle();
      expect(style.leadingImageOffset, closeTo(6.5, 0.01));
      double imageTop() =>
          tester.getTopLeft(find.byType(Image)).dy -
          tester.getTopLeft(find.byType(CommentBody)).dy;

      const img = '<img src="https://i.example/m.jpg">';
      await pumpBody(tester, '<p>$img</p>', style: style);
      expect(imageTop(), closeTo(6.5, 0.01));

      // Not after text, and not when "replying to" leads the body.
      await pumpBody(tester, '<p>text</p><p>$img</p>', style: style);
      expect(imageTop(), greaterThan(22));
      await pumpBody(
        tester,
        '<p>$img</p>',
        style: style,
        leading: const TextSpan(text: 'replying to @a'),
      );
      final line = tester.getSize(find.text('replying to @a')).height;
      expect(imageTop(), closeTo(line + style.paragraphSpacing, 0.01));
    });

    testWidgets('images in a spoiler stay hidden until it is revealed', (
      tester,
    ) async {
      await pumpBody(
        tester,
        '<p><mark>look <img src="https://i.example/m.jpg"></mark></p>',
      );
      expect(find.byType(Image), findsNothing);
      expect(find.bySemanticsLabel(strings.spoilerHidden), findsWidgets);

      await tester.tap(find.byType(CommentsIconView));
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(CommentsIconView), findsNothing);
    });
  });

  group('links', () {
    testWidgets('a tap goes to the host callback', (tester) async {
      final opened = <Uri>[];
      await pumpBody(
        tester,
        '<p>see <a href="https://example.com/x?q=1">this page</a></p>',
        onOpenLink: opened.add,
      );
      await tapText(tester, paragraphs(tester).single, 'page');
      expect(opened, [Uri.parse('https://example.com/x?q=1')]);
    });

    testWidgets('an unsafe link is plain text with nothing to tap', (
      tester,
    ) async {
      final opened = <Uri>[];
      await pumpBody(
        tester,
        '<p><a href="javascript:alert(1)">click me</a></p>',
        onOpenLink: opened.add,
      );
      final p = paragraphs(tester).single;
      var recognizers = 0;
      p.text.visitChildren((span) {
        if (span is TextSpan && span.recognizer != null) recognizers++;
        return true;
      });
      expect(recognizers, 0);
      await tapText(tester, p, 'click');
      expect(opened, isEmpty);
    });
  });

  group('images', () {
    testWidgets('a tap opens the viewer on the visible images', (tester) async {
      // Three full-width images, one under the other.
      tester.view.physicalSize = const Size(800, 1200) * 3;
      addTearDown(tester.view.reset);
      List<ImageInline>? images;
      int? index;
      await pumpBody(
        tester,
        '<p><a href="https://i.example/1.jpg"><img src="https://i.example/1m.jpg"></a>'
        '<mark><img src="https://i.example/2m.jpg"></mark>'
        '<img src="https://i.example/3m.jpg"></p>',
        onOpenImage: (_, i, n) {
          images = i;
          index = n;
        },
      );
      expect(find.byType(Image), findsNWidgets(2));
      await tester.tap(find.byType(Image).last);
      expect(images!.map((i) => i.src.path), ['/1m.jpg', '/3m.jpg']);
      expect(images!.first.original.path, '/1.jpg');
      expect(index, 1);
    });

    testWidgets(
      'the default handler pushes the viewer, in the body\'s strings',
      (tester) async {
        // An English app whose comments are given Arabic strings.
        await pumpBody(
          tester,
          '<p><img src="https://i.example/m.jpg"></p>',
          bodyStrings: ComntoStrings.forLanguage('ar'),
        );
        await tester.tap(find.byType(Image));
        await tester.pumpAndSettle();
        expect(find.byType(CommentImageViewer), findsOneWidget);
        expect(find.byTooltip('إغلاق'), findsOneWidget);
        expect(find.byTooltip('Close'), findsNothing);
      },
    );

    testWidgets('the image grows into the viewer and shrinks back', (
      tester,
    ) async {
      await pumpBody(tester, '<p><img src="https://i.example/m.jpg"></p>');
      final thumbnail = tester.getRect(find.byType(Image));
      final screen = Offset.zero & tester.view.physicalSize;
      // The image in flight: the comment's own, drawn whole.
      Rect inFlight() => tester.getRect(
        find.byWidgetPredicate((w) => w is Image && w.fit == BoxFit.contain),
      );
      bool between(Rect r) =>
          r.width > thumbnail.width && r.width < screen.width;

      await tester.tap(find.byType(Image));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(between(inFlight()), isTrue);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(between(inFlight()), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(CommentImageViewer), findsNothing);
      expect(tester.getRect(find.byType(Image)), thumbnail);
    });
  });

  testWidgets('blank lines, line breaks and code blocks render', (
    tester,
  ) async {
    await pumpBody(
      tester,
      '<p>a<br>b</p><p></p><p>c</p><pre><code>x\n  y</code></pre>',
    );
    final texts = paragraphs(tester).map(plain).toList();
    expect(texts, ['a\nb', ' ', 'c', 'x', '  y']);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
  });

  group('FitImage', () {
    Future<Size> fit(
      WidgetTester tester,
      Size natural, {
      double? minAspect,
    }) async {
      await tester.pumpWidget(
        Center(
          child: SizedBox(
            width: 300,
            child: Align(
              alignment: Alignment.topLeft,
              child: FitImage(
                maxWidth: 400,
                maxHeight: 270,
                minAspect: minAspect,
                child: SizedBox.fromSize(size: natural),
              ),
            ),
          ),
        ),
      );
      return tester.getSize(find.byType(FitImage));
    }

    testWidgets('keeps the shape, never crops without minAspect', (
      tester,
    ) async {
      expect(await fit(tester, const Size(100, 100)), const Size(270, 270));
      expect(await fit(tester, const Size(100, 2000)), const Size(13.5, 270));
    });

    testWidgets('narrower than minAspect: cut to it, faded', (tester) async {
      expect(
        await fit(tester, const Size(100, 2000), minAspect: 1 / 3),
        const Size(90, 270),
      );
      final box = tester.renderObject<RenderFitImage>(find.byType(FitImage));
      expect(box.cropped, isTrue);
      expect(
        await fit(tester, const Size(100, 250), minAspect: 1 / 3),
        const Size(108, 270),
      );
      expect(
        tester.renderObject<RenderFitImage>(find.byType(FitImage)).cropped,
        isFalse,
      );
    });
  });
}

TextSpan? spanOfLabel(RenderParagraph p, String label) {
  TextSpan? found;
  p.text.visitChildren((span) {
    if (span is TextSpan && span.semanticsLabel == label) {
      found = span;
      return false;
    }
    return true;
  });
  return found;
}

/// An image whose pixels arrive when the test says so.
class _LaterImage extends ImageProvider<_LaterImage> {
  final info = Completer<ImageInfo>();

  @override
  Future<_LaterImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_LaterImage key, ImageDecoderCallback _) =>
      OneFrameImageStreamCompleter(info.future);
}
