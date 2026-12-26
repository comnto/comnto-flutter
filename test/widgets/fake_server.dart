import 'dart:async';
import 'dart:convert';

import 'package:comnto/src/data/client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../data/fixtures.dart';

/// A comment as the fake server keeps it.
class FakeComment {
  FakeComment(
    this.id,
    this.name,
    this.body, {
    required this.age,
    this.up = 0,
    this.down = 0,
    this.vote,
    List<FakeComment>? replies,
    this.repliesCount,
    this.deleted = false,
    this.guest = false,
    String? authorId,
  }) : authorId = authorId ?? 'user-$name',
       replies = replies ?? [];

  final String id;
  final String name;
  String body;
  final Duration age;
  int up;
  int down;

  /// 1, -1 or null.
  int? vote;
  final List<FakeComment> replies;

  /// Overrides the count sent (for replies the server has but the test
  /// does not list).
  final int? repliesCount;
  bool deleted;
  bool edited = false;
  final bool guest;
  final String authorId;

  Map<String, Object?> json(DateTime now, {String? parent}) => {
    'uuid': id,
    'body': deleted ? null : body,
    'status': 'approved',
    'user': guest
        ? {'type': 'guest', 'name': name}
        : {
            'type': 'member',
            'uuid': authorId,
            'name': name,
            'username': null,
            'is_moderator': false,
          },
    'parent': parent,
    'replies_count': repliesCount ?? replies.length,
    'votes': {'upvotes_count': up, 'downvotes_count': down, 'user_vote': vote},
    'is_pinned': false,
    'is_edited': edited,
    'is_deleted': deleted,
    'created_at': now.subtract(age).toUtc().toIso8601String(),
  };
}

/// Serves [roots] and their replies through [MockClient], paged by
/// `limit`/`cursor` (the cursor is the index of the next item).
class FakeServer {
  FakeServer(
    this.roots, {
    required this.now,
    this.total,
    this.defaultSorting = 'popular',
    this.branding = true,
    this.canHideBranding,
    this.plan,
    this.ssoOnly = false,
    this.profilesEnabled = false,
    this.guestComments = false,
    this.disabledTools,
    this.imagesAllowed = true,
    this.maxImages,
    this.maxImageBytes,
    this.commentingPolicy,
    this.maxMentions,
  });

  /// The site's `max_mentions_per_comment`; the fixture's (0, off) when null.
  final int? maxMentions;

  /// The topic's users, for the mention picker: `uuid` and `name`.
  List<Map<String, Object?>> topicUsers = const [];

  /// Makes the topic-users request fail with this status.
  int? topicUsersError;

  /// The site's `commenting_policy`.
  final String? commentingPolicy;

  /// The site's image settings; the fixture's limits when null.
  final bool imagesAllowed;
  final int? maxImages;
  final int? maxImageBytes;

  /// The bodies of image uploads, and the query each went out with.
  final uploads = <List<int>>[];
  final uploadQueries = <Map<String, String>>[];
  final uploadBearers = <String?>[];

  /// Makes image uploads fail with this status/code.
  (int, String)? uploadError;

  /// Holds back the answer to uploads until it completes.
  Future<void>? holdUploads;

  /// The bearer of each edit and delete.
  final writeBearers = <String?>[];

  /// Makes edits and deletes fail with this status/code.
  (int, String)? writeError;

  /// Answers uploads with no `medium` copy, as for an animated image.
  bool originalOnly = false;

  /// The site's `editor.disabled_tools`; the fixture's when null.
  final List<String>? disabledTools;

  /// The site's `guest_comments_allowed`.
  final bool guestComments;

  /// Makes posting a comment fail with this status/code.
  (int, String)? postError;

  /// Holds back the answer to a post until it completes.
  Future<void>? holdPosts;

  /// Holds back the answer to the topic's list until it completes.
  Future<void>? holdLists;

  /// The bodies of comments posted, and the Authorization header of each.
  final posts = <Map<String, Object?>>[];
  final postBearers = <String?>[];

  /// Sessions the server treats as guests, as it does a Comnto account on an
  /// SSO-only site: a post with one of these bearers is refused like a
  /// guest's when guest comments are off.
  Set<String> guestBearers = const {};

  /// Where the server attaches replies to a comment, when not under it.
  final reparent = <String, String>{};

