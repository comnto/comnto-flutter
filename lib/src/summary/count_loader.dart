// Comment counts for many topics, fetched together; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/client.dart';
import '../data/models.dart';

typedef SummaryFetch = Future<List<TopicSummary>> Function(List<String> topics);

/// Collects the topics asked for in one turn of the event loop (a frame's
/// worth of count widgets being built) and loads them in as few requests as
/// the server allows. Counts are kept for [maxAge], like the server's cache.
class CommentCountLoader {
  CommentCountLoader(this._fetch, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// The loader shared by every count widget of [client].
  factory CommentCountLoader.of(ComntoClient client) =>
      _loaders[client] ??= CommentCountLoader(client.topicSummaries);

  static final _loaders = Expando<CommentCountLoader>();

  /// Replaces the loader of [client], for tests.
  @visibleForTesting
  static void debugSet(ComntoClient client, CommentCountLoader loader) =>
      _loaders[client] = loader;

  static const maxAge = Duration(minutes: 1);

  /// Fewer than the server keeps per request would also work; this is its
  /// limit.
  static const batchSize = ComntoClient.maxSummaryTopics;

  final SummaryFetch _fetch;
  final DateTime Function() _now;
  final _cache = <String, (int, DateTime)>{};
  final _waiting = <String, Completer<int>>{};
  final _queued = <String>{};
  bool _scheduled = false;

  /// The count of [topic] if it is known and fresh.
  int? cached(String topic) {
    final hit = _cache[topic];
    if (hit == null) return null;
    if (_now().difference(hit.$2) >= maxAge) {
      _cache.remove(topic);
      return null;
    }
    return hit.$1;
  }

  /// The count of [topic]: from the cache, else from the next batch.
  Future<int> count(String topic) {
    final known = cached(topic);
    if (known != null) return SynchronousFuture(known);
    final waiting = _waiting[topic];
    if (waiting != null) return waiting.future;
    final completer = _waiting[topic] = Completer<int>();
    _queued.add(topic);
    if (!_scheduled) {
      _scheduled = true;
      Timer.run(_flush);
    }
    return completer.future;
  }

  /// Keeps a count learnt elsewhere (a teaser's summary).
  void remember(String topic, int count) => _cache[topic] = (count, _now());

  void _flush() {
    _scheduled = false;
    final topics = _queued.toList();
    _queued.clear();
    for (var i = 0; i < topics.length; i += batchSize) {
      final end = i + batchSize < topics.length ? i + batchSize : topics.length;
      unawaited(_load(topics.sublist(i, end)));
    }
  }

  Future<void> _load(List<String> topics) async {
    try {
      final summaries = await _fetch(topics);
      final counts = {for (final s in summaries) s.identifier: s.commentsCount};
      for (final topic in topics) {
        // The server answers every topic asked for; a missing one has none.
        final n = counts[topic] ?? 0;
        remember(topic, n);
        _waiting.remove(topic)?.complete(n);
      }
    } on Object catch (e, stack) {
      for (final topic in topics) {
        _waiting.remove(topic)?.completeError(e, stack);
      }
    }
  }
}
