// Internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:math';

import 'decision.dart';
import 'events.dart';
import 'socket.dart';

/// What a refresh of the first page brought: the server's new decision, and
/// whether anything on the page changed.
typedef RealtimeRefresh = ({RealtimeDecision decision, bool changed});

/// Keeps a topic's comments live while its list is open, the way the server
/// decides: on the topic's socket, or by reading the first page again on the
/// server's interval.
///
/// The socket is the server's to end. Whatever ends it (the room's periodic
/// re-check, a refusal, a lost network, no answer to a ping), the next step is
/// the same: read the first page again soon. That read catches up on what was
/// missed and brings a fresh decision, which either reopens the socket with a
/// new ticket or keeps polling.
///
/// While the app is in the background ([pause]) nothing is open; [resume]
/// reads the first page at once.
class LiveUpdates {
  LiveUpdates({
    required this.refresh,
    required this.onEvent,
    required this.socketUrl,
    RealtimeSocketConnector? connect,
    Random? random,
  }) : _connect = connect ?? connectRealtimeSocket,
       _random = random ?? Random();

  /// Reads the first page again and merges it; null when it failed.
  final Future<RealtimeRefresh?> Function() refresh;

  final void Function(RealtimeEvent event) onEvent;

  /// The socket address for a decision that opens one.
  final Uri Function(RealtimeDecision decision) socketUrl;

  final RealtimeSocketConnector _connect;
  final Random _random;

  static const pingEvery = Duration(seconds: 20);
  static const pongWithin = Duration(seconds: 10);

  /// The quickest polls get, however busy the page.
  static const minPoll = Duration(seconds: 10);

  /// How much a quiet page slows polling down: up to this many intervals.
  static const maxPollFactor = 6;

  RealtimeDecision? _decision;
  RealtimeSocket? _socket;
  StreamSubscription<String>? _frames;
  bool _connecting = false;
  Timer? _pollTimer;
  Timer? _pingTimer;
  Timer? _pongTimer;
  Duration? _pollEvery;
  int _failures = 0;
  bool _refreshing = false;
  bool _paused = false;
  bool _disposed = false;

  /// Whether the topic's socket is open (for tests and debugging).
  bool get socketOpen => _socket != null;

  /// Starts from the decision of the page just loaded.
  void start(RealtimeDecision? decision) {
    if (_disposed || decision == null) return;
    _decision = decision;
    _pollEvery = decision.pollInterval;
    _apply();
  }

  /// The app went to the background: close everything.
  void pause() {
    if (_disposed || _paused) return;
    _paused = true;
    _closeSocket();
    _pollTimer?.cancel();
  }

  /// Back in the foreground: catch up now.
  void resume() {
    if (_disposed || !_paused) return;
    _paused = false;
    if (_decision != null) _schedulePoll(Duration.zero);
  }

  void dispose() {
    _disposed = true;
    _closeSocket();
    _pollTimer?.cancel();
  }

  void _apply() {
    final decision = _decision;
    if (_disposed || _paused || decision == null) return;
    _pollTimer?.cancel();
    if (decision.canOpenSocket) {
      if (_socket == null && !_connecting) unawaited(_open(decision));
      return;
    }
    _closeSocket();
    _schedulePoll(_pollEvery ?? decision.pollInterval);
  }

  Future<void> _open(RealtimeDecision decision) async {
    _connecting = true;
    RealtimeSocket socket;
    try {
      socket = await _connect(socketUrl(decision));
    } on Object {
      _connecting = false;
      _lost();
      return;
    }
    _connecting = false;
    if (_disposed || _paused) {
      socket.close();
      return;
    }
    _socket = socket;
    _frames = socket.messages.listen(
      (frame) => _frame(frame, decision.topicId!),
      onDone: () {
        if (identical(_socket, socket)) {
          _closeSocket();
          _lost();
        }
      },
    );
    _pingTimer = Timer.periodic(pingEvery, (_) {
      socket.send('ping');
      _pongTimer ??= Timer(pongWithin, () {
        // No frame since the ping: the connection is gone without a close.
        if (identical(_socket, socket)) {
          _closeSocket();
          _lost();
        }
      });
    });
  }

  void _frame(String frame, String topicId) {
    _pongTimer?.cancel();
    _pongTimer = null;
    final event = RealtimeEvent.parse(frame, topicId);
    if (event != null) onEvent(event);
  }

  void _closeSocket() {
    _pingTimer?.cancel();
    _pongTimer?.cancel();
    _pingTimer = null;
    _pongTimer = null;
    unawaited(_frames?.cancel());
    _frames = null;
    final socket = _socket;
    _socket = null;
    socket?.close();
  }

  /// The socket ended on its own: ask the first page again in 1 to 6
  /// seconds, spread so a room's readers do not all come back at once.
  void _lost() {
    if (_disposed || _paused) return;
    _schedulePoll(Duration(milliseconds: 1000 + _random.nextInt(5000)));
  }

  void _schedulePoll(Duration after) {
    _pollTimer?.cancel();
    _pollTimer = Timer(after, _poll);
  }

  Future<void> _poll() async {
    if (_disposed || _paused || _refreshing) return;
    _refreshing = true;
    final result = await refresh();
    _refreshing = false;
    if (_disposed || _paused) return;
    final base = _decision?.pollInterval ?? minPoll;
    if (result == null) {
      // Offline or failing: try again sooner than the interval, backing off.
      _failures++;
      final wait = Duration(seconds: min(5 << min(_failures - 1, 6), 300));
      _schedulePoll(wait < base ? wait : base);
      return;
    }
    _failures = 0;
    final decision = result.decision;
    final changedBase = decision.pollInterval != base;
    _decision = decision;
    final current = changedBase
        ? decision.pollInterval
        : (_pollEvery ?? decision.pollInterval);
    _pollEvery = result.changed
        ? _clamp(decision.pollInterval ~/ 2, decision.pollInterval)
        : _clamp(current * 2, decision.pollInterval);
    _apply();
  }

  Duration _clamp(Duration value, Duration base) {
    final most = base * maxPollFactor;
    if (value < minPoll) return minPoll;
    if (value > most) return most;
    return value;
  }
}