  /// The `status` of comments created.
  String createdStatus = 'approved';

  /// The site's `profiles_enabled`.
  final bool profilesEnabled;

  /// The site signs users in with its own accounts only.
  final bool ssoOnly;

  /// `basic` adds the basic plan's reply depth (2) to the site config.
  final String? plan;

  final List<FakeComment> roots;
  final DateTime now;
  final int? total;
  final String defaultSorting;
  final bool branding;

  /// The plan allows hiding the branding; null: whenever it is hidden.
  final bool? canHideBranding;

  /// Every request, as `METHOD path?query`.
  final requests = <String>[];

  /// The `realtime` decision on first pages; sent with a topic (uuid
  /// `topic-uuid`) when set.
  Map<String, Object?>? realtime;

  /// When set, answers list requests with this instead.
  Future<http.Response> Function(http.Request request)? override;

  /// The Authorization header of every first-page and later list request.
  final listBearers = <String?>[];

  /// Answers the next list request as if the token had expired.
  bool expireNextList = false;

  /// Answers token refreshes as if the refresh token had expired.
  bool refuseRefresh = false;

  /// Who the SSO exchange signs in.
  String ssoUserId = 'u1';

  /// Makes the current-user request fail with this status/code.
  (int, String)? meError;

  /// Makes vote requests fail with this status/code.
  (int, String)? voteError;

  /// Makes profile saves fail with this status/code.
  (int, String)? profileError;

  /// Makes avatar uploads fail with this status/code.
  (int, String)? avatarError;

  /// Answers the user-profile requests.
  Future<http.Response> Function(http.Request request)? profiles;

  /// Taken usernames, for the availability check.
  Set<String> takenUsernames = const {};

  /// The bodies of profile saves, the bytes of avatar uploads.
  final profileSaves = <Map<String, Object?>>[];
  final avatarUploads = <List<int>>[];

  /// What the current user looks like, changed by saves and avatar calls.
  Map<String, Object?> self = selfUserJson();

  final _byId = <String, (FakeComment, String?)>{};

  void _index(List<FakeComment> list, String? parent) {
    for (final c in list) {
      _byId[c.id] = (c, parent);
      _index(c.replies, c.id);
    }
  }

  ComntoClient client({
    MemoryTokenStore? tokens,
    Future<void> Function()? onSignInRequired,
    Future<String?> Function()? ssoToken,
  }) {
    _index(roots, null);
    return ComntoClient(
      siteSlug: 'demo',
      tokenStore: tokens ?? MemoryTokenStore(),
      httpClient: MockClient(_handle),
      onSignInRequired: onSignInRequired,
      ssoToken: ssoToken,
    );
  }

