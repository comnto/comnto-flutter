import 'dart:convert';

import 'package:comnto/src/auth/token_store.dart';
import 'package:http/http.dart' as http;

Map<String, Object?> commentJson(String id, {String? parent}) => {
  'uuid': id,
  'body': '<p>Hi</p>',
  'status': 'approved',
  'user': {
    'type': 'member',
    'uuid': 'u1',
    'name': 'Sam',
    'username': 'sam',
    'is_moderator': false,
  },
  'parent': parent,
  'replies_count': 0,
  'votes': {'upvotes_count': 2, 'downvotes_count': 0, 'user_vote': 1},
  'is_pinned': false,
  'is_edited': false,
  'is_deleted': false,
  'created_at': '2026-10-31T07:30:00.000Z',
};

Map<String, Object?> siteJson({String domain = 'example.com'}) => {
  'slug': 'demo',
  'name': 'Demo',
  'domain': domain,
  'created_at': '2026-01-01 00:00:00',
  'config': {
    'language': 'en',
    'theme': 'auto',
    'custom_css': '',
    'can_update_custom_css': false,
    'can_update_colors': false,
    'can_update_localization': false,
    'guest_comments_allowed': true,
    'guest_reports_allowed': false,
    'images_allowed': true,
    'max_images_per_comment': 2,
    'max_image_bytes': 1000,
    'max_mentions_per_comment': 0,
    'max_comment_length': 1000,
    'editor': {
      'disabled_tools': ['spoiler', 'future_tool'],
    },
    'default_sorting': 'latest',
    'sso_enabled': false,
    'sso_only': false,
    'login_button_visible': false,
    'can_hide_branding': false,
    'branding_is_hidden': false,
    'realtime_mode': 'auto',
    'realtime_auto_threshold': 10,
    'realtime_auto_window_minutes': 5,
    'realtime_poll_interval_ms': 15000,
    'profiles_enabled': false,
    'profile_edit_modal_enabled': false,
    'notifications_modal_enabled': false,
    'commenting_policy': null,
    'reporting_policy': null,
  },
};

Map<String, Object?> listJson({
  List<Map<String, Object?>> data = const [],
  String? nextCursor,
  bool hasMore = false,
  int? total,
  Map<String, Object?>? site,
  Map<String, Object?>? topic,
}) => {
  'success': true,
  'data': data,
  'meta': {'next_cursor': nextCursor, 'has_more': hasMore, 'total': ?total},
  'site': ?site,
  'topic': ?topic,
};

Map<String, Object?> votesJson() => {
  'success': true,
  'data': {
    'uuid': 'c1',
    'votes': {'upvotes_count': 3, 'downvotes_count': 1, 'user_vote': -1},
  },
};

http.Response json(int status, Object body, {Map<String, String>? headers}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json', ...?headers},
    );

http.Response error(
  int status,
  String message, {
  String? code,
  Map<String, String>? headers,
}) => json(status, {
  'success': false,
  'error': message,
  'code': ?code,
}, headers: headers);

class MemoryTokenStore implements ComntoTokenStore {
  MemoryTokenStore([this.tokens]);

  MemoryTokenStore.of(String access, [String refresh = 'refresh-0'])
    : tokens = ComntoSessionTokens(accessToken: access, refreshToken: refresh);

  ComntoSessionTokens? tokens;
  int writes = 0;
  int clears = 0;

  @override
  Future<ComntoSessionTokens?> read() async => tokens;

  @override
  Future<void> write(ComntoSessionTokens tokens) async {
    writes++;
    this.tokens = tokens;
  }

  @override
  Future<void> clear() async {
    clears++;
    tokens = null;
  }
}

Map<String, Object?> selfUserJson({String name = 'Sam'}) => {
  'uuid': 'u1',
  'name': name,
  'username': 'sam',
  'is_moderator': false,
  'email': 'sam@example.com',
};

Map<String, Object?> sessionJson(String token, {String? refresh}) => {
  'success': true,
  'token': token,
  'refresh_token': refresh ?? 'refresh-$token',
  'data': selfUserJson(),
};
