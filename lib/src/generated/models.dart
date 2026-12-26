// GENERATED CODE. Do not edit by hand.

// Internal and never exported; spec descriptions are not copied.
// ignore_for_file: public_member_api_docs

class Comment {
  const Comment({
    required this.uuid,
    required this.body,
    required this.status,
    this.user,
    required this.parent,
    this.repliesCount,
    required this.votes,
    required this.isPinned,
    required this.isEdited,
    required this.isDeleted,
    required this.createdAt,
  });

  factory Comment.fromJson(Map<String, Object?> json) => Comment(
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
  );

  final String uuid;

  final String? body;

  final CommentStatus status;

  final CommentAuthor? user;

  final String? parent;

  final int? repliesCount;

  final Votes votes;

  final bool isPinned;

  final bool isEdited;

  final bool isDeleted;

  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'body': body,
    'status': status.toJson(),
    'user': ?user?.toJson(),
    'parent': parent,
    'replies_count': ?repliesCount,
    'votes': votes.toJson(),
    'is_pinned': isPinned,
    'is_edited': isEdited,
    'is_deleted': isDeleted,
    'created_at': createdAt.toIso8601String(),
  };
}

enum CommentStatus {
  approved('approved'),
  pending('pending'),
  rejected('rejected'),
  hidden('hidden'),

  /// A value this version does not know.
  unknown(null);

  const CommentStatus(this.value);

  factory CommentStatus.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

sealed class CommentAuthor {
  const CommentAuthor();

  factory CommentAuthor.fromJson(Map<String, Object?> json) =>
      switch (json['type']) {
        'member' => MemberUser.fromJson(json),
        'guest' => GuestUser.fromJson(json),
        _ => UnknownCommentAuthor(json),
      };

  Map<String, Object?> toJson();
}

/// A CommentAuthor whose `type` this version does not know; kept as JSON.
class UnknownCommentAuthor extends CommentAuthor {
  const UnknownCommentAuthor(this.json);

  final Map<String, Object?> json;

  @override
  Map<String, Object?> toJson() => json;
}

class MemberUser extends CommentAuthor {
  const MemberUser({
    required this.uuid,
    required this.name,
    required this.username,
    required this.isModerator,
    this.avatarSmallUrl,
    this.avatarMediumUrl,
  });

  factory MemberUser.fromJson(Map<String, Object?> json) => MemberUser(
    uuid: json['uuid'] as String?,
    name: json['name'] as String?,
    username: json['username'] as String?,
    isModerator: json['is_moderator'] as bool,
    avatarSmallUrl: json['avatar_small_url'] as String?,
    avatarMediumUrl: json['avatar_medium_url'] as String?,
  );

  final String? uuid;

  final String? name;

  final String? username;

  final bool isModerator;

  final String? avatarSmallUrl;

  final String? avatarMediumUrl;

  @override
  Map<String, Object?> toJson() => {
    'type': 'member',
    'uuid': uuid,
    'name': name,
    'username': username,
    'is_moderator': isModerator,
    'avatar_small_url': ?avatarSmallUrl,
    'avatar_medium_url': ?avatarMediumUrl,
  };
}

class GuestUser extends CommentAuthor {
  const GuestUser({required this.name});

  factory GuestUser.fromJson(Map<String, Object?> json) =>
      GuestUser(name: json['name'] as String?);

  final String? name;

  @override
  Map<String, Object?> toJson() => {'type': 'guest', 'name': name};
}

class Votes {
  const Votes({
    required this.upvotesCount,
    required this.downvotesCount,
    required this.userVote,
  });

  factory Votes.fromJson(Map<String, Object?> json) => Votes(
    upvotesCount: (json['upvotes_count'] as num).toInt(),
    downvotesCount: (json['downvotes_count'] as num).toInt(),
    userVote: (json['user_vote'] as num?)?.toInt(),
  );

  final int upvotesCount;

  final int downvotesCount;

  final int? userVote;

