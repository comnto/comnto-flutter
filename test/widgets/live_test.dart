// Comments that arrive live: what the list does with each event, the
// "new comments" button, and catching up from a fresh first page.
import 'dart:convert';

import 'package:comnto/src/realtime/decision.dart';
import 'package:comnto/src/realtime/events.dart';
import 'package:comnto/src/realtime/live_updates.dart';
import 'package:comnto/src/state/comments_controller.dart';
import 'package:comnto/src/widgets/comments_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/fixtures.dart';
import 'fake_server.dart';

final now = DateTime.utc(2026, 11, 6, 12);

/// Records what the controller asks of its live updates; the test plays the
/// socket by calling [onEvent] and the polling by calling [refresh].
class RecordingLive extends LiveUpdates {
  RecordingLive({
    required super.refresh,
    required super.onEvent,
    required super.socketUrl,
  });

  final started = <RealtimeDecision?>[];
  bool disposed = false;

  @override
  void start(RealtimeDecision? decision) => started.add(decision);

  @override
  void dispose() => disposed = true;
}

FakeComment comment(String id, {Duration age = const Duration(hours: 1)}) =>
    FakeComment(id, 'Lee', '<p>Comment $id</p>', age: age);

RealtimeEvent event(String type, String id, Map<String, Object?>? payload) =>
    RealtimeEvent.parse(
      jsonEncode({
        'type': type,
        'topic_id': 'topic-uuid',
        'comment_id': id,
        'payload': payload,
      }),
      'topic-uuid',
    )!;