  Future<http.Response> _handle(http.Request request) async {
    final path = request.url.path;
    requests.add('${request.method} $path?${request.url.query}');
    final override = this.override;
    if (override != null) return override(request);
    final parts = path.split('/');
    if (path.endsWith('/login')) return json(200, sessionJson('signed-in'));
    if (path.endsWith('/refresh')) {
      if (refuseRefresh) return error_(401, 'refresh_token_invalid');
      return json(200, sessionJson('refreshed'));
    }
    if (path.endsWith('/sso')) {
      final session = sessionJson('sso-token');
      session['data'] = {...selfUserJson(), 'uuid': ssoUserId};
      return json(200, session);
    }
    if (path.endsWith('/me')) {
      final error = meError;
      if (error != null) return error_(error.$1, error.$2);
      return json(200, {'success': true, 'data': self});
    }
    if (path.endsWith('/profile')) {
      final body = (jsonDecode(request.body) as Map).cast<String, Object?>();
      profileSaves.add(body);
      final error = profileError;
      if (error != null) return error_(error.$1, error.$2);
      self = {
        ...self,
        'name': body['name'],
        'email': body['email'],
        'username': body['username'],
        // As the real route: it has no site, so it cannot tell.
        'is_moderator': false,
      };
      return json(200, {'success': true, 'data': self});
    }
    if (path.endsWith('/profile/username-available')) {
      final name = request.url.queryParameters['username']!;
      final taken = takenUsernames.contains(name);
      return json(200, {
        'success': true,
        'available': !taken,
        'normalized': name,
        'reason': taken ? 'taken' : null,
      });
    }
    if (path.endsWith('/me/avatar')) {
      if (request.method == 'PUT') {
        avatarUploads.add(request.bodyBytes);
        final error = avatarError;
        if (error != null) return error_(error.$1, error.$2);
        self = {
          ...self,
          'avatar_small_url': 'https://img.test/s.jpg',
          'avatar_medium_url': 'https://img.test/m.jpg',
        };
      } else {
        self = {...self}
          ..remove('avatar_small_url')
          ..remove('avatar_medium_url');
      }
      return json(200, {'success': true, 'data': self});
    }
    if (path.endsWith('/users') && parts.contains('topics')) {
      final status = topicUsersError;
      if (status != null) return error_(status, 'internal_error');
      return json(200, {
        'success': true,
        'data': [
          for (final u in topicUsers)
            {'username': null, 'is_moderator': false, ...u},
        ],
        'meta': {
          'current_page': 1,
          'per_page': 1000,
          'total': topicUsers.length,
          'last_page': 1,
        },
      });
    }
    if (path.endsWith('/comments') && parts.contains('users')) {
      final answer = profiles;
      if (answer != null) return answer(request);
      return error_(404, 'user_not_found');
    }
    if (path.endsWith('/upload')) {
      uploads.add(request.bodyBytes);
      uploadQueries.add(request.url.queryParameters);
      uploadBearers.add(request.headers['authorization']);
      final hold = holdUploads;
      if (hold != null) await hold;
      final error = uploadError;
      if (error != null) return error_(error.$1, error.$2);
      final n = uploads.length;
      return json(200, {
        'success': true,
        'data': {
          'original': {'url': 'https://img.test/$n/original.jpg', 'size': 9},
          if (!originalOnly)
            'medium': {'url': 'https://img.test/$n/medium.webp', 'size': 5},
        },
      });
    }
    if (path.endsWith('/comments') &&
        parts.contains('topics') &&
        request.method == 'POST') {
      final body = (jsonDecode(request.body) as Map).cast<String, Object?>();
      posts.add(body);
      final bearer = request.headers['authorization'];
      postBearers.add(bearer);
      if (!guestComments && guestBearers.contains(bearer)) {
        return error_(403, 'guest_comments_disabled');
      }
      final hold = holdPosts;
      if (hold != null) await hold;
      final error = postError;
      if (error != null) return error_(error.$1, error.$2);
      final parent = body['parent_uuid'] as String?;
      final where = reparent[parent] ?? parent;
      final created = FakeComment(
        'new${posts.length}',
        self['name'] as String? ?? 'Guest',
        body['body']! as String,
        age: Duration.zero,
        authorId: self['uuid'] as String?,
      );
      if (where == null) {
        roots.insert(0, created);
      } else {
        _byId[where]!.$1.replies.insert(0, created);
      }
      _byId[created.id] = (created, where);
      return json(201, {
        'success': true,
        'data': {...created.json(now, parent: where), 'status': createdStatus},
      });
    }
    if (path.endsWith('/comments') && parts.contains('topics')) {
      listBearers.add(request.headers['authorization']);
      if (expireNextList) {
        expireNextList = false;
        return error_(401, 'token_expired');
      }
      final hold = holdLists;
      if (hold != null) await hold;
      return _page(request, roots, null, first: true);
    }
    if (parts.length >= 2 &&
        parts[parts.length - 2] == 'comments' &&
        (request.method == 'PUT' || request.method == 'DELETE')) {
      writeBearers.add(request.headers['authorization']);
      final error = writeError;
      if (error != null) return error_(error.$1, error.$2);
      final (c, parent) = _byId[parts.last]!;
      if (request.method == 'DELETE') {
        c.deleted = true;
        return json(200, {
          'success': true,
          'data': {'uuid': c.id, 'is_deleted': true},
        });
      }
      c
        ..body = (jsonDecode(request.body) as Map)['body'] as String
        ..edited = true;
      // As the real route: no reply count, and no vote of the caller.
      final data = c.json(now, parent: parent)..remove('replies_count');
      data['votes'] = {'upvotes_count': c.up, 'downvotes_count': c.down};
      return json(200, {'success': true, 'data': data});
    }
    if (path.endsWith('/replies')) {
      final (c, _) = _byId[parts[parts.length - 2]]!;
      return _page(request, c.replies, c.id);
    }
    if (path.endsWith('/vote')) {
      final error = voteError;
      if (error != null) {
        // A 401 goes once: the retry after the refresh gets through.
        if (error.$1 == 401) voteError = null;
        return error_(error.$1, error.$2);
      }
      final (c, _) = _byId[parts[parts.length - 2]]!;
      if (c.vote == 1) c.up--;
      if (c.vote == -1) c.down--;
      if (request.method == 'DELETE') {
        c.vote = null;
      } else {
        final value = (jsonDecode(request.body) as Map)['value'] as int;
        c.vote = value;
        if (value == 1) c.up++;
        if (value == -1) c.down++;
      }
      return json(200, {
        'success': true,
        'data': {
          'uuid': c.id,
          'votes': {
            'upvotes_count': c.up,
            'downvotes_count': c.down,
            'user_vote': c.vote,
          },
        },
      });
    }
    if (path.endsWith('/report')) {
      final body = jsonDecode(request.body) as Map;
      return json(201, {
        'success': true,
        'data': {
          'uuid': parts[parts.length - 2],
          'report': {
            'reason': body['reason'],
            'details': body['details'],
            'created_at': now.toIso8601String(),
          },
        },
      });
    }
    return error_(404, 'not_found');
  }

