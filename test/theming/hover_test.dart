import 'package:comnto/src/data/client.dart';
import 'package:comnto/src/data/models.dart';
import 'package:comnto/src/editor/composer.dart';
import 'package:comnto/src/rendering/comment_body.dart';
import 'package:comnto/src/rendering/document.dart';
import 'package:comnto/src/state/composer_controller.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:comnto/src/theming/tokens.dart';
import 'package:comnto/src/widgets/comments_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

const _black = Color(0xFF000000);
const _white = Color(0xFFFFFFFF);

void main() {
  group('hover colours', () {
    test('primary and link hovers follow their colours, as on the web', () {
      const brand = Color(0xFF2563EB);
      const light = CommentsStyle.light(primary: brand, link: brand);
      expect(light.primaryHover, mixOklab(brand, _black, 88, 12));
      expect(light.linkHover, mixOklab(brand, _black, 88, 12));
      const dark = CommentsStyle.dark(primary: brand, link: brand);
      expect(dark.primaryHover, mixOklab(brand, _white, 85, 15));
      expect(dark.linkHover, mixOklab(brand, _white, 85, 15));
      // The host's primary, when it gives the link.
      final host = ThemeData(colorSchemeSeed: Colors.teal);
      expect(
        CommentsStyle.resolve(null, host).linkHover,
        mixOklab(host.colorScheme.primary, _black, 88, 12),
      );
    });

    test('success, danger and warning hovers are fixed, as on the web', () {
      const light = CommentsStyle.light(
        success: Color(0xFF000001),
        danger: Color(0xFF000002),
      );
      expect(light.successHover, const Color(0xFF15803D));
      expect(light.dangerHover, const Color(0xFFB91C1C));
      expect(light.warningHover, const Color(0xFFEA580C));
      const dark = CommentsStyle.dark();
      expect(dark.successHover, const Color(0xFF4ADE80));
      expect(dark.dangerHover, const Color(0xFFEF4444));
      expect(dark.warningHover, const Color(0xFFF59E0B));
    });

    test('every hover can be given', () {
      const given = CommentsStyle.light(
        primaryHover: Color(0xFF000001),
        linkHover: Color(0xFF000002),
        successHover: Color(0xFF000003),
        dangerHover: Color(0xFF000004),
        warningHover: Color(0xFF000005),
      );
      final s = CommentsStyle.resolve(given, ThemeData());
      expect(s.primaryHover, const Color(0xFF000001));
      expect(s.linkHover, const Color(0xFF000002));
      expect(s.successHover, const Color(0xFF000003));
      expect(s.dangerHover, const Color(0xFF000004));
      expect(s.warningHover, const Color(0xFF000005));
    });
  });

  Future<TestGesture> mouse(WidgetTester tester) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    return gesture;
  }

  testWidgets('the send pill takes primaryHover under a mouse', (tester) async {
    const style = CommentsStyle.light(
      primary: Color(0xFF111111),
      primaryHover: Color(0xFF222222),
    );
    final client = ComntoClient(
      siteSlug: 'demo',
      httpClient: MockClient((_) async => fail('no request expected')),
    );
    addTearDown(client.close);
    final c = ComposerController(
      client: client,
      topic: 't',
      settings: const SiteSettings(),
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentComposer(
            client: client,
            topic: 't',
            controller: c,
            settings: const SiteSettings(),
            style: style.composerStyle(),
          ),
        ),
      ),
    );
    c.editor.replaceText(
      0,
      0,
      'Hello',
      const TextSelection.collapsed(offset: 5),
    );
    await tester.pump();
    final send = find.byKey(const ValueKey('composer-send'));
    Color? fill() => tester
        .widget<Material>(
          find.descendant(of: send, matching: find.byType(Material)),
        )
        .color;

    expect(fill(), const Color(0xFF111111));
    final pointer = await mouse(tester);
    await pointer.moveTo(tester.getCenter(send));
    await tester.pump();
    expect(fill(), const Color(0xFF222222));
    await pointer.moveTo(Offset.zero);
    await tester.pump();
    expect(fill(), const Color(0xFF111111));
  });

  testWidgets('a link lights up whole under a mouse, then goes back', (
    tester,
  ) async {
    const style = CommentsStyle.light(
      link: Color(0xFF0000AA),
      linkHover: Color(0xFF0000FF),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 300,
              child: CommentBody(
                document: CommentDocument.parse(
                  '<p><a href="https://example.com">the <strong>docs</strong>'
                  '</a> and more</p>',
                ),
                strings: ComntoStrings.forLanguage('en'),
                style: style.bodyStyle(),
                onOpenLink: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    // Keyed by the span's text without the isolates links are wrapped in.
    Map<String, Color?> colours() {
      final out = <String, Color?>{};
      tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: find.byType(CommentBody),
              matching: find.byType(RichText),
            ),
          )
          .text
          .visitChildren((span) {
            if (span is TextSpan && span.text != null) {
              final text = span.text!.replaceAll(RegExp('[\u2066-\u2069]'), '');
              out[text] = span.style?.color;
            }
            return true;
          });
      return out;
    }

    expect(colours()['the '], const Color(0xFF0000AA));
    final pointer = await mouse(tester);
    await pointer.moveTo(
      tester.getTopLeft(find.byType(CommentBody)) + const Offset(4, 8),
    );
    await tester.pump();
    expect(colours()['the '], const Color(0xFF0000FF));
    expect(colours()['docs'], const Color(0xFF0000FF));
    expect(colours()[' and more'], isNot(const Color(0xFF0000FF)));

    await pointer.moveTo(const Offset(500, 500));
    await tester.pump();
    expect(colours()['the '], const Color(0xFF0000AA));
    expect(colours()['docs'], const Color(0xFF0000AA));
  });
}