void main() {
  late RecordingLive live;

  Future<(FakeServer, CommentsController)> show(
    WidgetTester tester,
    List<FakeComment> roots, {
    String sorting = 'latest',
    bool signedIn = false,
    Size size = const Size(440, 900),
    bool disposeAfter = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer(roots, now: now, defaultSorting: sorting)
      ..realtime = {
        'mode': 'websocket',
        'poll_interval_ms': 150000,
        'ticket': 'tk',
      };
    final client = server.client(
      tokens: signedIn ? MemoryTokenStore.of('token') : null,
    );
    final controller = CommentsController(client: client, topic: 't')
      ..liveUpdatesFactory =
          ({required refresh, required onEvent, required socketUrl}) =>
              live = RecordingLive(
                refresh: refresh,
                onEvent: onEvent,
                socketUrl: socketUrl,
              );
    if (disposeAfter) addTearDown(controller.dispose);
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComntoComments(
            client: client,
            topic: 't',
            controller: controller,
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (server, controller);
  }

  void send(RealtimeEvent e) => live.onEvent(e);

  testWidgets('starts from the decision of the first page, socket and ticket', (
    tester,
  ) async {
    await show(tester, [comment('a')]);

    final decision = live.started.single!;
    expect(decision.socket, isTrue);
    expect(decision.ticket, 'tk');
    expect(decision.topicId, 'topic-uuid');
    expect(
      live.socketUrl(decision).toString(),
      'wss://api.comnto.com/app/v1/ws/topic-uuid?site=demo&ticket=tk',
    );
  });

  testWidgets(
    'newest first: a new comment waits behind the button once scrolled, and the button shows it',
    (tester) async {
      final roots = [for (var i = 0; i < 12; i++) comment('c$i')];
      final (_, controller) = await show(tester, roots);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();

      send(
        event(
          'comment_created',
          'n1',
          comment('n1', age: Duration.zero).json(now),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.roots.first.id, 'c0', reason: 'the list does not move');
      expect(controller.newComments.value, 1);
      expect(controller.total, 13);
      final button = find.text('1 new comment');
      expect(button, findsWidgets);

      await tester.tap(button.first);
      await tester.pumpAndSettle();

      expect(controller.roots.first.id, 'n1');
      expect(controller.newComments.value, 0);
      expect(find.text('Comment n1'), findsOneWidget);
    },
  );

  testWidgets('newest first, at the top: a new comment shows at once', (
    tester,
  ) async {
    final (_, controller) = await show(tester, [comment('a')]);

    send(
      event(
        'comment_created',
        'n1',
        comment('n1', age: Duration.zero).json(now),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.roots.first.id, 'n1');
    expect(controller.newComments.value, 0);
  });

  testWidgets('most liked first: a new comment only counts', (tester) async {
    final (_, controller) = await show(tester, [
      comment('a'),
    ], sorting: 'popular');

    send(event('comment_created', 'n1', comment('n1').json(now)));
    await tester.pumpAndSettle();

    expect(controller.roots.map((r) => r.id), ['a']);
    expect(controller.newComments.value, 0);
    expect(controller.total, 2);
  });

  testWidgets('the reader’s own comment is left to the post’s response', (
    tester,
  ) async {
    final (_, controller) = await show(tester, [comment('a')], signedIn: true);
    await tester.pumpAndSettle();

    final mine = FakeComment(
      'm1',
      'Sam',
      '<p>Mine</p>',
      age: Duration.zero,
      authorId: 'u1',
    );
    send(event('comment_created', 'm1', mine.json(now)));
    await tester.pumpAndSettle();

    expect(controller.roots.map((r) => r.id), ['a']);
    expect(controller.total, 1);
  });

  testWidgets('a reply joins an open thread, and counts on a closed one', (
    tester,
  ) async {
    final open = FakeComment(
      'a',
      'Lee',
      '<p>A</p>',
      age: const Duration(hours: 2),
      replies: [comment('r1')],
    );
    final closed = comment('b', age: const Duration(hours: 3));
    final (_, controller) = await show(tester, [open, closed]);
    final a = controller.roots.first;
    await controller.loadReplies(a);

    send(
      event(
        'reply_added',
        'r2',
        comment('r2', age: Duration.zero).json(now, parent: 'a'),
      ),
    );
    send(
      event(
        'reply_added',
        'r3',
        comment('r3', age: Duration.zero).json(now, parent: 'b'),
      ),
    );
    await tester.pumpAndSettle();

    expect(a.replies.map((r) => r.id), ['r2', 'r1']);
    expect(a.repliesCount, 2);
    final b = controller.roots[1];
    expect(b.replies, isEmpty);
    expect(b.repliesCount, 1);
  });

  testWidgets(
    'edits, deletes and like counts land in place; the reader’s vote stays',
    (tester) async {
      final liked = FakeComment(
        'a',
        'Lee',
        '<p>Before</p>',
        age: const Duration(hours: 1),
        up: 2,
        vote: 1,
      );
      final (_, controller) = await show(tester, [
        liked,
        comment('b'),
      ], signedIn: true);
      final a = controller.roots.first;

      final edited = FakeComment(
        'a',
        'Lee',
        '<p>After</p>',
        age: const Duration(hours: 1),
      )..edited = true;
      send(event('comment_edited', 'a', edited.json(now)));
      send(
        event('vote_added', 'a', {'upvotes_count': 5, 'downvotes_count': 1}),
      );
      send(
        event('comment_deleted', 'b', {
          'deleted_at': '2026-11-06T12:00:00.000Z',
        }),
      );
      await tester.pumpAndSettle();

      expect(find.text('After'), findsOneWidget);
      expect(a.comment.isEdited, isTrue);
      expect(a.votes.upvotes, 5);
      expect(a.votes.downvotes, 1);
      expect(a.votes.userVote, isNotNull, reason: 'the broadcast is anonymous');
      expect(controller.roots[1].comment.isDeleted, isTrue);
    },
  );

  testWidgets('a refresh catches up: new ones wait, counts and bodies update', (
    tester,
  ) async {
    final roots = [for (var i = 0; i < 12; i++) comment('c$i')];
    final (server, controller) = await show(tester, roots);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    server.roots.insert(0, comment('n1', age: Duration.zero));
    server.roots[1].up = 7;
    server.realtime = {'mode': 'polling', 'poll_interval_ms': 60000};
    final result = await tester.runAsync(live.refresh);
    await tester.pumpAndSettle();

    expect(result!.changed, isTrue);
    expect(result.decision.socket, isFalse);
    expect(result.decision.pollInterval, const Duration(minutes: 1));
    expect(controller.newComments.value, 1);
    expect(controller.roots.first.votes.upvotes, 7);
  });

  testWidgets('lets go of the live updates with the list', (tester) async {
    final (_, controller) = await show(tester, [
      comment('a'),
    ], disposeAfter: false);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();

    expect(live.disposed, isTrue);
  });
}
