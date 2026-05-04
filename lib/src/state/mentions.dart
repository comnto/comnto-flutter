// Who can be @mentioned in a topic, for the composer's picker; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/client.dart';

/// A user the picker offers.
@immutable
final class MentionCandidate {
  const MentionCandidate({
    required this.id,
    required this.label,
    this.username,
    this.avatarUrl,
  });

  final String id;

  /// Their name, else their username: what the mention shows after `@`.
  final String label;

  /// Their username, if they have one.
  final String? username;

  /// Their small avatar, if they have one.
  final String? avatarUrl;

  @override
  bool operator ==(Object other) =>
      other is MentionCandidate &&
      other.id == id &&
      other.label == label &&
      other.username == username &&
      other.avatarUrl == avatarUrl;

  @override
  int get hashCode => Object.hash(id, label, username, avatarUrl);

  @override
  String toString() => '@$label($id)';
}

final _directories = Expando<Map<String, MentionDirectory>>();

/// The one directory of [topic] on [client], shared by all its composers and
/// its list. Each holder calls [releaseMentionDirectory] when done; the
/// directory (up to 1000 users) is forgotten when nothing holds it.
MentionDirectory retainMentionDirectory(ComntoClient client, String topic) {
  final directory = (_directories[client] ??= {})[topic] ??= MentionDirectory(
    load: () => clientTopicUsers(client, topic),
  );
  directory._holds++;
  return directory;
}

/// Lets go of a directory from [retainMentionDirectory].
void releaseMentionDirectory(
  ComntoClient client,
  String topic,
  MentionDirectory directory,
) {
  if (--directory._holds > 0) return;
  final topics = _directories[client];
  if (topics != null && topics[topic] == directory) topics.remove(topic);
}

/// The topic's users, as the web widget gathers them: the topic's participants
/// from the server (loaded once, when a composer first takes focus), then the
/// members whose comments are on screen.
class MentionDirectory extends ChangeNotifier {
  MentionDirectory({required this.load});

  final Future<List<TopicUser>> Function() load;

  var _holds = 0;

  /// The members whose comments the list has loaded; set by the list.
  Iterable<MentionCandidate> Function()? authors;

  List<MentionCandidate> _users = const [];
  Future<bool>? _inFlight;
  bool _loaded = false;
  bool _failed = false;
  bool _retried = false;

  /// On a composer's first focus. A failure is not retried here.
  Future<bool> ensureLoaded() {
    if (_loaded) return Future.value(true);
    if (_inFlight case final request?) return request;
    if (_failed) return Future.value(false);
    return _start();
  }

  /// On `@`: one more try after a failed load, and only one, so a server that
  /// is down is not asked again on every `@`.
  Future<bool> ensureForMention() {
    if (_loaded) return Future.value(true);
    if (_inFlight case final request?) return request;
    if (_failed) {
      if (_retried) return Future.value(false);
      _retried = true;
    }
    return _start();
  }

  Future<bool> _start() {
    final request = () async {
      try {
        final users = await load();
        _users = [
          for (final u in users)
            MentionCandidate(
              id: u.id,
              label: u.label,
              username: u.username,
              avatarUrl: u.avatarUrl,
            ),
        ];
        _loaded = true;
        _failed = false;
        notifyListeners();
        return true;
      } on Object catch (e) {
        if (kDebugMode) debugPrint('Comnto: mention users not loaded ($e).');
        _failed = true;
        return false;
      } finally {
        _inFlight = null;
      }
    }();
    _inFlight = request;
    return request;
  }

  /// Every user whose label or username starts with [query], ignoring case;
  /// everyone when [query] is empty. The server's users first, then the
  /// authors on screen, each once. Only members: a candidate without an id
  /// (a guest) is never offered.
  List<MentionCandidate> search(String query) {
    final q = query.toLowerCase();
    final seen = <String>{};
    final out = <MentionCandidate>[];
    for (final user in [..._users, ...?authors?.call()]) {
      if (user.id.isEmpty || user.label.isEmpty || !seen.add(user.id)) {
        continue;
      }
      if (q.isEmpty ||
          user.label.toLowerCase().startsWith(q) ||
          (user.username?.toLowerCase().startsWith(q) ?? false)) {
        out.add(user);
      }
    }
    return out;
  }
}
