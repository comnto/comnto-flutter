// The people who voted one way on a comment; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';

import '../data/client.dart';
import '../data/errors.dart';
import '../data/models.dart';

const votersPageSize = 20;

/// One tab of the voters sheet: its voters so far, page by page.
class VotersList extends ChangeNotifier {
  VotersList({
    required this.client,
    required this.commentId,
    required this.vote,
    required this.count,
  }) : hasMore = count > 0,
       // As in the web widget: no votes, nothing to ask for.
       loaded = count <= 0;

  final ComntoClient client;
  final String commentId;
  final Vote vote;

  /// The comment's count of these votes. Guests are counted but not listed.
  final int count;

  final List<CommentVoter> voters = [];
  bool hasMore;

  /// Whether a first page has arrived.
  bool loaded;
  bool loading = false;
  ComntoException? error;

  String? _cursor;
  bool _disposed = false;

  /// Loads the next page, or the first one.
  Future<void> load() async {
    if (loading || !hasMore) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final page = await client.listVoters(
        commentId,
        vote,
        cursor: _cursor,
        limit: votersPageSize,
      );
      if (_disposed) return;
      voters.addAll(page.voters);
      _cursor = page.nextCursor;
      hasMore = page.hasMore && page.nextCursor != null;
      loaded = true;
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
