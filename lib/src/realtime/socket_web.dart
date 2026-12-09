// Internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'socket.dart';

Future<RealtimeSocket> connect(Uri url) {
  final socket = web.WebSocket(url.toString());
  final opened = Completer<RealtimeSocket>();
  final messages = StreamController<String>();
  socket.onopen = ((web.Event _) {
    if (!opened.isCompleted) opened.complete(_WebSocket(socket, messages));
  }).toJS;
  socket.onmessage = ((web.MessageEvent event) {
    final data = event.data;
    if (data.isA<JSString>()) messages.add((data as JSString).toDart);
  }).toJS;
  socket.onclose = ((web.CloseEvent _) {
    if (!opened.isCompleted) {
      opened.completeError(StateError('websocket refused'));
    }
    unawaited(messages.close());
  }).toJS;
  return opened.future;
}

class _WebSocket implements RealtimeSocket {
  _WebSocket(this._socket, this._messages);

  final web.WebSocket _socket;
  final StreamController<String> _messages;

  @override
  Stream<String> get messages => _messages.stream;

  @override
  void send(String text) {
    if (_socket.readyState == web.WebSocket.OPEN) _socket.send(text.toJS);
  }

  @override
  void close() => _socket.close();
}