  Map<String, Object?> toJson() => {
    'upvotes_count': upvotesCount,
    'downvotes_count': downvotesCount,
    'user_vote': userVote,
  };
}

class PreloadedComment extends Comment {
  const PreloadedComment({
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

  factory PreloadedComment.fromJson(Map<String, Object?> json) =>
      PreloadedComment(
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

class User {
  const User({
    required this.uuid,
    required this.name,
    required this.username,
    required this.isModerator,
    this.avatarSmallUrl,
    this.avatarMediumUrl,
  });

  factory User.fromJson(Map<String, Object?> json) => User(
    uuid: json['uuid'] as String?,
    name: json['name'] as String?,
    username: json['username'] as String?,
    isModerator: json['is_moderator'] as bool,
    avatarSmallUrl: json['avatar_small_url'] as String?,
    avatarMediumUrl: json['avatar_medium_url'] as String?,
  );

  final String? uuid;

  final String? name;

  final String? username;

  final bool isModerator;

  final String? avatarSmallUrl;

  final String? avatarMediumUrl;

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'name': name,
    'username': username,
    'is_moderator': isModerator,
    'avatar_small_url': ?avatarSmallUrl,
    'avatar_medium_url': ?avatarMediumUrl,
  };
}

class SelfUser {
  const SelfUser({
    required this.uuid,
    required this.name,
    required this.username,
    required this.isModerator,
    this.avatarSmallUrl,
    this.avatarMediumUrl,
    required this.email,
  });

  factory SelfUser.fromJson(Map<String, Object?> json) => SelfUser(
    uuid: json['uuid'] as String?,
    name: json['name'] as String?,
    username: json['username'] as String?,
    isModerator: json['is_moderator'] as bool,
    avatarSmallUrl: json['avatar_small_url'] as String?,
    avatarMediumUrl: json['avatar_medium_url'] as String?,
    email: json['email'] as String,
  );

  final String? uuid;

  final String? name;

  final String? username;

  final bool isModerator;

  final String? avatarSmallUrl;

  final String? avatarMediumUrl;

  final String email;

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'name': name,
    'username': username,
    'is_moderator': isModerator,
    'avatar_small_url': ?avatarSmallUrl,
    'avatar_medium_url': ?avatarMediumUrl,
    'email': email,
  };
}

class Topic {
  const Topic({
    required this.uuid,
    required this.identifier,
    required this.title,
    this.commentsCount,
    this.approvedRootCommentsCount,
    this.approvedCommentsCount,
    this.approvedVisibleCommentsCount,
    required this.isClosed,
  });

  factory Topic.fromJson(Map<String, Object?> json) => Topic(
    uuid: json['uuid'] as String,
    identifier: json['identifier'] as String,
    title: json['title'] as String?,
    commentsCount: (json['comments_count'] as num?)?.toInt(),
    approvedRootCommentsCount: (json['approved_root_comments_count'] as num?)
        ?.toInt(),
    approvedCommentsCount: (json['approved_comments_count'] as num?)?.toInt(),
    approvedVisibleCommentsCount:
        (json['approved_visible_comments_count'] as num?)?.toInt(),
    isClosed: json['is_closed'] as bool,
  );

  final String uuid;

  final String identifier;

  final String? title;

  final int? commentsCount;

  final int? approvedRootCommentsCount;

  final int? approvedCommentsCount;

  final int? approvedVisibleCommentsCount;

  final bool isClosed;

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'identifier': identifier,
    'title': title,
    'comments_count': ?commentsCount,
    'approved_root_comments_count': ?approvedRootCommentsCount,
    'approved_comments_count': ?approvedCommentsCount,
    'approved_visible_comments_count': ?approvedVisibleCommentsCount,
    'is_closed': isClosed,
  };
}

class CommentPreviewAuthor {
  const CommentPreviewAuthor({
    required this.type,
    required this.name,
    this.avatarSmallUrl,
  });

  factory CommentPreviewAuthor.fromJson(Map<String, Object?> json) =>
      CommentPreviewAuthor(
        type: CommentPreviewAuthorType.fromJson(json['type']),
        name: json['name'] as String?,
        avatarSmallUrl: json['avatar_small_url'] as String?,
      );

  final CommentPreviewAuthorType type;

  final String? name;

  final String? avatarSmallUrl;

  Map<String, Object?> toJson() => {
    'type': type.toJson(),
    'name': name,
    'avatar_small_url': ?avatarSmallUrl,
  };
}

enum CommentPreviewAuthorType {
  member('member'),
  guest('guest'),

  /// A value this version does not know.
  unknown(null);

  const CommentPreviewAuthorType(this.value);

  factory CommentPreviewAuthorType.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

class CommentPreview {
  const CommentPreview({
    required this.uuid,
    required this.author,
    required this.createdAt,
    required this.votes,
    required this.repliesCount,
    required this.excerpt,
    required this.hasSpoiler,
    required this.imageUrl,
    required this.imagesOnly,
  });

  factory CommentPreview.fromJson(Map<String, Object?> json) => CommentPreview(
    uuid: json['uuid'] as String,
    author: CommentPreviewAuthor.fromJson(
      json['author'] as Map<String, Object?>,
    ),
    createdAt: DateTime.parse(json['created_at'] as String),
    votes: CommentPreviewVotes.fromJson(json['votes'] as Map<String, Object?>),
    repliesCount: (json['replies_count'] as num).toInt(),
    excerpt: json['excerpt'] as String,
    hasSpoiler: json['has_spoiler'] as bool,
    imageUrl: json['image_url'] as String?,
    imagesOnly: json['images_only'] as bool,
  );

