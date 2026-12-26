import 'package:comnto/comnto.dart';
import 'package:flutter/foundation.dart';
import 'package:comnto/src/summary/count_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../data/fixtures.dart';

final _now = DateTime.utc(2026, 12, 1, 12);

Map<String, Object?> _previewJson(
  String id, {
  String excerpt = 'Nice post',
  bool hasSpoiler = false,
  bool imagesOnly = false,
  String? imageUrl,
}) => {
  'uuid': id,
  'author': {'type': 'member', 'name': 'Sam', 'avatar_small_url': null},
  'created_at': _now.subtract(const Duration(hours: 3)).toIso8601String(),
  'votes': {'upvotes_count': 4, 'downvotes_count': 0},
  'replies_count': 2,
  'excerpt': excerpt,
  'has_spoiler': hasSpoiler,
  'image_url': imageUrl,
  'images_only': imagesOnly,
};

/// A client whose summary endpoint answers [counts] (topic → count) and
/// [previews] for single-topic requests; every request's topics are logged.
({ComntoClient client, List<List<String>> asked}) _site({
  Map<String, int> counts = const {},
  Map<String, int> roots = const {},
  List<Map<String, Object?>> previews = const [],
  Future<http.Response> Function()? answer,
}) {
  final asked = <List<String>>[];
  final client = ComntoClient(
    siteSlug: 'demo',
    tokenStore: MemoryTokenStore(),
    httpClient: MockClient((request) async {
      final topics = request.url.queryParametersAll['topic'] ?? const [];
      asked.add(topics);
      if (answer != null) return answer();
      final withPreviews = request.url.queryParameters['previews'] != null;
      return json(200, {
        'success': true,
        'data': [
          for (final t in topics)
            {
              'identifier': t,
              'comments_count': counts[t] ?? 0,
              'root_comments_count': roots[t] ?? 0,
              if (withPreviews) 'previews': previews,
            },
        ],
      });
    }),
  );
  return (client: client, asked: asked);
}

