// GENERATED CODE. Do not edit by hand.

// Internal and never exported; spec descriptions are not copied.
// ignore_for_file: public_member_api_docs

import 'models.dart';

class PostAuthSignupBody {
  const PostAuthSignupBody({
    required this.name,
    required this.email,
    required this.password,
  });

  factory PostAuthSignupBody.fromJson(Map<String, Object?> json) =>
      PostAuthSignupBody(
        name: json['name'] as String,
        email: json['email'] as String,
        password: json['password'] as String,
      );

  final String name;

  final String email;

  final String password;

  Map<String, Object?> toJson() => {
    'name': name,
    'email': email,
    'password': password,
  };
}

class PostAuthSignupResponse {
  const PostAuthSignupResponse({
    required this.success,
    required this.token,
    required this.refreshToken,
    required this.data,
  });

  factory PostAuthSignupResponse.fromJson(Map<String, Object?> json) =>
      PostAuthSignupResponse(
        success: json['success'] as bool,
        token: json['token'] as String,
        refreshToken: json['refresh_token'] as String,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final String token;

  final String refreshToken;

  final SelfUser data;

  Map<String, Object?> toJson() => {
    'success': success,
    'token': token,
    'refresh_token': refreshToken,
    'data': data.toJson(),
  };
}

class PostAuthLoginBody {
  const PostAuthLoginBody({required this.email, required this.password});

  factory PostAuthLoginBody.fromJson(Map<String, Object?> json) =>
      PostAuthLoginBody(
        email: json['email'] as String,
        password: json['password'] as String,
      );

  final String email;

  final String password;

  Map<String, Object?> toJson() => {'email': email, 'password': password};
}

class PostAuthLoginResponse {
  const PostAuthLoginResponse({
    required this.success,
    required this.token,
    required this.refreshToken,
    required this.data,
  });

  factory PostAuthLoginResponse.fromJson(Map<String, Object?> json) =>
      PostAuthLoginResponse(
        success: json['success'] as bool,
        token: json['token'] as String,
        refreshToken: json['refresh_token'] as String,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final String token;

  final String refreshToken;

  final SelfUser data;

  Map<String, Object?> toJson() => {
    'success': success,
    'token': token,
    'refresh_token': refreshToken,
    'data': data.toJson(),
  };
}

class GetAuthMeResponse {
  const GetAuthMeResponse({required this.success, required this.data});

