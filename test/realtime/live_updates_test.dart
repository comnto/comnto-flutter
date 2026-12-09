import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:comnto/src/realtime/decision.dart';
import 'package:comnto/src/realtime/events.dart';
import 'package:comnto/src/realtime/live_updates.dart';
import 'package:comnto/src/realtime/socket.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSocket implements RealtimeSocket {
  final _frames = StreamController<String>();
  final sent = <String>[];
  bool closed = false;

  @override
  Stream<String> get messages => _frames.stream;

  @override
  void send(String text) => sent.add(text);

  @override
  void close() {
    closed = true;
    unawaited(_frames.close());
  }

  void receive(String frame) => _frames.add(frame);

  /// The server closes it (the room's re-check, say).
  void drop() => unawaited(_frames.close());
}

const socketDecision = RealtimeDecision(
  socket: true,
  pollInterval: Duration(seconds: 150),
  ticket: 'ticket',
  topicId: 'topic-uuid',
);
const pollDecision = RealtimeDecision(
  socket: false,
  pollInterval: Duration(seconds: 150),
  topicId: 'topic-uuid',
);

void main() {
  late List<FakeSocket> sockets;
  late List<Uri> connected;
  late List<RealtimeEvent> events;
  late int refreshes;
  late RealtimeRefresh? Function() answer;
  bool refuse = false;

  LiveUpdates make() {
    sockets = [];
    connected = [];
    events = [];
    refreshes = 0;
    refuse = false;
    answer = () => (decision: pollDecision, changed: false);
    return LiveUpdates(
      refresh: () async {
        refreshes++;
        return answer();
      },
      onEvent: events.add,
      socketUrl: (d) =>
          Uri.parse('wss://api.test/app/v1/ws/${d.topicId}?ticket=${d.ticket}'),
      connect: (url) async {
        connected.add(url);
        if (refuse) throw StateError('refused');
        final socket = FakeSocket();
        sockets.add(socket);
        return socket;
      },
      random: Random(1),
    );
  }

  test('opens the socket with the ticket and relays its events', () {
    fakeAsync((time) {
      final live = make()..start(socketDecision);
      time.flushMicrotasks();

      expect(connected.single.queryParameters['ticket'], 'ticket');
      sockets.single.receive(
        jsonEncode({
          'type': 'comment_deleted',
          'topic_id': 'topic-uuid',
          'comment_id': 'c1',
          'payload': {'deleted_at': '2026-12-09T10:00:00.000Z'},
        }),
      );
      sockets.single.receive('pong');
      time.flushMicrotasks();

      expect(events.single, isA<CommentDeleted>());
      expect(refreshes, 0);
      live.dispose();
      expect(sockets.single.closed, isTrue);
    });
  });

  test(
    'a socket the server ends is followed by a quick refresh and its decision',
    () {
      fakeAsync((time) {
        final live = make()..start(socketDecision);
        time.flushMicrotasks();
        answer = () => (decision: socketDecision, changed: true);

        sockets.single.drop();
        time.elapse(const Duration(seconds: 6));

        expect(refreshes, 1);
        expect(connected, hasLength(2), reason: 'live again with a new ticket');

        answer = () => (decision: pollDecision, changed: false);
        sockets.last.drop();
        time.elapse(const Duration(seconds: 6));
        expect(refreshes, 2);
        expect(live.socketOpen, isFalse);

        // Polling now, on the server's interval.
        time.elapse(const Duration(seconds: 140));
        expect(refreshes, 2);
        time.elapse(const Duration(seconds: 20));
        expect(refreshes, 3);
        live.dispose();
      });
    },
  );

  test('a refused socket falls back to a refresh', () {
    fakeAsync((time) {
      final live = make();
      refuse = true;
      live.start(socketDecision);
      time.elapse(const Duration(seconds: 6));

      expect(refreshes, 1);
      live.dispose();
    });
  });

  test('pings every 20 s and gives up on a socket that does not answer', () {
    fakeAsync((time) {
      final live = make()..start(socketDecision);
      time.flushMicrotasks();

      time.elapse(const Duration(seconds: 20));
      expect(sockets.single.sent, ['ping']);
      sockets.single.receive('pong');
      time.elapse(const Duration(seconds: 20));
      expect(sockets.single.closed, isFalse);

      time.elapse(const Duration(seconds: 10));
      expect(sockets.single.closed, isTrue);
      time.elapse(const Duration(seconds: 6));
      expect(refreshes, 1);
      live.dispose();
    });
  });

  test('closes everything in the background and catches up on return', () {
    fakeAsync((time) {
      final live = make()..start(socketDecision);
      time.flushMicrotasks();
      answer = () => (decision: socketDecision, changed: false);

      live.pause();
      expect(sockets.single.closed, isTrue);
      time.elapse(const Duration(minutes: 10));
      expect(refreshes, 0);

      live.resume();
      time.flushMicrotasks();
      time.elapse(Duration.zero);
      expect(refreshes, 1);
      expect(connected, hasLength(2));
      live.dispose();
    });
  });

  test(
    'polls faster after a change, slower while quiet, sooner after a failure',
    () {
      fakeAsync((time) {
        final live = make()..start(pollDecision);

        answer = () => (decision: pollDecision, changed: true);
        time.elapse(const Duration(seconds: 150));
        expect(refreshes, 1);
        time.elapse(const Duration(seconds: 75));
        expect(refreshes, 2, reason: 'half the interval after a change');

        answer = () => (decision: pollDecision, changed: false);
        time.elapse(const Duration(seconds: 75));
        expect(refreshes, 3);
        time.elapse(const Duration(seconds: 149));
        expect(refreshes, 3, reason: 'doubled while quiet');
        time.elapse(const Duration(seconds: 1));
        expect(refreshes, 4);

        answer = () => null;
        time.elapse(const Duration(seconds: 300));
        expect(refreshes, 5);
        time.elapse(const Duration(seconds: 5));
        expect(refreshes, 6, reason: 'a failed refresh retries in 5 s');
        live.dispose();
      });
    },
  );

  test('reads only events of its own topic, of known types', () {
    final edited = RealtimeEvent.parse(
      jsonEncode({
        'type': 'vote_added',
        'topic_id': 'topic-uuid',
        'comment_id': 'c1',
        'payload': {'upvotes_count': 3, 'downvotes_count': 1},
      }),
      'topic-uuid',
    );
    expect(edited, isA<VotesChanged>().having((e) => e.upvotes, 'up', 3));
    expect(
      RealtimeEvent.parse(
        jsonEncode({
          'type': 'comment_deleted',
          'topic_id': 'other',
          'comment_id': 'c1',
        }),
        'topic-uuid',
      ),
      isNull,
    );
    expect(
      RealtimeEvent.parse(
        jsonEncode({
          'type': 'something_new',
          'topic_id': 'topic-uuid',
          'comment_id': 'c1',
        }),
        'topic-uuid',
      ),
      isNull,
    );
    expect(RealtimeEvent.parse('pong', 'topic-uuid'), isNull);
  });
}