Widget _app(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('en'), Locale('fr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(body: child),
);

void main() {
  group('count loader', () {
    test('counts asked together go out in batches of 50', () async {
      final asked = <List<String>>[];
      final loader = CommentCountLoader((topics) async {
        asked.add(topics);
        return [
          for (final t in topics)
            TopicSummary(identifier: t, commentsCount: t.length),
        ];
      });

      final topics = [for (var i = 0; i < 120; i++) 'page-$i'];
      final counts = await Future.wait(topics.map(loader.count));

      expect(asked.map((a) => a.length), [50, 50, 20]);
      expect(counts, [for (final t in topics) t.length]);
    });

    test('a count is kept for a minute, then loaded again', () async {
      var now = _now;
      var calls = 0;
      final loader = CommentCountLoader((topics) async {
        calls++;
        return [TopicSummary(identifier: topics.single, commentsCount: 7)];
      }, now: () => now);

      expect(await loader.count('a'), 7);
      expect(loader.cached('a'), 7);
      now = now.add(const Duration(seconds: 59));
      expect(await loader.count('a'), 7);
      expect(calls, 1);

      now = now.add(const Duration(seconds: 1));
      expect(loader.cached('a'), isNull);
      await loader.count('a');
      expect(calls, 2);
    });

    test('a failed batch fails its counts and is not kept', () async {
      var fail = true;
      final loader = CommentCountLoader((topics) async {
        if (fail) throw StateError('offline');
        return [TopicSummary(identifier: topics.single, commentsCount: 3)];
      });

      await expectLater(loader.count('a'), throwsStateError);
      fail = false;
      expect(await loader.count('a'), 3);
    });
  });

  group('ComntoCommentCount', () {
    testWidgets('a list of counts loads in one request', (tester) async {
      final site = _site(counts: {'p1': 3, 'p2': 1500, 'p3': 0});
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              for (final t in ['p1', 'p2', 'p3'])
                ComntoCommentCount(client: site.client, topic: t),
              ComntoCommentCount(
                client: site.client,
                topic: 'p1',
                look: CommentCountLook.text,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(site.asked, [
        ['p1', 'p2', 'p3'],
      ]);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('1.5K'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('3 comments'), findsOneWidget);
    });

    testWidgets('the text look follows the app language', (tester) async {
      final site = _site(counts: {'p1': 2});
      await tester.pumpWidget(
        _app(
          ComntoCommentCount(
            client: site.client,
            topic: 'p1',
            look: CommentCountLook.text,
          ),
          locale: const Locale('fr'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 commentaires'), findsOneWidget);
    });

    testWidgets('tapping calls onTap', (tester) async {
      final site = _site(counts: {'p1': 5});
      var taps = 0;
      await tester.pumpWidget(
        _app(
          ComntoCommentCount(
            client: site.client,
            topic: 'p1',
            onTap: () => taps++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('5'));
      expect(taps, 1);
    });
  });

  group('ComntoTopicTeaser', () {
    testWidgets('shows the count and the previews, and fills the count cache', (
      tester,
    ) async {
      final site = _site(
        counts: {'p1': 12},
        previews: [
          _previewJson(
            'c1',
            excerpt: 'Before [spoiler] after',
            hasSpoiler: true,
          ),
          _previewJson('c2', excerpt: '', imagesOnly: true),
        ],
      );
      CommentPreview? opened;
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              ComntoTopicTeaser(
                client: site.client,
                topic: 'p1',
                now: () => _now,
                onOpenComment: (p) => opened = p,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Comments (12)'), findsOneWidget);
      expect(find.text('Sam'), findsNWidgets(2));
      expect(find.text('3h ago'), findsNWidgets(2));
      expect(find.textContaining('Before'), findsOneWidget);
      expect(find.text('Spoiler'), findsOneWidget);
      expect(find.text('Image'), findsOneWidget);
      expect(site.asked.single, ['p1']);
      expect(CommentCountLoader.of(site.client).cached('p1'), 12);

      await tester.tap(find.textContaining('Before'));
      expect(opened?.id, 'c1');
      expect(opened?.author, isA<MemberAuthor>());
    });

    testWidgets('"View all comments" shows only when top-level comments '
        'are left out', (tester) async {
      Future<void> show(int roots) async {
        final site = _site(
          // Replies make the count larger than the top-level comments.
          counts: {'p1': 9},
          roots: {'p1': roots},
          previews: [_previewJson('c1'), _previewJson('c2')],
        );
        var taps = 0;
        await tester.pumpWidget(
          _app(
            ComntoTopicTeaser(
              key: UniqueKey(),
              client: site.client,
              topic: 'p1',
              onTap: () => taps++,
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (roots > 2) {
          await tester.tap(find.text('View all comments'));
          expect(taps, 1);
        }
      }

      await show(2);
      expect(find.text('View all comments'), findsNothing);

      await show(5);
      expect(find.text('View all comments'), findsOneWidget);
    });

    testWidgets('a page without comments invites the first one', (
      tester,
    ) async {
      final site = _site();
      await tester.pumpWidget(
        _app(ComntoTopicTeaser(client: site.client, topic: 'p1')),
      );
      await tester.pumpAndSettle();

      expect(find.text('No comments yet'), findsOneWidget);
      expect(find.text('Be the first to share your thoughts'), findsOneWidget);
    });

    testWidgets('a failure offers Retry, which loads again', (tester) async {
      var fail = true;
      final site = _site(
        answer: () async => fail
            ? json(500, {'success': false, 'message': 'boom'})
            : json(200, {
                'success': true,
                'data': [
                  {
                    'identifier': 'p1',
                    'comments_count': 4,
                    'root_comments_count': 0,
                    'previews': <Object?>[],
                  },
                ],
              }),
      );
      await tester.pumpWidget(
        _app(ComntoTopicTeaser(client: site.client, topic: 'p1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Failed to load comments.'), findsOneWidget);

      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Comments (4)'), findsOneWidget);
    });

    testWidgets('frame: false draws the content alone, in the host\'s '
        'images and text roles', (tester) async {
      final site = _site(
        counts: {'p1': 3},
        previews: [_previewJson('c1', imageUrl: 'https://i.example/1.jpg')],
      );
      final asked = <String>[];
      await tester.pumpWidget(
        _app(
          ComntoTopicTeaser(
            client: site.client,
            topic: 'p1',
            now: () => _now,
            frame: false,
            imageProvider: (url) {
              asked.add(url);
              return MemoryImage(_gif);
            },
            style: const CommentsStyle.light(
              titleTextStyle: TextStyle(fontWeight: FontWeight.w700),
              nameTextStyle: TextStyle(fontWeight: FontWeight.w500),
              countTextStyle: TextStyle(fontSize: 11),
              excerptTextStyle: TextStyle(height: 1.8),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(asked, ['https://i.example/1.jpg']);
      final card = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(ComntoTopicTeaser),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(card.type, MaterialType.transparency);
      expect(card.shape, isNull);

      // The style a piece of text is drawn in, all its spans merged.
      TextStyle styleOf(String text) {
        final rich = tester.widget<RichText>(
          find.byWidgetPredicate(
            (w) => w is RichText && w.text.toPlainText().contains(text),
          ),
        );
        TextStyle? found;
        void walk(InlineSpan span, TextStyle style) {
          final merged = style.merge(span.style);
          if (span is TextSpan) {
            if (span.text == text) found = merged;
            for (final child in span.children ?? const <InlineSpan>[]) {
              walk(child, merged);
            }
          }
        }

        walk(rich.text, const TextStyle());
        return found!;
      }

      expect(styleOf('Comments').fontWeight, FontWeight.w700);
      expect(styleOf(' (3)').fontSize, 11);
      expect(styleOf('Sam').fontWeight, FontWeight.w500);
      expect(styleOf('Nice post').height, 1.8);
    });
  });
}

/// A 1×1 transparent GIF.
final _gif = Uint8List.fromList(const [
  0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00, 0x80, 0x00, //
  0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0x21, 0xF9, 0x04, 0x01, 0x00, //
  0x00, 0x00, 0x00, 0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, //
  0x00, 0x02, 0x02, 0x44, 0x01, 0x00, 0x3B, //
]);