  http.Response error_(int status, String code, {String? message}) =>
      error(status, message ?? code, code: code);

  /// As the server answers `preload`: the comment's top-level comment, with
  /// each level's `replies` holding only the next comment down the chain.
  Map<String, Object?>? _preloaded(String? id) {
    final entry = id == null ? null : _byId[id];
    if (entry == null) return null;
    Map<String, Object?>? below;
    var (comment, parent) = entry;
    while (true) {
      final json = comment.json(now, parent: parent);
      if (below != null) json['replies'] = [below];
      if (parent == null) return json;
      below = json;
      (comment, parent) = _byId[parent]!;
    }
  }

  http.Response _page(
    http.Request request,
    List<FakeComment> list,
    String? parent, {
    bool first = false,
  }) {
    final q = request.url.queryParameters;
    final start = int.tryParse(q['cursor'] ?? '') ?? 0;
    final limit = int.tryParse(q['limit'] ?? '') ?? 20;
    final end = start + limit < list.length ? start + limit : list.length;
    final include = (q['include'] ?? '').split('-');
    final preloaded = first && q['cursor'] == null
        ? _preloaded(q['preload'])
        : null;
    final site = siteJson();
    (site['config']! as Map<String, Object?>)
      ..['default_sorting'] = defaultSorting
      ..['guest_comments_allowed'] = guestComments
      ..['images_allowed'] = imagesAllowed
      ..['max_images_per_comment'] =
          maxImages ??
          (site['config']! as Map<String, Object?>)['max_images_per_comment']
      ..['max_image_bytes'] =
          maxImageBytes ??
          (site['config']! as Map<String, Object?>)['max_image_bytes']
      ..['editor'] = disabledTools == null
          ? (site['config']! as Map<String, Object?>)['editor']
          : {'disabled_tools': disabledTools}
      ..['can_hide_branding'] = canHideBranding ?? !branding
      ..['branding_is_hidden'] = !branding
      ..['sso_enabled'] = ssoOnly
      ..['sso_only'] = ssoOnly
      ..['profiles_enabled'] = profilesEnabled
      ..['commenting_policy'] = commentingPolicy;
    if (maxMentions != null) {
      (site['config']! as Map<String, Object?>)['max_mentions_per_comment'] =
          maxMentions;
    }
    if (plan == 'basic') {
      (site['config']! as Map<String, Object?>)['max_reply_depth'] = 2;
    }
    return json(
      200,
      listJson(
        data: [
          ?preloaded,
          for (final c in list.sublist(start, end))
            if (c.id != preloaded?['uuid']) c.json(now, parent: parent),
        ],
        nextCursor: end < list.length ? '$end' : null,
        hasMore: end < list.length,
        total: first && include.contains('counts')
            ? total ?? list.length
            : null,
        site: include.contains('site') ? site : null,
        topic: first && realtime != null
            ? {'uuid': 'topic-uuid', 'identifier': 't', 'is_closed': false}
            : null,
      )..['realtime'] = first && q['cursor'] == null ? realtime : null,
    );
  }
}

/// A list request that never answers (for the loading state).
Future<http.Response> never(http.Request _) =>
    Completer<http.Response>().future;
