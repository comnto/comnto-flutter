// Internal, not exported.
// ignore_for_file: public_member_api_docs

import 'socket_io.dart' if (dart.library.js_interop) 'socket_web.dart' as impl;

/// A text WebSocket: `dart:io` on Android and iOS, the browser's on Flutter
/// web, so no dependency is needed for either.
abstract class RealtimeSocket {
  /// Text frames from the server. Ends when the socket closes, whoever closed it.
  Stream<String> get messages;

  void send(String text);

  /// Closes the socket. [messages] then ends.
  void close();
}

typedef RealtimeSocketConnector = Future<RealtimeSocket> Function(Uri url);

/// Opens [url]; throws when the server refuses or cannot be reached.
Future<RealtimeSocket> connectRealtimeSocket(Uri url) => impl.connect(url);