  factory GetAuthMeResponse.fromJson(Map<String, Object?> json) =>
      GetAuthMeResponse(
        success: json['success'] as bool,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final SelfUser data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class GetAuthMeSiteResponse {
  const GetAuthMeSiteResponse({required this.success, required this.data});

  factory GetAuthMeSiteResponse.fromJson(Map<String, Object?> json) =>
      GetAuthMeSiteResponse(
        success: json['success'] as bool,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final SelfUser data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class PostAuthRefreshBody {
  const PostAuthRefreshBody({required this.refreshToken});

  factory PostAuthRefreshBody.fromJson(Map<String, Object?> json) =>
      PostAuthRefreshBody(refreshToken: json['refresh_token'] as String);

  final String refreshToken;

  Map<String, Object?> toJson() => {'refresh_token': refreshToken};
}

class PostAuthRefreshResponse {
  const PostAuthRefreshResponse({
    required this.success,
    required this.token,
    required this.refreshToken,
  });

  factory PostAuthRefreshResponse.fromJson(Map<String, Object?> json) =>
      PostAuthRefreshResponse(
        success: json['success'] as bool,
        token: json['token'] as String,
        refreshToken: json['refresh_token'] as String,
      );

  final bool success;

  final String token;

  final String refreshToken;

  Map<String, Object?> toJson() => {
    'success': success,
    'token': token,
    'refresh_token': refreshToken,
  };
}

class PostAuthLogoutResponse {
  const PostAuthLogoutResponse({required this.success});

  factory PostAuthLogoutResponse.fromJson(Map<String, Object?> json) =>
      PostAuthLogoutResponse(success: json['success'] as bool);

  final bool success;

  Map<String, Object?> toJson() => {'success': success};
}

class PutProfileUpdateBody {
  const PutProfileUpdateBody({
    this.name,
    this.email,
    this.username,
    this.currentPassword,
    this.newPassword,
    this.newPasswordConfirmation,
  });

  factory PutProfileUpdateBody.fromJson(Map<String, Object?> json) =>
      PutProfileUpdateBody(
        name: json['name'] as String?,
        email: json['email'] as String?,
        username: json['username'] as String?,
        currentPassword: json['current_password'] as String?,
        newPassword: json['new_password'] as String?,
        newPasswordConfirmation: json['new_password_confirmation'] as String?,
      );

  final String? name;

  final String? email;

  final String? username;

  final String? currentPassword;

  final String? newPassword;

  final String? newPasswordConfirmation;

  Map<String, Object?> toJson() => {
    'name': ?name,
    'email': ?email,
    'username': ?username,
    'current_password': ?currentPassword,
    'new_password': ?newPassword,
    'new_password_confirmation': ?newPasswordConfirmation,
  };
}

class PutProfileUpdateResponse {
  const PutProfileUpdateResponse({required this.success, required this.data});

  factory PutProfileUpdateResponse.fromJson(Map<String, Object?> json) =>
      PutProfileUpdateResponse(
        success: json['success'] as bool,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final SelfUser data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class GetProfileUsernameCheckResponse {
  const GetProfileUsernameCheckResponse({
    required this.success,
    required this.available,
    required this.normalized,
    required this.reason,
  });

  factory GetProfileUsernameCheckResponse.fromJson(Map<String, Object?> json) =>
      GetProfileUsernameCheckResponse(
        success: json['success'] as bool,
        available: json['available'] as bool,
        normalized: json['normalized'] as String?,
        reason: json['reason'] as String?,
      );

  final bool success;

  final bool available;

  final String? normalized;

  final String? reason;

  Map<String, Object?> toJson() => {
    'success': success,
    'available': available,
    'normalized': normalized,
    'reason': reason,
  };
}

class PutAvatarUploadResponse {
  const PutAvatarUploadResponse({required this.success, required this.data});

  factory PutAvatarUploadResponse.fromJson(Map<String, Object?> json) =>
      PutAvatarUploadResponse(
        success: json['success'] as bool,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final SelfUser data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class DeleteAvatarDeleteResponse {
  const DeleteAvatarDeleteResponse({required this.success, required this.data});

  factory DeleteAvatarDeleteResponse.fromJson(Map<String, Object?> json) =>
      DeleteAvatarDeleteResponse(
        success: json['success'] as bool,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final SelfUser data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

enum GetAppSocialAuthStartMode {
  app('app'),

  /// A value this version does not know.
  unknown(null);

  const GetAppSocialAuthStartMode(this.value);

  factory GetAppSocialAuthStartMode.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

enum GetAppSocialAuthStartCodeChallengeMethod {
  s256('S256'),

  /// A value this version does not know.
  unknown(null);

  const GetAppSocialAuthStartCodeChallengeMethod(this.value);

  factory GetAppSocialAuthStartCodeChallengeMethod.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

class PostAuthTokenBody {
  const PostAuthTokenBody({required this.code, required this.codeVerifier});

  factory PostAuthTokenBody.fromJson(Map<String, Object?> json) =>
      PostAuthTokenBody(
        code: json['code'] as String,
        codeVerifier: json['code_verifier'] as String,
      );

  final String code;

  final String codeVerifier;

  Map<String, Object?> toJson() => {
    'code': code,
    'code_verifier': codeVerifier,
  };
}

class PostAuthTokenResponse {
  const PostAuthTokenResponse({
    required this.success,
    required this.token,
    required this.refreshToken,
    required this.data,
  });

  factory PostAuthTokenResponse.fromJson(Map<String, Object?> json) =>
      PostAuthTokenResponse(
        success: json['success'] as bool,
        token: json['token'] as String,
        refreshToken: json['refresh_token'] as String,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final String token;

  final String refreshToken;

  final SelfUser data;

  Map<String, Object?> toJson() => {
    'success': success,
    'token': token,
    'refresh_token': refreshToken,
    'data': data.toJson(),
  };
}

class GetTopicSummaryResponse {
  const GetTopicSummaryResponse({required this.success, required this.data});

  factory GetTopicSummaryResponse.fromJson(Map<String, Object?> json) =>
      GetTopicSummaryResponse(
        success: json['success'] as bool,
        data: (json['data'] as List<Object?>)
            .map((e) => TopicSummary.fromJson(e as Map<String, Object?>))
            .toList(),
      );

  final bool success;

  final List<TopicSummary> data;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.map((e) => e.toJson()).toList(),
  };
}

class GetCommentListResponse {
  const GetCommentListResponse({
    required this.success,
    required this.data,
    required this.meta,
    this.site,
    this.topic,
    this.viewer,
    this.realtime,
    this.notifications,
  });

  factory GetCommentListResponse.fromJson(Map<String, Object?> json) =>
      GetCommentListResponse(
        success: json['success'] as bool,
        data: (json['data'] as List<Object?>)
            .map(
              (e) => GetCommentListResponseDataItem.fromJson(
                e as Map<String, Object?>,
              ),
            )
            .toList(),
        meta: CursorMeta.fromJson(json['meta'] as Map<String, Object?>),
        site: json['site'],
        topic: json['topic'] == null
            ? null
            : Topic.fromJson(json['topic'] as Map<String, Object?>),
        viewer: json['viewer'] == null
            ? null
            : SelfUser.fromJson(json['viewer'] as Map<String, Object?>),
        realtime: json['realtime'] == null
            ? null
            : GetCommentListResponseRealtime.fromJson(
                json['realtime'] as Map<String, Object?>,
              ),
        notifications: json['notifications'] == null
            ? null
            : NotificationSummary.fromJson(
                json['notifications'] as Map<String, Object?>,
              ),
      );

  final bool success;

  final List<GetCommentListResponseDataItem> data;

  final CursorMeta meta;

  final Object? site;

  final Topic? topic;

  final SelfUser? viewer;

  final GetCommentListResponseRealtime? realtime;

  final NotificationSummary? notifications;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.map((e) => e.toJson()).toList(),
    'meta': meta.toJson(),
    'site': ?site,
    'topic': ?topic?.toJson(),
    'viewer': ?viewer?.toJson(),
    'realtime': ?realtime?.toJson(),
    'notifications': ?notifications?.toJson(),
  };
}

class GetCommentListResponseDataItem extends Comment {
  const GetCommentListResponseDataItem({
    required super.uuid,
    required super.body,
    required super.status,
    super.user,
    required super.parent,
    super.repliesCount,
    required super.votes,
    required super.isPinned,
    required super.isEdited,
    required super.isDeleted,
    required super.createdAt,
    this.replies,
  });

  factory GetCommentListResponseDataItem.fromJson(Map<String, Object?> json) =>
      GetCommentListResponseDataItem(
        uuid: json['uuid'] as String,
        body: json['body'] as String?,
        status: CommentStatus.fromJson(json['status']),
        user: json['user'] == null
            ? null
            : CommentAuthor.fromJson(json['user'] as Map<String, Object?>),
        parent: json['parent'] as String?,
        repliesCount: (json['replies_count'] as num?)?.toInt(),
        votes: Votes.fromJson(json['votes'] as Map<String, Object?>),
        isPinned: json['is_pinned'] as bool,
        isEdited: json['is_edited'] as bool,
        isDeleted: json['is_deleted'] as bool,
        createdAt: DateTime.parse(json['created_at'] as String),
        replies: (json['replies'] as List<Object?>?)
            ?.map((e) => PreloadedComment.fromJson(e as Map<String, Object?>))
            .toList(),
      );

  final List<PreloadedComment>? replies;

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'replies': ?replies?.map((e) => e.toJson()).toList(),
  };
}

class GetCommentListResponseRealtime {
  const GetCommentListResponseRealtime({
    required this.mode,
    required this.pollIntervalMs,
    this.ticket,
  });

  factory GetCommentListResponseRealtime.fromJson(Map<String, Object?> json) =>
      GetCommentListResponseRealtime(
        mode: GetCommentListResponseRealtimeMode.fromJson(json['mode']),
        pollIntervalMs: (json['poll_interval_ms'] as num).toInt(),
        ticket: json['ticket'] as String?,
      );

  final GetCommentListResponseRealtimeMode mode;

  final int pollIntervalMs;

  final String? ticket;

  Map<String, Object?> toJson() => {
    'mode': mode.toJson(),
    'poll_interval_ms': pollIntervalMs,
    'ticket': ?ticket,
  };
}

enum GetCommentListResponseRealtimeMode {
  websocket('websocket'),
  polling('polling'),

  /// A value this version does not know.
  unknown(null);

  const GetCommentListResponseRealtimeMode(this.value);

  factory GetCommentListResponseRealtimeMode.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

class PostCommentCreateBody {
  const PostCommentCreateBody({
    required this.body,
    this.parentUuid,
    this.authorName,
    this.authorEmail,
    this.pageTitle,
    this.pageUrl,
    this.pageDesc,
  });

  factory PostCommentCreateBody.fromJson(Map<String, Object?> json) =>
      PostCommentCreateBody(
        body: json['body'] as String,
        parentUuid: json['parent_uuid'] as String?,
        authorName: json['author_name'] as String?,
        authorEmail: json['author_email'] as String?,
        pageTitle: json['page_title'] as String?,
        pageUrl: json['page_url'] as String?,
        pageDesc: json['page_desc'] as String?,
      );

  final String body;

  final String? parentUuid;

  final String? authorName;

  final String? authorEmail;

  final String? pageTitle;

  final String? pageUrl;

  final String? pageDesc;

  Map<String, Object?> toJson() => {
    'body': body,
    'parent_uuid': ?parentUuid,
    'author_name': ?authorName,
    'author_email': ?authorEmail,
    'page_title': ?pageTitle,
    'page_url': ?pageUrl,
    'page_desc': ?pageDesc,
  };
}

class PostCommentCreateResponse {
  const PostCommentCreateResponse({
    required this.success,
    required this.data,
    this.topic,
  });

  factory PostCommentCreateResponse.fromJson(Map<String, Object?> json) =>
      PostCommentCreateResponse(
        success: json['success'] as bool,
        data: Comment.fromJson(json['data'] as Map<String, Object?>),
        topic: json['topic'] == null
            ? null
            : Topic.fromJson(json['topic'] as Map<String, Object?>),
      );

  final bool success;

  final Comment data;

  final Topic? topic;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.toJson(),
    'topic': ?topic?.toJson(),
  };
}

class GetUserListResponse {
  const GetUserListResponse({
    required this.success,
    required this.data,
    required this.meta,
  });

  factory GetUserListResponse.fromJson(Map<String, Object?> json) =>
      GetUserListResponse(
        success: json['success'] as bool,
        data: (json['data'] as List<Object?>)
            .map((e) => User.fromJson(e as Map<String, Object?>))
            .toList(),
        meta: PageMeta.fromJson(json['meta'] as Map<String, Object?>),
      );

  final bool success;

  final List<User> data;

  final PageMeta meta;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.map((e) => e.toJson()).toList(),
    'meta': meta.toJson(),
  };
}

class GetUserCommentsListResponse {
  const GetUserCommentsListResponse({
    required this.success,
    required this.data,
    required this.meta,
  });

  factory GetUserCommentsListResponse.fromJson(Map<String, Object?> json) =>
      GetUserCommentsListResponse(
        success: json['success'] as bool,
        data: GetUserCommentsListResponseData.fromJson(
          json['data'] as Map<String, Object?>,
        ),
        meta: CursorMeta.fromJson(json['meta'] as Map<String, Object?>),
      );

  final bool success;

  final GetUserCommentsListResponseData data;

  final CursorMeta meta;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.toJson(),
    'meta': meta.toJson(),
  };
}

class GetUserCommentsListResponseData {
  const GetUserCommentsListResponseData({
    required this.user,
    required this.comments,
  });

  factory GetUserCommentsListResponseData.fromJson(Map<String, Object?> json) =>
      GetUserCommentsListResponseData(
        user: GetUserCommentsListResponseDataUser.fromJson(
          json['user'] as Map<String, Object?>,
        ),
        comments: (json['comments'] as List<Object?>)
            .map(
              (e) => GetUserCommentsListResponseDataCommentsItem.fromJson(
                e as Map<String, Object?>,
              ),
            )
            .toList(),
      );

  final GetUserCommentsListResponseDataUser user;

  final List<GetUserCommentsListResponseDataCommentsItem> comments;

  Map<String, Object?> toJson() => {
    'user': user.toJson(),
    'comments': comments.map((e) => e.toJson()).toList(),
  };
}

class GetUserCommentsListResponseDataUser extends User {
  const GetUserCommentsListResponseDataUser({
    required super.uuid,
    required super.name,
    required super.username,
    required super.isModerator,
    super.avatarSmallUrl,
    super.avatarMediumUrl,
    required this.commentsCount,
  });

  factory GetUserCommentsListResponseDataUser.fromJson(
    Map<String, Object?> json,
  ) => GetUserCommentsListResponseDataUser(
    uuid: json['uuid'] as String?,
    name: json['name'] as String?,
    username: json['username'] as String?,
    isModerator: json['is_moderator'] as bool,
    avatarSmallUrl: json['avatar_small_url'] as String?,
    avatarMediumUrl: json['avatar_medium_url'] as String?,
    commentsCount: (json['comments_count'] as num).toInt(),
  );

  final int commentsCount;

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'comments_count': commentsCount,
  };
}

class GetUserCommentsListResponseDataCommentsItem extends Comment {
  const GetUserCommentsListResponseDataCommentsItem({
    required super.uuid,
    required super.body,
    required super.status,
    super.user,
    required super.parent,
    super.repliesCount,
    required super.votes,
    required super.isPinned,
    required super.isEdited,
    required super.isDeleted,
    required super.createdAt,
    required this.topic,
    required this.url,
  });

  factory GetUserCommentsListResponseDataCommentsItem.fromJson(
    Map<String, Object?> json,
  ) => GetUserCommentsListResponseDataCommentsItem(
    uuid: json['uuid'] as String,
    body: json['body'] as String?,
    status: CommentStatus.fromJson(json['status']),
    user: json['user'] == null
        ? null
        : CommentAuthor.fromJson(json['user'] as Map<String, Object?>),
    parent: json['parent'] as String?,
    repliesCount: (json['replies_count'] as num?)?.toInt(),
    votes: Votes.fromJson(json['votes'] as Map<String, Object?>),
    isPinned: json['is_pinned'] as bool,
    isEdited: json['is_edited'] as bool,
    isDeleted: json['is_deleted'] as bool,
    createdAt: DateTime.parse(json['created_at'] as String),
    topic: json['topic'] == null
        ? null
        : GetUserCommentsListResponseDataCommentsItemTopic.fromJson(
            json['topic'] as Map<String, Object?>,
          ),
    url: json['url'] as String?,
  );

  final GetUserCommentsListResponseDataCommentsItemTopic? topic;

  final String? url;

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'topic': topic?.toJson(),
    'url': url,
  };
}

class GetUserCommentsListResponseDataCommentsItemTopic {
  const GetUserCommentsListResponseDataCommentsItemTopic({
    required this.identifier,
    required this.title,
    required this.url,
  });

  factory GetUserCommentsListResponseDataCommentsItemTopic.fromJson(
    Map<String, Object?> json,
  ) => GetUserCommentsListResponseDataCommentsItemTopic(
    identifier: json['identifier'] as String?,
    title: json['title'] as String?,
    url: json['url'] as String?,
  );

  final String? identifier;

  final String? title;

  final String? url;

  Map<String, Object?> toJson() => {
    'identifier': identifier,
    'title': title,
    'url': url,
  };
}

class GetCommentFetchResponse {
  const GetCommentFetchResponse({
    required this.success,
    required this.data,
    required this.meta,
  });

  factory GetCommentFetchResponse.fromJson(Map<String, Object?> json) =>
      GetCommentFetchResponse(
        success: json['success'] as bool,
        data: GetCommentFetchResponseData.fromJson(
          json['data'] as Map<String, Object?>,
        ),
        meta: CursorMeta.fromJson(json['meta'] as Map<String, Object?>),
      );

  final bool success;

  final GetCommentFetchResponseData data;

  final CursorMeta meta;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.toJson(),
    'meta': meta.toJson(),
  };
}

class GetCommentFetchResponseData extends Comment {
  const GetCommentFetchResponseData({
    required super.uuid,
    required super.body,
    required super.status,
    super.user,
    required super.parent,
    super.repliesCount,
    required super.votes,
    required super.isPinned,
    required super.isEdited,
    required super.isDeleted,
    required super.createdAt,
    required this.replies,
  });

  factory GetCommentFetchResponseData.fromJson(Map<String, Object?> json) =>
      GetCommentFetchResponseData(
        uuid: json['uuid'] as String,
        body: json['body'] as String?,
        status: CommentStatus.fromJson(json['status']),
        user: json['user'] == null
            ? null
            : CommentAuthor.fromJson(json['user'] as Map<String, Object?>),
        parent: json['parent'] as String?,
        repliesCount: (json['replies_count'] as num?)?.toInt(),
        votes: Votes.fromJson(json['votes'] as Map<String, Object?>),
        isPinned: json['is_pinned'] as bool,
        isEdited: json['is_edited'] as bool,
        isDeleted: json['is_deleted'] as bool,
        createdAt: DateTime.parse(json['created_at'] as String),
        replies: (json['replies'] as List<Object?>)
            .map((e) => Comment.fromJson(e as Map<String, Object?>))
            .toList(),
      );

  final List<Comment> replies;

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'replies': replies.map((e) => e.toJson()).toList(),
  };
}

class PutCommentEditBody {
  const PutCommentEditBody({required this.body});

  factory PutCommentEditBody.fromJson(Map<String, Object?> json) =>
      PutCommentEditBody(body: json['body'] as String);

  final String body;

  Map<String, Object?> toJson() => {'body': body};
}

class PutCommentEditResponse {
  const PutCommentEditResponse({required this.success, required this.data});

  factory PutCommentEditResponse.fromJson(Map<String, Object?> json) =>
      PutCommentEditResponse(
        success: json['success'] as bool,
        data: Comment.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final Comment data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class DeleteCommentDeleteResponse {
  const DeleteCommentDeleteResponse({
    required this.success,
    required this.data,
  });

  factory DeleteCommentDeleteResponse.fromJson(Map<String, Object?> json) =>
      DeleteCommentDeleteResponse(
        success: json['success'] as bool,
        data: DeleteCommentDeleteResponseData.fromJson(
          json['data'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final DeleteCommentDeleteResponseData data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class DeleteCommentDeleteResponseData {
  const DeleteCommentDeleteResponseData({
    required this.uuid,
    required this.isDeleted,
  });

  factory DeleteCommentDeleteResponseData.fromJson(Map<String, Object?> json) =>
      DeleteCommentDeleteResponseData(
        uuid: json['uuid'] as String,
        isDeleted: json['is_deleted'] as bool,
      );

  final String uuid;

  final bool isDeleted;

  Map<String, Object?> toJson() => {'uuid': uuid, 'is_deleted': isDeleted};
}

class GetCommentRepliesListResponse {
  const GetCommentRepliesListResponse({
    required this.success,
    required this.data,
    required this.meta,
  });

  factory GetCommentRepliesListResponse.fromJson(Map<String, Object?> json) =>
      GetCommentRepliesListResponse(
        success: json['success'] as bool,
        data: (json['data'] as List<Object?>)
            .map((e) => Comment.fromJson(e as Map<String, Object?>))
            .toList(),
        meta: CursorMeta.fromJson(json['meta'] as Map<String, Object?>),
      );

  final bool success;

  final List<Comment> data;

  final CursorMeta meta;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.map((e) => e.toJson()).toList(),
    'meta': meta.toJson(),
  };
}

class PostCommentBatchBody {
  const PostCommentBatchBody({required this.uuids});

  factory PostCommentBatchBody.fromJson(Map<String, Object?> json) =>
      PostCommentBatchBody(
        uuids: (json['uuids'] as List<Object?>)
            .map((e) => e as String)
            .toList(),
      );

  final List<String> uuids;

  Map<String, Object?> toJson() => {'uuids': uuids};
}

class PostCommentBatchResponse {
  const PostCommentBatchResponse({
    required this.success,
    required this.data,
    required this.meta,
  });

  factory PostCommentBatchResponse.fromJson(Map<String, Object?> json) =>
      PostCommentBatchResponse(
        success: json['success'] as bool,
        data: (json['data'] as List<Object?>)
            .map((e) => Comment.fromJson(e as Map<String, Object?>))
            .toList(),
        meta: PostCommentBatchResponseMeta.fromJson(
          json['meta'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final List<Comment> data;

  final PostCommentBatchResponseMeta meta;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.map((e) => e.toJson()).toList(),
    'meta': meta.toJson(),
  };
}

class PostCommentBatchResponseMeta {
  const PostCommentBatchResponseMeta({
    required this.total,
    required this.missing,
  });

  factory PostCommentBatchResponseMeta.fromJson(Map<String, Object?> json) =>
      PostCommentBatchResponseMeta(
        total: (json['total'] as num).toInt(),
        missing: (json['missing'] as List<Object?>)
            .map((e) => e as String)
            .toList(),
      );

  final int total;

  final List<String> missing;

  Map<String, Object?> toJson() => {'total': total, 'missing': missing};
}

class DeleteCommentUnpinResponse {
  const DeleteCommentUnpinResponse({required this.success, required this.data});

  factory DeleteCommentUnpinResponse.fromJson(Map<String, Object?> json) =>
      DeleteCommentUnpinResponse(
        success: json['success'] as bool,
        data: DeleteCommentUnpinResponseData.fromJson(
          json['data'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final DeleteCommentUnpinResponseData data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class DeleteCommentUnpinResponseData {
  const DeleteCommentUnpinResponseData({
    required this.uuid,
    required this.isPinned,
  });

  factory DeleteCommentUnpinResponseData.fromJson(Map<String, Object?> json) =>
      DeleteCommentUnpinResponseData(
        uuid: json['uuid'] as String,
        isPinned: json['is_pinned'] as bool,
      );

  final String uuid;

  final bool isPinned;

  Map<String, Object?> toJson() => {'uuid': uuid, 'is_pinned': isPinned};
}

class PatchCommentPinResponse {
  const PatchCommentPinResponse({required this.success, required this.data});

  factory PatchCommentPinResponse.fromJson(Map<String, Object?> json) =>
      PatchCommentPinResponse(
        success: json['success'] as bool,
        data: PatchCommentPinResponseData.fromJson(
          json['data'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final PatchCommentPinResponseData data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class PatchCommentPinResponseData {
  const PatchCommentPinResponseData({
    required this.uuid,
    required this.isPinned,
  });

  factory PatchCommentPinResponseData.fromJson(Map<String, Object?> json) =>
      PatchCommentPinResponseData(
        uuid: json['uuid'] as String,
        isPinned: json['is_pinned'] as bool,
      );

  final String uuid;

  final bool isPinned;

  Map<String, Object?> toJson() => {'uuid': uuid, 'is_pinned': isPinned};
}

class GetVoteListResponse {
  const GetVoteListResponse({
    required this.success,
    required this.data,
    required this.meta,
  });

  factory GetVoteListResponse.fromJson(Map<String, Object?> json) =>
      GetVoteListResponse(
        success: json['success'] as bool,
        data: (json['data'] as List<Object?>)
            .map((e) => User.fromJson(e as Map<String, Object?>))
            .toList(),
        meta: CursorMeta.fromJson(json['meta'] as Map<String, Object?>),
      );

  final bool success;

  final List<User> data;

  final CursorMeta meta;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.map((e) => e.toJson()).toList(),
    'meta': meta.toJson(),
  };
}

class PostVoteCreateBody {
  const PostVoteCreateBody({required this.value});

  factory PostVoteCreateBody.fromJson(Map<String, Object?> json) =>
      PostVoteCreateBody(value: (json['value'] as num).toInt());

  final int value;

  Map<String, Object?> toJson() => {'value': value};
}

class PostVoteCreateResponse {
  const PostVoteCreateResponse({required this.success, required this.data});

  factory PostVoteCreateResponse.fromJson(Map<String, Object?> json) =>
      PostVoteCreateResponse(
        success: json['success'] as bool,
        data: PostVoteCreateResponseData.fromJson(
          json['data'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final PostVoteCreateResponseData data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class PostVoteCreateResponseData {
  const PostVoteCreateResponseData({required this.uuid, required this.votes});

  factory PostVoteCreateResponseData.fromJson(Map<String, Object?> json) =>
      PostVoteCreateResponseData(
        uuid: json['uuid'] as String,
        votes: Votes.fromJson(json['votes'] as Map<String, Object?>),
      );

  final String uuid;

  final Votes votes;

  Map<String, Object?> toJson() => {'uuid': uuid, 'votes': votes.toJson()};
}

class DeleteVoteDeleteResponse {
  const DeleteVoteDeleteResponse({required this.success, required this.data});

  factory DeleteVoteDeleteResponse.fromJson(Map<String, Object?> json) =>
      DeleteVoteDeleteResponse(
        success: json['success'] as bool,
        data: DeleteVoteDeleteResponseData.fromJson(
          json['data'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final DeleteVoteDeleteResponseData data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class DeleteVoteDeleteResponseData {
  const DeleteVoteDeleteResponseData({required this.uuid, required this.votes});

  factory DeleteVoteDeleteResponseData.fromJson(Map<String, Object?> json) =>
      DeleteVoteDeleteResponseData(
        uuid: json['uuid'] as String,
        votes: Votes.fromJson(json['votes'] as Map<String, Object?>),
      );

  final String uuid;

  final Votes votes;

  Map<String, Object?> toJson() => {'uuid': uuid, 'votes': votes.toJson()};
}

class PostReportCreateBody {
  const PostReportCreateBody({required this.reason, this.details});

  factory PostReportCreateBody.fromJson(Map<String, Object?> json) =>
      PostReportCreateBody(
        reason: PostReportCreateBodyReason.fromJson(json['reason']),
        details: json['details'] as String?,
      );

  final PostReportCreateBodyReason reason;

  final String? details;

  Map<String, Object?> toJson() => {
    'reason': reason.toJson(),
    'details': ?details,
  };
}

enum PostReportCreateBodyReason {
  spam('spam'),
  abuse('abuse'),
  hate('hate'),
  inappropriate('inappropriate'),
  misinfo('misinfo'),
  offtopic('offtopic'),
  impersonation('impersonation'),
  privacy('privacy'),
  copyright('copyright'),
  selfharm('selfharm'),
  illegal('illegal'),
  cse('cse'),
  other('other'),

  /// A value this version does not know.
  unknown(null);

  const PostReportCreateBodyReason(this.value);

  factory PostReportCreateBodyReason.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

class PostReportCreateResponse {
  const PostReportCreateResponse({required this.success, required this.data});

  factory PostReportCreateResponse.fromJson(Map<String, Object?> json) =>
      PostReportCreateResponse(
        success: json['success'] as bool,
        data: PostReportCreateResponseData.fromJson(
          json['data'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final PostReportCreateResponseData data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class PostReportCreateResponseData {
  const PostReportCreateResponseData({
    required this.uuid,
    required this.report,
  });

  factory PostReportCreateResponseData.fromJson(Map<String, Object?> json) =>
      PostReportCreateResponseData(
        uuid: json['uuid'] as String,
        report: PostReportCreateResponseDataReport.fromJson(
          json['report'] as Map<String, Object?>,
        ),
      );

  final String uuid;

  final PostReportCreateResponseDataReport report;

  Map<String, Object?> toJson() => {'uuid': uuid, 'report': report.toJson()};
}

class PostReportCreateResponseDataReport {
  const PostReportCreateResponseDataReport({
    required this.reason,
    required this.details,
    required this.createdAt,
  });

  factory PostReportCreateResponseDataReport.fromJson(
    Map<String, Object?> json,
  ) => PostReportCreateResponseDataReport(
    reason: json['reason'] as String,
    details: json['details'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  final String reason;

  final String? details;

  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'reason': reason,
    'details': details,
    'created_at': createdAt.toIso8601String(),
  };
}

class PatchCommentModerateBody {
  const PatchCommentModerateBody({required this.status, this.reason});

  factory PatchCommentModerateBody.fromJson(Map<String, Object?> json) =>
      PatchCommentModerateBody(
        status: PatchCommentModerateBodyStatus.fromJson(json['status']),
        reason: json['reason'] as String?,
      );

  final PatchCommentModerateBodyStatus status;

  final String? reason;

  Map<String, Object?> toJson() => {
    'status': status.toJson(),
    'reason': ?reason,
  };
}

enum PatchCommentModerateBodyStatus {
  approved('approved'),
  rejected('rejected'),

  /// A value this version does not know.
  unknown(null);

  const PatchCommentModerateBodyStatus(this.value);

  factory PatchCommentModerateBodyStatus.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

class PatchCommentModerateResponse {
  const PatchCommentModerateResponse({
    required this.success,
    required this.data,
  });

  factory PatchCommentModerateResponse.fromJson(Map<String, Object?> json) =>
      PatchCommentModerateResponse(
        success: json['success'] as bool,
        data: Comment.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final Comment data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class PostImageUploadResponse {
  const PostImageUploadResponse({required this.success, required this.data});

  factory PostImageUploadResponse.fromJson(Map<String, Object?> json) =>
      PostImageUploadResponse(
        success: json['success'] as bool,
        data: Image.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final Image data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class PostAuthSSOBody {
  const PostAuthSSOBody({required this.sso});

  factory PostAuthSSOBody.fromJson(Map<String, Object?> json) =>
      PostAuthSSOBody(sso: json['sso'] as String);

  final String sso;

  Map<String, Object?> toJson() => {'sso': sso};
}

class PostAuthSSOResponse {
  const PostAuthSSOResponse({
    required this.success,
    required this.token,
    required this.refreshToken,
    required this.data,
  });

  factory PostAuthSSOResponse.fromJson(Map<String, Object?> json) =>
      PostAuthSSOResponse(
        success: json['success'] as bool,
        token: json['token'] as String,
        refreshToken: json['refresh_token'] as String,
        data: SelfUser.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final String token;

  final String refreshToken;

  final SelfUser data;

  Map<String, Object?> toJson() => {
    'success': success,
    'token': token,
    'refresh_token': refreshToken,
    'data': data.toJson(),
  };
}

class GetNotificationListResponse {
  const GetNotificationListResponse({
    required this.success,
    required this.data,
    required this.meta,
  });

  factory GetNotificationListResponse.fromJson(Map<String, Object?> json) =>
      GetNotificationListResponse(
        success: json['success'] as bool,
        data: (json['data'] as List<Object?>)
            .map((e) => Notification.fromJson(e as Map<String, Object?>))
            .toList(),
        meta: GetNotificationListResponseMeta.fromJson(
          json['meta'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final List<Notification> data;

  final GetNotificationListResponseMeta meta;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.map((e) => e.toJson()).toList(),
    'meta': meta.toJson(),
  };
}

class GetNotificationListResponseMeta extends CursorMeta {
  const GetNotificationListResponseMeta({
    required super.nextCursor,
    required super.hasMore,
    super.total,
    required this.unreadTotal,
  });

  factory GetNotificationListResponseMeta.fromJson(Map<String, Object?> json) =>
      GetNotificationListResponseMeta(
        nextCursor: json['next_cursor'] as String?,
        hasMore: json['has_more'] as bool,
        total: (json['total'] as num?)?.toInt(),
        unreadTotal: (json['unread_total'] as num).toInt(),
      );

  final int unreadTotal;

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'unread_total': unreadTotal,
  };
}

class PostNotificationReadResponse {
  const PostNotificationReadResponse({
    required this.success,
    required this.data,
  });

  factory PostNotificationReadResponse.fromJson(Map<String, Object?> json) =>
      PostNotificationReadResponse(
        success: json['success'] as bool,
        data: Notification.fromJson(json['data'] as Map<String, Object?>),
      );

  final bool success;

  final Notification data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}

class PostNotificationReadAllResponse {
  const PostNotificationReadAllResponse({
    required this.success,
    required this.meta,
  });

  factory PostNotificationReadAllResponse.fromJson(Map<String, Object?> json) =>
      PostNotificationReadAllResponse(
        success: json['success'] as bool,
        meta: PostNotificationReadAllResponseMeta.fromJson(
          json['meta'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final PostNotificationReadAllResponseMeta meta;

  Map<String, Object?> toJson() => {'success': success, 'meta': meta.toJson()};
}

class PostNotificationReadAllResponseMeta extends NotificationSummary {
  const PostNotificationReadAllResponseMeta({
    required super.unreadTotal,
    required this.updated,
  });

  factory PostNotificationReadAllResponseMeta.fromJson(
    Map<String, Object?> json,
  ) => PostNotificationReadAllResponseMeta(
    unreadTotal: (json['unread_total'] as num).toInt(),
    updated: (json['updated'] as num).toInt(),
  );

  final int updated;

  @override
  Map<String, Object?> toJson() => {...super.toJson(), 'updated': updated};
}

class PostNotificationReadManyBody {
  const PostNotificationReadManyBody({required this.ids});

  factory PostNotificationReadManyBody.fromJson(Map<String, Object?> json) =>
      PostNotificationReadManyBody(
        ids: (json['ids'] as List<Object?>)
            .map((e) => (e as num).toInt())
            .toList(),
      );

  final List<int> ids;

  Map<String, Object?> toJson() => {'ids': ids};
}

class PostNotificationReadManyResponse {
  const PostNotificationReadManyResponse({
    required this.success,
    required this.data,
    required this.meta,
  });

  factory PostNotificationReadManyResponse.fromJson(
    Map<String, Object?> json,
  ) => PostNotificationReadManyResponse(
    success: json['success'] as bool,
    data: (json['data'] as List<Object?>)
        .map((e) => Notification.fromJson(e as Map<String, Object?>))
        .toList(),
    meta: PostNotificationReadManyResponseMeta.fromJson(
      json['meta'] as Map<String, Object?>,
    ),
  );

  final bool success;

  final List<Notification> data;

  final PostNotificationReadManyResponseMeta meta;

  Map<String, Object?> toJson() => {
    'success': success,
    'data': data.map((e) => e.toJson()).toList(),
    'meta': meta.toJson(),
  };
}

class PostNotificationReadManyResponseMeta extends NotificationSummary {
  const PostNotificationReadManyResponseMeta({
    required super.unreadTotal,
    required this.updated,
  });

  factory PostNotificationReadManyResponseMeta.fromJson(
    Map<String, Object?> json,
  ) => PostNotificationReadManyResponseMeta(
    unreadTotal: (json['unread_total'] as num).toInt(),
    updated: (json['updated'] as num).toInt(),
  );

  final int updated;

  @override
  Map<String, Object?> toJson() => {...super.toJson(), 'updated': updated};
}

class GetNotificationSummaryResponse {
  const GetNotificationSummaryResponse({
    required this.success,
    required this.data,
  });

  factory GetNotificationSummaryResponse.fromJson(Map<String, Object?> json) =>
      GetNotificationSummaryResponse(
        success: json['success'] as bool,
        data: NotificationSummary.fromJson(
          json['data'] as Map<String, Object?>,
        ),
      );

  final bool success;

  final NotificationSummary data;

  Map<String, Object?> toJson() => {'success': success, 'data': data.toJson()};
}
