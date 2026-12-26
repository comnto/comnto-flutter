// State of the ready-made comment list; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState;

import '../auth/callbacks.dart';
import '../data/client.dart';
import '../data/errors.dart';
import '../data/mapping.dart' show topicCountsReplies;
import '../data/models.dart';
import '../realtime/decision.dart';
import '../realtime/events.dart';
import '../realtime/live_updates.dart';
import '../rendering/body_parser.dart';
import '../rendering/document.dart';
import '../widgets/share_link.dart';
import 'composer_controller.dart';
import 'mentions.dart';
import 'sign_in_flow.dart';

/// Top-level comments per page, and replies per page.
const commentsPageSize = 20;
const repliesPageSize = 20;

/// Most comments the API returns in one page.
const maxPageSize = 100;

/// Deepest reply level that gets its own indent. The server allows at most 5
/// (`max_reply_depth` on the plus and pro plans); anything deeper is kept at
/// this level and names who it replies to.
const maxIndentDepth = 5;

enum CommentsStatus { loading, ready, error }

/// Why a vote, reply or report was refused, kept on the comment for a short
/// while so the UI can say so under it.
class ActionFailure {
  const ActionFailure(this.kind, this.error);

  final ActionKind kind;
  final ComntoException error;
}

enum ActionKind { vote, reply, report, delete }

/// What the ⋯ menu put on the clipboard.
enum CopiedFromComment { link, text }

/// One comment and the state of its replies. The tree mirrors the server's:
/// [replies] are this comment's direct replies, loaded page by page.
class CommentNode extends ChangeNotifier {
  CommentNode(this.comment, {this.parent})
    : depth = parent == null ? 0 : parent.depth + 1,
      author = comment.author,
      votes = comment.votes,
      repliesCount = comment.repliesCount,
      document = comment.isDeleted || comment.bodyHtml == null
          ? null
          : parseCommentBody(comment.bodyHtml!);

  /// The comment as last known: replaced when it is edited or deleted here.
  Comment comment;
  final CommentNode? parent;

  /// Who wrote it, kept up to date when the signed-in user edits their profile.
  CommentAuthor author;

  /// 0 for a top-level comment.
  final int depth;

  /// The body, parsed once per version. Null for a deleted comment.
  CommentDocument? document;

  /// A delete under way.
  bool deleting = false;

  void _replace(Comment next) {
    comment = next;
    document = next.isDeleted || next.bodyHtml == null
        ? null
        : parseCommentBody(next.bodyHtml!);
    _changed();
  }

  CommentVotes votes;
  int repliesCount;

  final List<CommentNode> replies = [];
  String? _repliesCursor;
  bool _repliesLoaded = false;
  bool repliesHasMore = false;
  bool repliesLoading = false;
  ComntoException? repliesError;

  /// Whether the replies are shown. Threads start collapsed, as in the web
  /// widget: replies are fetched only when asked for.
  bool expanded = false;

  bool _voting = false;
  ActionFailure? failure;
  Timer? _failureTimer;

  String get id => comment.id;

  /// The level the comment is drawn at.
  int get indentDepth => depth > maxIndentDepth ? maxIndentDepth : depth;

  /// Replies the server has that are not loaded yet.
  int get unloadedReplies {
    final rest = repliesCount - replies.length;
    return rest < 0 ? 0 : rest;
  }

  bool get _disposed => _isDisposed;
  bool _isDisposed = false;

  /// What was just copied; says so under the comment for a moment, as the web
  /// widget does for a link.
  CopiedFromComment? copied;
  Timer? _copiedTimer;

  void showCopied(CopiedFromComment what) {
    _copiedTimer?.cancel();
    copied = what;
    _changed();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      copied = null;
      _changed();
    });
  }

  /// Told when anything in this comment's replies changes, at any depth.
  final subtree = _Signal();

  void _changed() {
    if (!_disposed) notifyListeners();
    parent?._descendantChanged();
  }

  void _descendantChanged() {
    if (!_disposed) subtree.fire();
    parent?._descendantChanged();
  }

  void _fail(ActionKind kind, ComntoException error) {
    _failureTimer?.cancel();
    failure = ActionFailure(kind, error);
    _failureTimer = Timer(const Duration(seconds: 6), () {
      failure = null;
      _changed();
    });
  }

  void clearFailure() {
    _failureTimer?.cancel();
    failure = null;
    _changed();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _failureTimer?.cancel();
    _copiedTimer?.cancel();
    for (final reply in replies) {
      reply.dispose();
    }
    subtree.dispose();
    super.dispose();
  }
}

