import 'package:comnto/comnto.dart';
import 'package:comnto/src/state/comments_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

final now = DateTime.utc(2026, 11, 4, 12);

const _a = '00000000-0000-4000-8000-00000000000a';
const _b = '00000000-0000-4000-8000-00000000000b';
const _c = '00000000-0000-4000-8000-00000000000c';

FakeComment c(String id, {List<FakeComment> replies = const []}) => FakeComment(
  id,
  'Name $id',
  '<p>Body $id</p>',
  age: const Duration(hours: 1),
  replies: replies,
);

/// Thirty comments; the second-level reply [_c] sits under the last one.
List<FakeComment> _topic() => [
  for (var i = 0; i < 29; i++) c('c$i'),
  c(
    _a,
    replies: [
      c('a1'),
      c(_b, replies: [c(_c), c('b2')]),
      c('a3'),
    ],
  ),
];

void main() {
  group('controller', () {
    testWidgets('a reply opens with its chain open', (tester) async {
      {
        final server = FakeServer(_topic(), now: now);
        final controller = CommentsController(
          client: server.client(),
          topic: 't',
          initialCommentId: _c,
        );
        await controller.load();

        expect(server.requests.single, contains('preload=$_c'));
        final a = controller.roots.first;
        expect(a.id, _a);
        expect(a.expanded, isTrue);
        expect(a.replies.map((n) => n.id), [_b]);
        expect(a.unloadedReplies, 2);
        expect(a.repliesHasMore, isTrue);
        final b = a.replies.single;
        expect(b.expanded, isTrue);
        expect(b.replies.single.id, _c);
        expect(b.replies.single.depth, 2);
        expect(controller.openedOn.value, _c);

        // The rest of a thread loads without repeating the chain.
        await controller.loadReplies(a);
        expect(a.replies.map((n) => n.id), [_b, 'a1', 'a3']);

        // Nor does the top-level comment come again on its own page.
        await controller.loadMore();
        expect(controller.roots.where((n) => n.id == _a), hasLength(1));

        await tester.pump(const Duration(seconds: 5));
        expect(controller.openedOn.value, isNull);
        controller.dispose();
      }
    });

    test('only the first load asks for it, as in the web widget', () async {
      final server = FakeServer(_topic(), now: now);
      final controller = CommentsController(
        client: server.client(),
        topic: 't',
        initialCommentId: _a,
      );
      await controller.load();
      expect(controller.roots.first.id, _a);
      expect(controller.roots.first.expanded, isFalse);

      await controller.setSort(CommentSort.latest);
      await controller.load();
      expect(server.requests.skip(1), everyElement(isNot(contains('preload'))));
      controller.dispose();
    });

    test('a failed first load asks for it again on retry', () async {
      final server = FakeServer(_topic(), now: now);
      final controller = CommentsController(
        client: server.client(),
        topic: 't',
        initialCommentId: _a,
      );
      server.override = (_) async => server.error_(500, 'internal_error');
      await controller.load();
      expect(controller.status, CommentsStatus.error);
      server.override = null;
      await controller.load();
      expect(server.requests, everyElement(contains('preload=$_a')));
      expect(controller.openedOn.value, _a);
      controller.dispose();
    });

    test('a missing comment opens the list as usual', () async {
      final server = FakeServer(_topic(), now: now);
      final controller = CommentsController(
        client: server.client(),
        topic: 't',
        initialCommentId: '00000000-0000-4000-8000-0000000000ff',
      );
      await controller.load();
      expect(controller.status, CommentsStatus.ready);
      expect(controller.roots.first.id, 'c0');
      expect(controller.openedOn.value, isNull);
      controller.dispose();
    });

    test('an id the server would refuse is never sent', () async {
      final server = FakeServer(_topic(), now: now);
      final controller = CommentsController(
        client: server.client(),
        topic: 't',
        initialCommentId: 'not-a-comment',
      );
      await controller.load();
      expect(controller.status, CommentsStatus.ready);
      expect(server.requests.single, isNot(contains('preload')));
      controller.dispose();
    });
  });

  testWidgets('the list opens on the comment, scrolled to it, unmarked', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer(_topic(), now: now);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              // The host's page above the comments.
              const SliverToBoxAdapter(child: SizedBox(height: 600)),
              SliverComntoComments(
                client: server.client(),
                topic: 't',
                now: () => now,
                initialCommentId: _c,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final body = find.text('Body $_c');
    expect(body, findsOneWidget);
    final rect = tester.getRect(body);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(500));

    expect(
      find.descendant(
        of: find.byType(SliverComntoComments),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
  });
}
