// A user's profile and comment history; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';

import '../data/client.dart';
import '../data/errors.dart';
import '../data/models.dart';
import '../rendering/body_parser.dart';
import '../rendering/document.dart';

const profilePageSize = 20;

/// One row of a user's history, its body parsed once.
class ProfileRow {
  ProfileRow(this.item)
    : document = item.comment.isDeleted || item.comment.bodyHtml == null
          ? null
          : parseCommentBody(item.comment.bodyHtml!);

  final ProfileComment item;

  /// Null when the comment is no longer available.
  final CommentDocument? document;
}

/// The profile sheet's data: the user and their comments, page by page.
class UserProfileList extends ChangeNotifier {
  UserProfileList({required this.client, required this.userId});

  final ComntoClient client;
  final String userId;

  /// Null until a first page has arrived.
  UserProfile? profile;
  final List<ProfileRow> rows = [];
  bool hasMore = false;
  bool loading = false;
  ComntoException? error;

  String? _cursor;
  bool _disposed = false;

  bool get loaded => profile != null;

  /// Loads the next page, or the first one (again, after a failure).
  Future<void> load() async {
    if (loading || (loaded && !hasMore)) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final page = await client.loadUserProfile(
        userId,
        cursor: _cursor,
        limit: profilePageSize,
      );
      if (_disposed) return;
      profile = page.user;
      final known = {for (final r in rows) r.item.comment.id};
      rows.addAll(
        page.comments
            .where((c) => !known.contains(c.comment.id))
            .map(ProfileRow.new),
      );
      _cursor = page.nextCursor;
      hasMore = page.hasMore && page.nextCursor != null;
    } on ComntoException catch (e) {
      if (_disposed) return;
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
