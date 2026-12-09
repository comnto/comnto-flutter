// Internal, not exported.
// ignore_for_file: public_member_api_docs

/// The server's realtime decision for a topic, from its first comment page:
/// open the socket with [ticket], or poll every [pollInterval]. The package
/// never decides this itself; the site's settings and the topic's activity do,
/// on the server.
class RealtimeDecision {
  const RealtimeDecision({
    required this.socket,
    required this.pollInterval,
    this.ticket,
    this.topicId,
  });

  /// Whether to open the socket (else poll).
  final bool socket;
  final Duration pollInterval;

  /// What the socket route requires. Short-lived: used right away.
  final String? ticket;

  /// The topic's id (uuid), which names its socket. Null for a topic that does
  /// not exist yet.
  final String? topicId;

  bool get canOpenSocket => socket && ticket != null && topicId != null;
}