  final String uuid;

  final CommentPreviewAuthor author;

  final DateTime createdAt;

  final CommentPreviewVotes votes;

  final int repliesCount;

  final String excerpt;

  final bool hasSpoiler;

  final String? imageUrl;

  final bool imagesOnly;

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'author': author.toJson(),
    'created_at': createdAt.toIso8601String(),
    'votes': votes.toJson(),
    'replies_count': repliesCount,
    'excerpt': excerpt,
    'has_spoiler': hasSpoiler,
    'image_url': imageUrl,
    'images_only': imagesOnly,
  };
}

class CommentPreviewVotes {
  const CommentPreviewVotes({
    required this.upvotesCount,
    required this.downvotesCount,
  });

  factory CommentPreviewVotes.fromJson(Map<String, Object?> json) =>
      CommentPreviewVotes(
        upvotesCount: (json['upvotes_count'] as num).toInt(),
        downvotesCount: (json['downvotes_count'] as num).toInt(),
      );

  final int upvotesCount;

  final int downvotesCount;

  Map<String, Object?> toJson() => {
    'upvotes_count': upvotesCount,
    'downvotes_count': downvotesCount,
  };
}

class TopicSummary {
  const TopicSummary({
    required this.identifier,
    required this.commentsCount,
    required this.rootCommentsCount,
    this.previews,
  });

  factory TopicSummary.fromJson(Map<String, Object?> json) => TopicSummary(
    identifier: json['identifier'] as String,
    commentsCount: (json['comments_count'] as num).toInt(),
    rootCommentsCount: (json['root_comments_count'] as num).toInt(),
    previews: (json['previews'] as List<Object?>?)
        ?.map((e) => CommentPreview.fromJson(e as Map<String, Object?>))
        .toList(),
  );

  final String identifier;

  final int commentsCount;

  final int rootCommentsCount;

  final List<CommentPreview>? previews;

  Map<String, Object?> toJson() => {
    'identifier': identifier,
    'comments_count': commentsCount,
    'root_comments_count': rootCommentsCount,
    'previews': ?previews?.map((e) => e.toJson()).toList(),
  };
}

enum EditorTool {
  bold('bold'),
  italic('italic'),
  underline('underline'),
  strike('strike'),
  spoiler('spoiler'),
  code('code'),
  codeBlock('code_block'),
  link('link'),

  /// A value this version does not know.
  unknown(null);

  const EditorTool(this.value);

  factory EditorTool.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

enum SortOrder {
  popular('popular'),
  latest('latest'),
  oldest('oldest'),

  /// A value this version does not know.
  unknown(null);

  const SortOrder(this.value);

  factory SortOrder.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

class CursorMeta {
  const CursorMeta({
    required this.nextCursor,
    required this.hasMore,
    this.total,
  });

  factory CursorMeta.fromJson(Map<String, Object?> json) => CursorMeta(
    nextCursor: json['next_cursor'] as String?,
    hasMore: json['has_more'] as bool,
    total: (json['total'] as num?)?.toInt(),
  );

  final String? nextCursor;

  final bool hasMore;

  final int? total;

  Map<String, Object?> toJson() => {
    'next_cursor': nextCursor,
    'has_more': hasMore,
    'total': ?total,
  };
}

class PageMeta {
  const PageMeta({
    required this.currentPage,
    required this.perPage,
    required this.total,
    required this.lastPage,
  });

  factory PageMeta.fromJson(Map<String, Object?> json) => PageMeta(
    currentPage: (json['current_page'] as num).toInt(),
    perPage: (json['per_page'] as num).toInt(),
    total: (json['total'] as num).toInt(),
    lastPage: (json['last_page'] as num).toInt(),
  );

  final int currentPage;

  final int perPage;

  final int total;

  final int lastPage;

  Map<String, Object?> toJson() => {
    'current_page': currentPage,
    'per_page': perPage,
    'total': total,
    'last_page': lastPage,
  };
}

class ImageVariant {
  const ImageVariant({required this.url, required this.size});

  factory ImageVariant.fromJson(Map<String, Object?> json) => ImageVariant(
    url: json['url'] as String,
    size: (json['size'] as num).toInt(),
  );

  final String url;

  final int size;

  Map<String, Object?> toJson() => {'url': url, 'size': size};
}

class Image {
  const Image({required this.original, this.medium, this.small});

