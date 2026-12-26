// Internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:io';

import 'socket.dart';

Future<RealtimeSocket> connect(Uri url) async =>
    _IoSocket(await WebSocket.connect(url.toString()));

class _IoSocket implements RealtimeSocket {
  _IoSocket(this._socket);

  final WebSocket _socket;

  @override
  Stream<String> get messages =>
      _socket.where((m) => m is String).cast<String>();

  @override
  void send(String text) {
    if (_socket.readyState == WebSocket.open) _socket.add(text);
  }

  @override
  void close() => unawaited(_socket.close());
}