/// A node for [comment] with the replies that came with it (the chain down to
/// a preloaded comment), shown open.
CommentNode _nodeWithReplies(Comment comment, [CommentNode? parent]) {
  final node = CommentNode(comment, parent: parent);
  if (comment.replies.isNotEmpty) {
    node.replies.addAll(comment.replies.map((r) => _nodeWithReplies(r, node)));
    node.expanded = true;
    if (node.repliesCount < node.replies.length) {
      node.repliesCount = node.replies.length;
    }
    // The others were never fetched; "View N more" fetches them.
    node.repliesHasMore = node.repliesCount > node.replies.length;
  }
  return node;
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Opens the list's composer in a sheet: a reply to [replyTo], else a new
/// comment, with [onPosted] after a new comment is posted. Returns false when
/// the composer belongs inline instead.
typedef ComposerSheetOpener =
    bool Function({CommentNode? replyTo, ValueChanged<Comment>? onPosted});

/// Loads a topic's comments and carries out what the reader does with
/// them: sort, page, open threads, vote, report.
class CommentsController extends ChangeNotifier {
  CommentsController({
    required this.client,
    required this.topic,
    String? initialCommentId,
  }) : _preload =
           initialCommentId != null && _uuid.hasMatch(initialCommentId.trim())
           ? initialCommentId.trim().toLowerCase()
           : null {
    clientIdentity(client).addListener(_identityChanged);
    client.currentUser.addListener(_ownProfileChanged);
    _mentions.authors = _mentionableAuthors;
  }

  late final MentionDirectory _mentions = retainMentionDirectory(client, topic);

  /// The members whose comments are loaded, for the mention picker, as the
  /// web widget adds each comment's author.
  Iterable<MentionCandidate> _mentionableAuthors() sync* {
    Iterable<MentionCandidate> walk(List<CommentNode> nodes) sync* {
      for (final node in nodes) {
        final author = node.author;
        if (!node.comment.isDeleted &&
            author is MemberAuthor &&
            author.id != null) {
          final label = [
            author.name,
            author.username,
          ].firstWhere((n) => n != null && n.isNotEmpty, orElse: () => null);
          if (label != null) {
            yield MentionCandidate(
              id: author.id!,
              label: label,
              username: author.username,
              avatarUrl: author.smallAvatarUrl,
            );
          }
        }
        yield* walk(node.replies);
      }
    }

    yield* walk(roots);
  }

  final ComntoClient client;
  final String topic;

  CommentsStatus status = CommentsStatus.loading;
  ComntoException? error;

  final List<CommentNode> roots = [];

  /// Top-level comments that arrived live while reading newest first, held
  /// back so the list does not move under the reader: the "N new comments"
  /// button shows them ([showNewComments]).
  final newComments = ValueNotifier<int>(0);
  final _pendingRoots = <Comment>[];

  LiveUpdates? _live;
  AppLifecycleListener? _lifecycle;

  /// Makes the live updates; tests replace it to drive them.
  @visibleForTesting
  LiveUpdates Function({
    required Future<RealtimeRefresh?> Function() refresh,
    required void Function(RealtimeEvent event) onEvent,
    required Uri Function(RealtimeDecision decision) socketUrl,
  })
  liveUpdatesFactory = LiveUpdates.new;

  /// The topic's public comment count, from the first page.
  int? total;

  /// Whether [total] is known to count replies. When the topic's counters
  /// can't tell, a reply leaves it alone, as in the web widget.
  bool _totalCountsReplies = false;

  /// The order shown. Null until the first page says what the site's
  /// default is.
  CommentSort? sort;

  String? _cursor;
  bool hasMore = false;
  bool loadingMore = false;
  ComntoException? loadMoreError;

  /// Whether [loadMoreError] is from a reload that kept the list on screen
  /// (after a sign-in, say): the list is the old one, and retrying reloads.
  bool reloadFailed = false;

  bool topicClosed = false;

  /// The comment to open the list on, until the first page loads. As in the
  /// web widget it goes only with the first load (and its retries): a new
  /// sort or a reload after that shows the list as it is. Anything that is not
  /// a comment id is never sent, since the server would refuse the whole page.
  String? _preload;

  /// The comment the list was opened on, for a few seconds: long enough to
  /// scroll it into view, not so long that a thread opened later scrolls back.
  final openedOn = ValueNotifier<String?>(null);
  Timer? _openedTimer;

  /// The comment the reader chose to reply to; the reply composer shows
  /// under it.
  final replyTarget = ValueNotifier<CommentNode?>(null);

  /// Whether the composer above the list (or pinned under it) is open.
  final topComposerOpen = ValueNotifier<bool>(false);

  /// The reply under [replyTarget] shows as one row with its draft.
  final replyCollapsed = ValueNotifier<bool>(false);

  ComposerController? _topDraft;
  final _replyDrafts = <String, ComposerController>{};
  final _editDrafts = <String, ComposerController>{};

  /// Comments posted from this list since its last first-page load: a reload
  /// that keeps the reader's place may not bring them back in its one page.
  final _posted = <Comment>[];

  /// Opens the composer in a sheet, for a reply or a new comment, and
  /// returns true; false leaves it inline (set by the comments widget, which
  /// knows the screen).
  ComposerSheetOpener? openComposerSheet;

  /// The composer is pinned under the list (set by the comments widget):
  /// replies and new comments both open there, in place, never in a sheet
  /// or under the comment answered.
  bool composerPinned = false;

  /// The composer is pinned under the list and opens in a sheet when tapped
  /// (set by the comments widget): new comments and replies both open in the
  /// composer sheet, on every screen.
  bool composerInSheet = false;

  /// How a guest is asked to sign in (set by the comments widget, which
  /// knows the site's sign-in setting and has a context). Null leaves it to
  /// the client's own flow and the host's `onSignInRequired`.
  SignInPrompt? signInPrompt;

  bool _viewCounted = false;
  bool _loadingUser = false;
  int _generation = 0;
  bool _disposed = false;

  /// [clientIdentity] of the last first-page request; null before the first.
  int? _requestedAs;
  bool _requesting = false;

  /// A reload that keeps the list on screen until the new page arrives.
  bool _reloading = false;

  /// Actions under way that may sign the user in.
  int _holds = 0;

  SiteSettings? get settings => client.siteSettings;

  /// Loads the first page (again), first checking that an SSO user is still
  /// signed in to the host app.
  Future<void> load() => _loadFirstPage(checkHostUser: true);

  /// Reloads as the new user, keeping the reader's place: the list stays until
  /// the new page arrives, as many comments as were loaded (up to the API's
  /// limit, in one request), and the open threads open again.
  Future<void> _reload() =>
      _loadFirstPage(keepPlace: status == CommentsStatus.ready);

  Future<void> _loadFirstPage({
    bool keepPlace = false,
    bool checkHostUser = false,
  }) async {
    final generation = ++_generation;
    final open = keepPlace ? _openThreads(roots) : const <String>{};
    final target = keepPlace ? replyTarget.value?.id : null;
    final shown = keepPlace ? roots.length : 0;
    _reloading = keepPlace;
    if (!keepPlace) {
      status = CommentsStatus.loading;
      error = null;
    }
    loadMoreError = null;
    reloadFailed = false;
    loadingMore = false;
    _notify();
    try {
      // First, so that SSO on demand and a host's sign-out happen before the
      // request: one load, as the user, never a load and then another.
      if (checkHostUser) await clientCheckHostUser(client);
      if (generation != _generation || _disposed) return;
      await clientSessionReady(client);
      if (generation != _generation || _disposed) return;
      _requestedAs = clientIdentity(client).value;
      _requesting = true;
      final page = await client.listComments(
        topic,
        sort: sort,
        limit: shown.clamp(commentsPageSize, maxPageSize),
        // Counts a page view, so once per controller.
        includeSite: !_viewCounted,
        preload: _preload,
      );
      if (generation != _generation || _disposed) return;
      _viewCounted = true;
      _clearRoots();
      roots.addAll(page.comments.map(_nodeWithReplies));
      if (_preload case final id?) {
        _preload = null;
        // A comment that is gone or not the reader's to see opens the list
        // as usual, without a word, as in the web widget.
        if (_findDeep(roots, id) != null) _openOn(id);
      }
      if (keepPlace) {
        _posted
            .where((c) => _findDeep(roots, c.id) == null)
            .forEach(_placeRoot);
      } else {
        _posted.clear();
      }
      // In the same frame as the old node leaving, so a reply composer stays.
      replyTarget.value = _findById(roots, target);
      total = page.total ?? page.topic?.commentsCount ?? total;
      if (page.topic case final topic?) {
        _totalCountsReplies = topicCountsReplies[topic] ?? false;
      }
      topicClosed = page.topic?.isClosed ?? false;
      sort ??= _known(settings?.defaultSort);
      _cursor = page.nextCursor;
      hasMore = page.hasMore && page.nextCursor != null;
      status = CommentsStatus.ready;
      _pendingRoots.clear();
      newComments.value = 0;
      _startLive();
      unawaited(_loadUserOfRestoredSession());
      unawaited(_reopenThreads(roots, open, target, generation));
    } on ComntoException catch (e) {
      if (generation != _generation || _disposed) return;
      if (keepPlace) {
        // The comments on screen stay; the failure shows under them.
        loadMoreError = e;
        reloadFailed = true;
      } else {
        error = e;
        status = CommentsStatus.error;
      }
    } finally {
      if (generation == _generation) {
        _requesting = false;
        _reloading = false;
      }
    }
    _notify();
  }

  void _openOn(String id) {
    _openedTimer?.cancel();
    openedOn.value = id;
    _openedTimer = Timer(
      const Duration(seconds: 5),
      () => openedOn.value = null,
    );
  }

  /// Reloads when the list was asked for as someone else.
  void _identityChanged() {
    final requestedAs = _requestedAs;
    final identity = clientIdentity(client).value;
    // Before the first request, the request itself picks up the new identity.
    if (requestedAs == null || requestedAs == identity || _disposed) return;
    if (_holds > 0) return;
    if (_requesting && clientIdentityRenewed(client)) {
      // The request under way hit the expired session and retries as the new
      // identity by itself.
      _requestedAs = identity;
      return;
    }
    unawaited(_reload());
  }

  /// Shows the signed-in user's new name and avatar on their comments, without
  /// a reload. Comments loaded later carry them anyway.
  void _ownProfileChanged() {
    final user = client.currentUser.value;
    if (user?.id == null) return;
    void update(List<CommentNode> nodes) {
      for (final node in nodes) {
        final author = node.author;
        if (author is MemberAuthor && author.id == user!.id) {
          node.author = MemberAuthor(
            id: author.id,
            name: user.name,
            username: user.username,
            isModerator: author.isModerator,
            smallAvatarUrl: user.smallAvatarUrl,
            mediumAvatarUrl: user.mediumAvatarUrl,
          );
          node._changed();
        }
        update(node.replies);
      }
    }

    update(roots);
  }

  /// Keeps a reload back until [action] is over: it would race an action that
  /// is retried after a sign-in and lose its result.
  Future<T> _holdingReload<T>(Future<T> Function() action) async {
    _holds++;
    try {
      return await action();
    } finally {
      _holds--;
      if (_holds == 0) _identityChanged();
    }
  }

  static Set<String> _openThreads(List<CommentNode> nodes) => {
    for (final node in nodes)
      if (node.expanded) ...{node.id, ..._openThreads(node.replies)},
  };

  static CommentNode? _findById(List<CommentNode> nodes, String? id) {
    if (id == null) return null;
    for (final node in nodes) {
      if (node.id == id) return node;
    }
    return null;
  }

  Future<void> _reopenThreads(
    List<CommentNode> nodes,
    Set<String> open,
    String? target,
    int generation,
  ) async {
    for (final node in nodes) {
      if (!open.contains(node.id)) continue;
      node.expanded = true;
      node._changed();
      if (node.repliesCount > 0) await loadReplies(node);
      if (generation != _generation || _disposed) return;
      replyTarget.value ??= _findById(node.replies, target);
      await _reopenThreads(node.replies, open, target, generation);
      if (generation != _generation || _disposed) return;
    }
  }

  /// A session restored from the store starts without a user; the header and
  /// the "own comment" check need one. Every sign-in brings its own.
  Future<void> _loadUserOfRestoredSession() async {
    if (_loadingUser ||
        !clientHasSession(client) ||
        client.currentUser.value != null) {
      return;
    }
    _loadingUser = true;
    try {
      await client.loadCurrentUser();
    } on ComntoException {
      // The list works without it; the next load tries again.
    }
    _loadingUser = false;
    _notify();
  }

  static CommentSort _known(CommentSort? sort) =>
      sort == null || sort == CommentSort.unknown ? CommentSort.popular : sort;

  /// Shows the comments in [order], from the first page.
  Future<void> setSort(CommentSort order) async {
    if (order == sort && status != CommentsStatus.error) return;
    sort = order;
    await _loadFirstPage();
  }

  Future<void> loadMore() async {
    if (reloadFailed) return _reload();
    final cursor = _cursor;
    if (!hasMore || loadingMore || cursor == null) return;
    if (status != CommentsStatus.ready || _reloading) return;
    final generation = _generation;
    loadingMore = true;
    loadMoreError = null;
    _notify();
    try {
      final page = await client.listComments(
        topic,
        sort: sort,
        cursor: cursor,
        limit: commentsPageSize,
      );
      if (generation != _generation || _disposed) return;
      final known = {for (final r in roots) r.id};
      roots.addAll(
        page.comments.where((c) => !known.contains(c.id)).map(CommentNode.new),
      );
      _cursor = page.nextCursor;
      hasMore = page.hasMore && page.nextCursor != null;
    } on ComntoException catch (e) {
      if (generation != _generation || _disposed) return;
      loadMoreError = e;
    }
    loadingMore = false;
    _notify();
  }

  /// Opens or closes [node]'s replies, loading the first page when needed.
  Future<void> toggleReplies(CommentNode node) async {
    if (node.expanded) {
      collapse(node);
      return;
    }
    node.expanded = true;
    node._changed();
    if (!node._repliesLoaded && node.repliesCount > 0) {
      await loadReplies(node);
    }
  }

  void collapse(CommentNode node) {
    if (!node.expanded) return;
    node.expanded = false;
    if (replyTarget.value case final target?) {
      for (CommentNode? n = target.parent; n != null; n = n.parent) {
        if (n == node) {
          replyTarget.value = null;
          break;
        }
      }
    }
    node._changed();
  }

  /// Loads the next page of [node]'s replies.
  Future<void> loadReplies(CommentNode node) async {
    if (node.repliesLoading) return;
    if (node._repliesLoaded && !node.repliesHasMore) return;
    final generation = _generation;
    node.repliesLoading = true;
    node.repliesError = null;
    node._changed();
    try {
      final page = await client.listReplies(
        node.id,
        sort: sort,
        cursor: node._repliesCursor,
        limit: repliesPageSize,
      );
      if (generation != _generation || node._disposed) return;
      final known = {for (final r in node.replies) r.id};
      node.replies.addAll(
        page.comments
            .where((c) => !known.contains(c.id))
            .map((c) => CommentNode(c, parent: node)),
      );
      node._repliesLoaded = true;
      node._repliesCursor = page.nextCursor;
      node.repliesHasMore = page.hasMore && page.nextCursor != null;
      // The count may have moved since the parent was loaded.
      if (!node.repliesHasMore) {
        node.repliesCount = node.replies.length;
      } else if (node.repliesCount < node.replies.length) {
        node.repliesCount = node.replies.length;
      }
    } on ComntoException catch (e) {
      if (generation != _generation || node._disposed) return;
      node.repliesError = e;
    }
    node.repliesLoading = false;
    node._changed();
  }

  /// Votes [vote] on [node], or takes the vote back when it is already the
  /// user's. The counts change at once and roll back if the server refuses.
  /// A guest goes through the client's sign-in flow first.
  Future<void> vote(CommentNode node, Vote vote) async {
    if (node._voting || node.comment.isDeleted) return;
    node._voting = true;
    final before = node.votes;
    final clearing = before.userVote == vote;
    // A guest is asked to sign in first; showing the vote behind the
    // sign-in screen would only take it back if they cancel.
    final optimistic = clientHasSession(client);
    if (optimistic) {
      node.votes = _applied(before, clearing ? null : vote);
      node.clearFailure();
    }
    try {
      final after = await _withSignIn(
        vote == Vote.up ? CommentsAuthAction.like : CommentsAuthAction.dislike,
        node,
        ActionKind.vote,
        () => clearing ? client.clearVote(node.id) : client.vote(node.id, vote),
      );
      node.votes = after;
    } on ComntoException catch (e) {
      if (clearing && e.code == ComntoErrorCode.voteNotFound) {
        // Already gone on the server: keep the cleared state.
        node.votes = _applied(before, null);
      } else {
        node.votes = before;
        if (!_askedAlready(e)) node._fail(ActionKind.vote, e);
      }
    } on Object catch (e) {
      // A host callback that threw on the way; the vote did not happen.
      node.votes = before;
      node._fail(
        ActionKind.vote,
        ComntoException(ComntoErrorCode.unknown, message: '$e'),
      );
    } finally {
      node._voting = false;
    }
    node._changed();
  }

  static CommentVotes _applied(CommentVotes v, Vote? vote) {
    var up = v.upvotes;
    var down = v.downvotes;
    if (v.userVote == Vote.up) up--;
    if (v.userVote == Vote.down) down--;
    if (vote == Vote.up) up++;
    if (vote == Vote.down) down++;
    return CommentVotes(
      upvotes: up < 0 ? 0 : up,
      downvotes: down < 0 ? 0 : down,
      userVote: vote,
    );
  }

  /// Opens the reply composer: under [node], in the pinned composer
  /// ([composerPinned]), or in a sheet where the comments widget opens it
  /// there. On a site without guest comments a guest is asked
  /// to sign in first; nothing opens if they don't. Only one composer is open
  /// at a time: this closes the one above the list (its draft stays).
  Future<void> reply(CommentNode node) async {
    if (topicClosed || node.comment.isDeleted) return;
    if (composerPinned && replyTarget.value == node) {
      topComposerOpen.value = true;
      return;
    }
    if (replyTarget.value == node) {
      if (replyCollapsed.value) {
        replyCollapsed.value = false;
      } else {
        leaveReply(node);
      }
      return;
    }
    final guestsAllowed = settings?.guestCommentsAllowed ?? false;
    if (!guestsAllowed &&
        !await _signInFirst(CommentsAuthAction.reply, node, ActionKind.reply)) {
      node._changed();
      return;
    }
    if (_disposed) return;
    if (composerPinned) {
      _showReplyInline(node);
      topComposerOpen.value = true;
      return;
    }
    if (openComposerSheet?.call(replyTo: node) ?? false) return;
    topComposerOpen.value = false;
    _showReplyInline(node);
  }

  void _showReplyInline(CommentNode? node) {
    final previous = replyTarget.value;
    replyCollapsed.value = false;
    replyTarget.value = node;
    // An untouched composer is not worth keeping for later.
    if (previous != null &&
        previous != node &&
        (_replyDrafts[previous.id]?.isBlank ?? false)) {
      _retireReplyDraft(previous.id);
    }
  }

  /// Opens the composer above the list, or in a sheet where the comments
  /// widget opens it there ([onPosted] then follows a post from the sheet). On
  /// a site without guest comments a guest is asked to sign in first, and
  /// nothing opens if they don't. When nothing could ask them it opens anyway,
  /// and Post says why it can't. Closes an open reply composer (its draft
  /// stays).
  Future<void> openTopComposer({ValueChanged<Comment>? onPosted}) async {
    if (topicClosed) return;
    final guestsAllowed = settings?.guestCommentsAllowed ?? false;
    if (!guestsAllowed && !clientHasSession(client)) {
      var asked = true;
      final signedIn = await _holdingReload(
        () => signInFirst(
          client: client,
          action: CommentsAuthAction.comment,
          prompt: signInPrompt,
          onNotShown: () => asked = false,
        ),
      );
      if (!signedIn && asked) return;
    }
    if (_disposed) return;
    if (!composerPinned &&
        (openComposerSheet?.call(onPosted: onPosted) ?? false)) {
      return;
    }
    _showReplyInline(null);
    topComposerOpen.value = true;
  }

  /// Closes the pinned composer in place: a reply in it is dropped if blank,
  /// any draft written stays (a reply's with its "Replying to").
  void collapsePinnedComposer() {
    topComposerOpen.value = false;
    final target = replyTarget.value;
    if (target != null && (_replyDrafts[target.id]?.isBlank ?? true)) {
      replyAsNewComment();
    }
  }

  /// The reader left the reply under [node]: it goes if nothing was written,
  /// else collapses to one row with its draft.
  void leaveReply(CommentNode node) {
    if (replyTarget.value != node) return;
    if (_replyDrafts[node.id]?.isBlank ?? true) {
      cancelReply(node);
    } else {
      replyCollapsed.value = true;
    }
  }

  /// The pinned composer's ✕: a new comment instead of the reply, whose
  /// draft stays unless blank.
  void replyAsNewComment() => _showReplyInline(null);

  /// The top composer's draft, kept here so it outlives the widgets: a list
  /// reloading or scrolling away rebuilds them.
  ComposerController get topDraft => _topDraft ??= _newDraft(null);

  /// The draft of a reply to [node]; the same one until it is posted or
  /// cancelled, also while the reader replies elsewhere for a moment.
  ComposerController replyDraft(CommentNode node) =>
      _replyDrafts[node.id] ??= _newReplyDraft(node);

  /// Starts with a mention of the author, as the web widget's reply does: by
  /// name only (no username fallback), and with no id for a guest.
  ComposerController _newReplyDraft(CommentNode node) {
    final author = node.author;
    final draft = _newDraft(
      ComposerReplyTarget(commentId: node.id, authorName: author.name ?? ''),
    );
    if (!node.comment.isDeleted) {
      draft.prefillMention(
        label: author.name ?? '',
        id: author is MemberAuthor ? author.id : null,
      );
    }
    return draft;
  }

  ComposerController _newDraft(ComposerReplyTarget? replyTo) =>
      ComposerController(
        client: client,
        topic: topic,
        replyTo: replyTo,
        onCreated: _commentPosted,
        onTopicClosed: _topicHasClosed,
        holdWhilePosting: _holdingReload,
      );

  /// Cancel on a reply, or Reply tapped again: closes it and drops its draft.
  void cancelReply(CommentNode node) {
    if (replyTarget.value == node) replyTarget.value = null;
    _retireReplyDraft(node.id);
  }

  /// Forgets the draft of a reply to [node] if nothing was written in it.
  void dropBlankReplyDraft(CommentNode node) {
    if (_disposed || replyTarget.value == node) return;
    if (_replyDrafts[node.id]?.isBlank ?? false) _retireReplyDraft(node.id);
  }

  /// The reply was posted: its composer closes.
  void replyPosted(CommentNode node) => cancelReply(node);

  void _retireReplyDraft(String id) {
    final draft = _replyDrafts.remove(id);
    if (draft == null) return;
    // Its composer may still be on screen until the next frame.
    SchedulerBinding.instance.addPostFrameCallback((_) => draft.dispose());
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Places a comment the server has just created, as the web widget does: a
  /// top-level one first (last when reading oldest first, see [postsGoLast]),
  /// a reply first under its parent, by the parent the server chose. Not a
  /// reload: its order could put the new comment out of sight.
  void _commentPosted(Comment comment) {
    if (_disposed || _findDeep(roots, comment.id) != null) return;
    // Already counted when it arrived live, before this response.
    if (_dropPending(comment.id)) {
      _posted.add(comment);
      _placeRoot(comment);
      _notify();
      return;
    }
    final parentId = comment.parentId;
    // The count is of approved comments only: one held for moderation is
    // shown to its author but not counted.
    final counted =
        comment.status == CommentStatus.approved &&
        (parentId == null || _totalCountsReplies);
    if (counted) {
      total = (total ?? 0) + 1;
      if (parentId != null) _notify();
    }
    if (parentId == null) {
      _posted.add(comment);
      _placeRoot(comment);
      if (status == CommentsStatus.ready) _notify();
      return;
    }
    final parent = _findDeep(roots, parentId);
    if (parent == null) return;
    final node = CommentNode(comment, parent: parent);
    parent.replies.insert(0, node);
    parent.repliesCount++;
    // The ones already there were never fetched; "View N more" fetches them.
    if (!parent._repliesLoaded && parent.repliesCount > 1) {
      parent.repliesHasMore = true;
    }
    parent.expanded = true;
    parent._changed();
    posted.value = node;
  }

  void _placeRoot(Comment comment) {
    final node = CommentNode(comment);
    if (postsGoLast) {
      roots.add(node);
    } else {
      roots.insert(0, node);
    }
    posted.value = node;
  }

  /// The comment this reader last posted from here, once it is placed: with a
  /// remote the view moves the focus to it.
  final posted = ValueNotifier<CommentNode?>(null);

  /// Whether a new comment goes at the end of the list: reading oldest
  /// first, once every page is loaded. With pages still to come the end is
  /// not the end, so it goes first (and is not repeated when its page loads).
  bool get postsGoLast => sort == CommentSort.oldest && !hasMore;

  void _topicHasClosed() {
    if (_disposed) return;
    topicClosed = true;
    topComposerOpen.value = false;
    replyTarget.value = null;
    _notify();
  }

  /// The loaded comment or reply [id], at any depth.
  CommentNode? findLoaded(String id) => _findDeep(roots, id);

  static CommentNode? _findDeep(List<CommentNode> nodes, String id) {
    for (final node in nodes) {
      if (node.id == id) return node;
      final found = _findDeep(node.replies, id);
      if (found != null) return found;
    }
    return null;
  }

  /// Whether [node] was written by the signed-in user.
  bool isOwn(CommentNode node) {
    final me = client.currentUser.value?.id;
    final author = node.author;
    return me != null && author is MemberAuthor && author.id == me;
  }

  /// Its author can edit a comment, as in the web widget (the server also lets
  /// moderators, but the widget offers it to the author only).
  bool canEdit(CommentNode node) => !node.comment.isDeleted && isOwn(node);

  /// Its author and the site's moderators can delete a comment.
  bool canDelete(CommentNode node) =>
      !node.comment.isDeleted &&
      (isOwn(node) || (client.currentUser.value?.isModerator ?? false));

  /// The draft that edits [node], starting from its body; the same one until
  /// it is saved, or closed unchanged ([leaveEdit]).
  ComposerController editDraft(CommentNode node) =>
      _editDrafts[node.id] ??= ComposerController(
        client: client,
        topic: topic,
        editing: node.id,
        initialHtml: node.comment.bodyHtml ?? '',
        onCreated: (edited) => _commentEdited(node, edited),
        holdWhilePosting: _holdingReload,
      );

  /// The edit of [node] in [draft] was closed: a saved draft goes, and so
  /// does one with nothing changed; else it stays for the next Edit of the
  /// same comment.
  void leaveEdit(CommentNode node, ComposerController draft) {
    if (_editDrafts[node.id] != draft) {
      // Saved (or the list is gone): no longer kept here.
      if (!draft.isDisposed) _disposeLater(draft);
      return;
    }
    if (draft.isBlank) _retireEditDraft(node.id);
  }

  void _retireEditDraft(String id) {
    final draft = _editDrafts.remove(id);
    if (draft != null) _disposeLater(draft);
  }

  static void _disposeLater(ComposerController draft) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!draft.isDisposed) draft.dispose();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Shows the edited body. The edit response has no reply count and the
  /// author's own vote may be missing, so those stay as they were.
  void _commentEdited(CommentNode node, Comment edited) {
    // Its sheet, still open, lets it go when it closes (see [leaveEdit]).
    _editDrafts.remove(node.id);
    if (_disposed) return;
    final c = node.comment;
    node._replace(
      Comment(
        id: c.id,
        parentId: c.parentId,
        author: c.author,
        bodyHtml: edited.bodyHtml,
        status: edited.status,
        repliesCount: c.repliesCount,
        votes: c.votes,
        isPinned: c.isPinned,
        isEdited: true,
        isDeleted: false,
        createdAt: c.createdAt,
      ),
    );
  }

  /// Deletes [node]. It stays in the list as deleted, as in the web widget,
  /// so its replies keep their place; the comment count is left alone. A
  /// failure is said under the comment.
  Future<void> deleteComment(CommentNode node) async {
    if (node.deleting || node.comment.isDeleted) return;
    node.deleting = true;
    node.clearFailure();
    try {
      await _holdingReload(() => client.deleteComment(node.id));
      _retireEditDraft(node.id);
      if (replyTarget.value == node) cancelReply(node);
      _showDeleted(node);
    } on ComntoException catch (e) {
      if (!_askedAlready(e)) node._fail(ActionKind.delete, e);
    } finally {
      node.deleting = false;
    }
    node._changed();
  }

  /// Signs a guest in before the report sheet opens, on a site without
  /// guest reports. False when there is still no session.
  Future<bool> readyToReport(CommentNode node) async {
    if (settings?.guestReportsAllowed ?? false) return true;
    final ready = await _signInFirst(
      CommentsAuthAction.report,
      node,
      ActionKind.report,
    );
    if (!ready) node._changed();
    return ready;
  }

  /// Reports [node]. Throws [ComntoException] on failure (the report sheet
  /// shows it).
  Future<void> report(CommentNode node, ReportReason reason, String? details) =>
      _withSignIn(
        CommentsAuthAction.report,
        node,
        ActionKind.report,
        () => client.report(node.id, reason, details: details),
      );

  /// The "Sign in" button: SSO first when the host is signed in, else the
  /// site's sign-in.
  Future<void> signInFromButton() async {
    await signInFirst(
      client: client,
      action: CommentsAuthAction.signInButton,
      prompt: signInPrompt,
    );
    _notify();
  }

  /// Ends the session.
  Future<void> signOut() async {
    await client.signOut();
    _notify();
  }

  Future<T> _withSignIn<T>(
    CommentsAuthAction action,
    CommentNode node,
    ActionKind kind,
    Future<T> Function() body,
  ) => _holdingReload(
    () => runWithSignIn(
      client: client,
      action: action,
      prompt: signInPrompt,
      body: body,
      onNotShown: () => _signInNeeded(node, kind),
    ),
  );

  Future<bool> _signInFirst(
    CommentsAuthAction action,
    CommentNode node,
    ActionKind kind,
  ) async {
    if (clientHasSession(client)) return true;
    final signedIn = await _holdingReload(
      () => signInFirst(
        client: client,
        action: action,
        prompt: signInPrompt,
        onNotShown: () => _signInNeeded(node, kind),
      ),
    );
    // Without a prompt nothing has told the user yet.
    if (!signedIn && signInPrompt == null) _signInNeeded(node, kind);
    return signedIn;
  }

  /// Says under the comment that the action needs an account, when the
  /// prompt could not say so itself.
  void _signInNeeded(CommentNode node, ActionKind kind) {
    node._fail(kind, const ComntoException(ComntoErrorCode.signInRequired));
    node._changed();
  }

  /// A sign-in failure after the prompt has spoken needs no second message.
  bool _askedAlready(ComntoException e) =>
      e.code == ComntoErrorCode.signInRequired && signInPrompt != null;

  /// The address to share [node] at; null without a topic address.
  String? shareLink(CommentNode node) =>
      commentLink(clientTopicUrl(client, topic), node.id);

  // --- Live updates ---------------------------------------------------------

  void _startLive() {
    final live = _live ??= liveUpdatesFactory(
      refresh: _refreshLive,
      onEvent: _onLiveEvent,
      socketUrl: (decision) => clientRealtimeSocketUrl(client, decision),
    );
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (state) {
        switch (state) {
          case AppLifecycleState.resumed:
            live.resume();
          case AppLifecycleState.hidden ||
              AppLifecycleState.paused ||
              AppLifecycleState.detached:
            live.pause();
          case AppLifecycleState.inactive:
            // Transient (a system dialog, the app switcher): stay connected.
            break;
        }
      },
    );
    live.start(clientRealtime(client, topic));
  }

  /// Reads the first page again for the live updates: catches up on what the
  /// socket missed (or what polling is for) and brings the server's fresh
  /// decision. Null when it failed.
  Future<RealtimeRefresh?> _refreshLive() async {
    final current = clientRealtime(client, topic);
    if (_disposed || current == null) return null;
    // A load of the list is under way; it brings its own decision.
    if (status != CommentsStatus.ready || _requesting || _reloading) {
      return (decision: current, changed: false);
    }
    final generation = _generation;
    try {
      final page = await client.listComments(
        topic,
        sort: sort,
        limit: commentsPageSize,
      );
      final decision = clientRealtime(client, topic) ?? current;
      if (generation != _generation || _disposed) {
        return (decision: decision, changed: false);
      }
      return (decision: decision, changed: _mergeFresh(page));
    } on ComntoException {
      return null;
    }
  }

  /// Brings the loaded comments up to date with a fresh first page. New
  /// top-level comments wait behind the "new comments" button when reading
  /// newest first; in another order the first page is not where new ones go.
  bool _mergeFresh(CommentPage page) {
    var changed = false;
    for (final fresh in page.comments) {
      final node = _findDeep(roots, fresh.id);
      if (node != null) {
        if (_refreshNode(node, fresh)) changed = true;
      } else if (sort == CommentSort.latest &&
          !_pendingRoots.any((c) => c.id == fresh.id)) {
        _pendingRoots.add(fresh);
        changed = true;
      }
    }
    // Nothing on screen to move: show them as they come.
    if (roots.isEmpty && _pendingRoots.isNotEmpty) {
      _pendingRoots.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      roots.addAll(_pendingRoots.map(CommentNode.new));
      _pendingRoots.clear();
    }
    if (_pendingRoots.length != newComments.value) {
      _pendingRoots.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      newComments.value = _pendingRoots.length;
    }
    final freshTotal = page.total ?? page.topic?.commentsCount;
    if (freshTotal != null && freshTotal != total) {
      total = freshTotal;
      changed = true;
    }
    if (page.topic?.isClosed ?? false) {
      if (!topicClosed) _topicHasClosed();
    }
    if (changed) _notify();
    return changed;
  }

  /// Updates [node] from a viewer-scoped read of it. True if anything moved.
  bool _refreshNode(CommentNode node, Comment fresh) {
    var changed = false;
    final c = node.comment;
    if (fresh.isDeleted && !c.isDeleted) {
      _showDeleted(node);
      return true;
    }
    if (!c.isDeleted &&
        (fresh.bodyHtml != c.bodyHtml || fresh.isEdited != c.isEdited)) {
      _showEdited(node, fresh);
      changed = true;
    }
    final v = node.votes;
    if (!node._voting &&
        (fresh.votes.upvotes != v.upvotes ||
            fresh.votes.downvotes != v.downvotes ||
            fresh.votes.userVote != v.userVote)) {
      node.votes = fresh.votes;
      changed = true;
    }
    if (fresh.repliesCount != node.repliesCount) {
      if (fresh.repliesCount > node.repliesCount && node._repliesLoaded) {
        node.repliesHasMore = true;
      }
      node.repliesCount = fresh.repliesCount;
      changed = true;
    }
    if (changed) node._changed();
    return changed;
  }

  void _onLiveEvent(RealtimeEvent event) {
    if (_disposed || status != CommentsStatus.ready) return;
    switch (event) {
      case CommentAdded(:final comment):
        _liveCommentAdded(comment);
      case CommentEdited(:final comment):
        final node = _findDeep(roots, comment.id);
        if (node != null && !node.comment.isDeleted) _showEdited(node, comment);
      case CommentDeleted(:final id):
        if (_dropPending(id)) _notify();
        final node = _findDeep(roots, id);
        if (node != null && !node.comment.isDeleted) _showDeleted(node);
      case VotesChanged(:final id, :final upvotes, :final downvotes):
        final node = _findDeep(roots, id);
        // A vote of the reader's own under way sets the counts when it lands.
        if (node == null || node._voting) return;
        node.votes = CommentVotes(
          upvotes: upvotes,
          downvotes: downvotes,
          userVote: node.votes.userVote,
        );
        node._changed();
    }
  }

  void _liveCommentAdded(Comment comment) {
    if (_findDeep(roots, comment.id) != null) return;
    if (_pendingRoots.any((c) => c.id == comment.id)) return;
    // The reader's own comment: the post's response places it.
    final me = client.currentUser.value?.id;
    final author = comment.author;
    if (me != null && author is MemberAuthor && author.id == me) return;

    final parentId = comment.parentId;
    if (parentId == null) {
      total = (total ?? 0) + 1;
      if (roots.isEmpty) {
        // Nothing on screen to move.
        roots.add(CommentNode(comment));
      } else if (sort == CommentSort.latest) {
        _pendingRoots.insert(0, comment);
        newComments.value = _pendingRoots.length;
      } else if (postsGoLast) {
        roots.add(CommentNode(comment));
      }
      _notify();
      return;
    }

    if (_totalCountsReplies) {
      total = (total ?? 0) + 1;
      _notify();
    }
    final parent = _findDeep(roots, parentId);
    if (parent == null) return;
    parent.repliesCount++;
    if (parent._repliesLoaded) {
      if (sort == CommentSort.latest) {
        parent.replies.insert(0, CommentNode(comment, parent: parent));
      } else if (!parent.repliesHasMore) {
        parent.replies.add(CommentNode(comment, parent: parent));
      }
    }
    parent._changed();
  }

  /// Puts the comments behind the "new comments" button at the top.
  void showNewComments() {
    if (_pendingRoots.isEmpty) return;
    roots.insertAll(0, _pendingRoots.map(CommentNode.new));
    _pendingRoots.clear();
    newComments.value = 0;
    _notify();
  }

  bool _dropPending(String id) {
    final before = _pendingRoots.length;
    _pendingRoots.removeWhere((c) => c.id == id);
    if (_pendingRoots.length == before) return false;
    newComments.value = _pendingRoots.length;
    return true;
  }

  /// [node] with [edited]'s body. The reply count and the reader's own vote
  /// stay as they were: a broadcast is as an anonymous reader sees it.
  void _showEdited(CommentNode node, Comment edited) {
    final c = node.comment;
    node._replace(
      Comment(
        id: c.id,
        parentId: c.parentId,
        author: c.author,
        bodyHtml: edited.bodyHtml,
        status: c.status,
        repliesCount: c.repliesCount,
        votes: c.votes,
        isPinned: c.isPinned,
        isEdited: edited.isEdited,
        isDeleted: false,
        createdAt: c.createdAt,
      ),
    );
  }

  /// [node] as deleted; it stays in place so its replies keep theirs.
  void _showDeleted(CommentNode node) {
    final c = node.comment;
    node._replace(
      Comment(
        id: c.id,
        parentId: c.parentId,
        author: c.author,
        bodyHtml: null,
        status: c.status,
        repliesCount: c.repliesCount,
        votes: CommentVotes(
          upvotes: node.votes.upvotes,
          downvotes: node.votes.downvotes,
        ),
        isPinned: c.isPinned,
        isEdited: c.isEdited,
        isDeleted: true,
        createdAt: c.createdAt,
      ),
    );
  }

  void _clearRoots() {
    for (final r in roots) {
      r.dispose();
    }
    roots.clear();
    replyTarget.value = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _live?.dispose();
    _lifecycle?.dispose();
    newComments.dispose();
    posted.dispose();
    clientIdentity(client).removeListener(_identityChanged);
    client.currentUser.removeListener(_ownProfileChanged);
    for (final r in roots) {
      r.dispose();
    }
    if (_mentions.authors == _mentionableAuthors) _mentions.authors = null;
    releaseMentionDirectory(client, topic, _mentions);
    replyTarget.dispose();
    topComposerOpen.dispose();
    replyCollapsed.dispose();
    _openedTimer?.cancel();
    openedOn.dispose();
    _topDraft?.dispose();
    for (final draft in _replyDrafts.values) {
      draft.dispose();
    }
    // After the frame: an edit sheet may still hold one (see [leaveEdit]).
    _editDrafts.values.forEach(_disposeLater);
    _editDrafts.clear();
    super.dispose();
  }
}