  factory Image.fromJson(Map<String, Object?> json) => Image(
    original: ImageVariant.fromJson(json['original'] as Map<String, Object?>),
    medium: json['medium'] == null
        ? null
        : ImageVariant.fromJson(json['medium'] as Map<String, Object?>),
    small: json['small'] == null
        ? null
        : ImageVariant.fromJson(json['small'] as Map<String, Object?>),
  );

  final ImageVariant original;

  final ImageVariant? medium;

  final ImageVariant? small;

  Map<String, Object?> toJson() => {
    'original': original.toJson(),
    'medium': ?medium?.toJson(),
    'small': ?small?.toJson(),
  };
}

class Notification {
  const Notification({
    required this.id,
    required this.type,
    required this.target,
    required this.count,
    required this.unreadCount,
    required this.actorNames,
    required this.actors,
    required this.lastActionAt,
    required this.readAt,
    required this.createdAt,
  });

  factory Notification.fromJson(Map<String, Object?> json) => Notification(
    id: (json['id'] as num).toInt(),
    type: json['type'] as String,
    target: NotificationTarget.fromJson(json['target'] as Map<String, Object?>),
    count: (json['count'] as num).toInt(),
    unreadCount: (json['unread_count'] as num).toInt(),
    actorNames: (json['actor_names'] as List<Object?>)
        .map((e) => e as String)
        .toList(),
    actors: (json['actors'] as List<Object?>)
        .map((e) => User.fromJson(e as Map<String, Object?>))
        .toList(),
    lastActionAt: DateTime.parse(json['last_action_at'] as String),
    readAt: json['read_at'] == null
        ? null
        : DateTime.parse(json['read_at'] as String),
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  final int id;

  final String type;

  final NotificationTarget target;

  final int count;

  final int unreadCount;

  final List<String> actorNames;

  final List<User> actors;

  final DateTime lastActionAt;

  final DateTime? readAt;

  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'target': target.toJson(),
    'count': count,
    'unread_count': unreadCount,
    'actor_names': actorNames,
    'actors': actors.map((e) => e.toJson()).toList(),
    'last_action_at': lastActionAt.toIso8601String(),
    'read_at': readAt?.toIso8601String(),
    'created_at': createdAt.toIso8601String(),
  };
}

class NotificationTarget {
  const NotificationTarget({
    required this.type,
    required this.id,
    required this.uuid,
    required this.snippet,
    required this.url,
    required this.topic,
  });

  factory NotificationTarget.fromJson(Map<String, Object?> json) =>
      NotificationTarget(
        type: json['type'] as String,
        id: (json['id'] as num).toInt(),
        uuid: json['uuid'] as String?,
        snippet: json['snippet'] as String?,
        url: json['url'] as String?,
        topic: json['topic'] == null
            ? null
            : NotificationTargetTopic.fromJson(
                json['topic'] as Map<String, Object?>,
              ),
      );

  final String type;

  final int id;

  final String? uuid;

  final String? snippet;

  final String? url;

  final NotificationTargetTopic? topic;

  Map<String, Object?> toJson() => {
    'type': type,
    'id': id,
    'uuid': uuid,
    'snippet': snippet,
    'url': url,
    'topic': topic?.toJson(),
  };
}

class NotificationTargetTopic {
  const NotificationTargetTopic({
    required this.uuid,
    required this.identifier,
    required this.title,
    required this.url,
  });

  factory NotificationTargetTopic.fromJson(Map<String, Object?> json) =>
      NotificationTargetTopic(
        uuid: json['uuid'] as String?,
        identifier: json['identifier'] as String?,
        title: json['title'] as String?,
        url: json['url'] as String?,
      );

  final String? uuid;

  final String? identifier;

  final String? title;

  final String? url;

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'identifier': identifier,
    'title': title,
    'url': url,
  };
}

class NotificationSummary {
  const NotificationSummary({required this.unreadTotal});

  factory NotificationSummary.fromJson(Map<String, Object?> json) =>
      NotificationSummary(unreadTotal: (json['unread_total'] as num).toInt());

  final int unreadTotal;

