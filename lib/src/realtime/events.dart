// Internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:convert';

import '../data/mapping.dart' show commentFrom;
import '../data/models.dart';
import '../generated/models.dart' as api;

/// What the topic's socket says happened. Every comment in an event is as an
/// anonymous reader sees it: its own vote is never the reader's.
sealed class RealtimeEvent {
  const RealtimeEvent();

  /// The event in [frame], or null for anything else ('pong', an event of
  /// another topic, a type this version does not know, a malformed frame).
  static RealtimeEvent? parse(String frame, String topicId) {
    Object? json;
    try {
      json = jsonDecode(frame);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?> || json['topic_id'] != topicId) {
      return null;
    }
    final id = json['comment_id'];
    if (id is! String) return null;
    final payload = json['payload'];
    try {
      return switch (json['type']) {
        'comment_created' || 'reply_added'
            when payload is Map<String, Object?> =>
          CommentAdded(commentFrom(api.Comment.fromJson(payload))),
        'comment_edited' when payload is Map<String, Object?> => CommentEdited(
          commentFrom(api.Comment.fromJson(payload)),
        ),
        'comment_deleted' => CommentDeleted(id),
        'vote_added' || 'vote_removed' when payload is Map<String, Object?> =>
          _votes(id, payload),
        _ => null,
      };
    } on Object {
      // A payload this version cannot read is skipped; the next refresh
      // brings the comment anyway.
      return null;
    }
  }

  static RealtimeEvent? _votes(String id, Map<String, Object?> payload) {
    final votes = payload['votes'] is Map<String, Object?>
        ? payload['votes']! as Map<String, Object?>
        : payload;
    final up = votes['upvotes_count'];
    final down = votes['downvotes_count'];
    if (up is! num || down is! num) return null;
    return VotesChanged(id, up.toInt(), down.toInt());
  }
}

/// A new comment, or a reply when [Comment.parentId] is set.
final class CommentAdded extends RealtimeEvent {
  const CommentAdded(this.comment);
  final Comment comment;
}

/// A comment's new body.
final class CommentEdited extends RealtimeEvent {
  const CommentEdited(this.comment);
  final Comment comment;
}

final class CommentDeleted extends RealtimeEvent {
  const CommentDeleted(this.id);
  final String id;
}

/// A comment's shared like and dislike counts.
final class VotesChanged extends RealtimeEvent {
  const VotesChanged(this.id, this.upvotes, this.downvotes);
  final String id;
  final int upvotes;
  final int downvotes;
}