  Map<String, Object?> toJson() => {'unread_total': unreadTotal};
}

enum ErrorCode {
  unauthorized('unauthorized'),
  tokenExpired('token_expired'),
  tokenInvalid('token_invalid'),
  refreshTokenInvalid('refresh_token_invalid'),
  invalidCredentials('invalid_credentials'),
  currentPasswordRequired('current_password_required'),
  currentPasswordIncorrect('current_password_incorrect'),
  passwordConfirmationMismatch('password_confirmation_mismatch'),
  noChanges('no_changes'),
  usernameInvalid('username_invalid'),
  usernameTaken('username_taken'),
  emailTaken('email_taken'),
  userNotFound('user_not_found'),
  providerUnsupported('provider_unsupported'),
  invalidReturnTo('invalid_return_to'),
  invalidCodeChallenge('invalid_code_challenge'),
  invalidGrant('invalid_grant'),
  ssoNotConfigured('sso_not_configured'),
  ssoTokenMalformed('sso_token_malformed'),
  ssoSignatureInvalid('sso_signature_invalid'),
  ssoTokenExpired('sso_token_expired'),
  ssoSiteMismatch('sso_site_mismatch'),
  invalidSiteSlug('invalid_site_slug'),
  untrustedDomain('untrusted_domain'),
  parentRequired('parent_required'),
  siteUsageExceeded('site_usage_exceeded'),
  accountSiteMismatch('account_site_mismatch'),
  banned('banned'),
  forbidden('forbidden'),
  guestCommentsDisabled('guest_comments_disabled'),
  guestReportsDisabled('guest_reports_disabled'),
  imagesDisabled('images_disabled'),
  cannotReportOwnComment('cannot_report_own_comment'),
  topicClosed('topic_closed'),
  notFound('not_found'),
  commentNotFound('comment_not_found'),
  parentCommentNotFound('parent_comment_not_found'),
  voteNotFound('vote_not_found'),
  notificationNotFound('notification_not_found'),
  validationFailed('validation_failed'),
  reportDetailsRequired('report_details_required'),
  commentEmpty('comment_empty'),
  commentTooLong('comment_too_long'),
  commentMarkupTooLarge('comment_markup_too_large'),
  tooManyImages('too_many_images'),
  mentionsDisabled('mentions_disabled'),
  tooManyMentions('too_many_mentions'),
  linkTooLong('link_too_long'),
  tooManyLinks('too_many_links'),
  duplicateComment('duplicate_comment'),
  batchTooLarge('batch_too_large'),
  imageEmpty('image_empty'),
  imageTooLarge('image_too_large'),
  unsupportedFileType('unsupported_file_type'),
  rateLimited('rate_limited'),
  commentThrottled('comment_throttled'),
  reportThrottled('report_throttled'),
  internalError('internal_error'),

  /// A value this version does not know.
  unknown(null);

  const ErrorCode(this.value);

  factory ErrorCode.fromJson(Object? json) =>
      values.firstWhere((e) => e.value == json, orElse: () => unknown);

  final String? value;

  String? toJson() => value;
}

class ErrorResponse {
  const ErrorResponse({
    required this.success,
    required this.error,
    required this.code,
  });

  factory ErrorResponse.fromJson(Map<String, Object?> json) => ErrorResponse(
    success: json['success'] as bool,
    error: json['error'] as String,
    code: ErrorCode.fromJson(json['code']),
  );

  final bool success;

  final String error;

  final ErrorCode code;

  Map<String, Object?> toJson() => {
    'success': success,
    'error': error,
    'code': code.toJson(),
  };
}

class ValidationErrorResponse {
  const ValidationErrorResponse({
    required this.success,
    required this.error,
    this.issues,
    required this.code,
  });

  factory ValidationErrorResponse.fromJson(Map<String, Object?> json) =>
      ValidationErrorResponse(
        success: json['success'] as bool,
        error: json['error'] as String,
        issues: (json['issues'] as Map<String, Object?>?)?.map(
          (k, v) => MapEntry(
            k,
            (v as List<Object?>).map((e) => e as String).toList(),
          ),
        ),
        code: ErrorCode.fromJson(json['code']),
      );

  final bool success;

  final String error;

  final Map<String, List<String>>? issues;

  final ErrorCode code;

  Map<String, Object?> toJson() => {
    'success': success,
    'error': error,
    'issues': ?issues,
    'code': code.toJson(),
  };
}

class ThrottledErrorResponse {
  const ThrottledErrorResponse({
    required this.success,
    required this.error,
    required this.waitSeconds,
    required this.code,
  });

  factory ThrottledErrorResponse.fromJson(Map<String, Object?> json) =>
      ThrottledErrorResponse(
        success: json['success'] as bool,
        error: json['error'] as String,
        waitSeconds: (json['wait_seconds'] as num).toInt(),
        code: ErrorCode.fromJson(json['code']),
      );

  final bool success;

  final String error;

  final int waitSeconds;

  final ErrorCode code;

  Map<String, Object?> toJson() => {
    'success': success,
    'error': error,
    'wait_seconds': waitSeconds,
    'code': code.toJson(),
  };
}
