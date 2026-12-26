// GENERATED CODE. Do not edit by hand.

// Internal and never exported; spec descriptions are not copied.
// ignore_for_file: public_member_api_docs

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'operations.dart';

/// A response outside 2xx.
class ApiException implements Exception {
  const ApiException(this.statusCode, this.headers, this.body);

  final int statusCode;

  /// Response headers, names in lower case.
  final Map<String, String> headers;

  /// The decoded JSON body, the raw text when it is not JSON, or null when
  /// empty.
  final Object? body;

  /// The `error` field: an English message or an `errors.*` key.
  String? get error => switch (body) {
    <String, Object?>{'error': final String error} => error,
    _ => null,
  };

  /// The `code` field: the server's stable identifier of the error, as sent.
  String? get code => switch (body) {
    <String, Object?>{'code': final String code} => code,
    _ => null,
  };

  /// Field → messages, on validation errors.
  Map<String, List<String>>? get issues => switch (body) {
    <String, Object?>{'issues': final Map<String, Object?> issues} => {
      for (final MapEntry(:key, :value) in issues.entries)
        if (value is List<Object?>) key: value.whereType<String>().toList(),
    },
    _ => null,
  };

  /// Seconds to wait before retrying, on throttled requests.
  int? get waitSeconds => switch (body) {
    <String, Object?>{'wait_seconds': final num seconds} => seconds.toInt(),
    _ => null,
  };

  @override
  String toString() => 'ApiException($statusCode, ${code ?? error})';
}

/// A 2xx response whose body does not have the shape the spec declares.
class ApiFormatException implements Exception {
  const ApiFormatException(this.statusCode, this.cause, this.stackTrace);

  final int statusCode;
  final Object cause;
  final StackTrace stackTrace;

  @override
  String toString() => 'ApiFormatException($statusCode, $cause)';
}

/// One method per operation of the app API: the request as the spec declares
/// it, and the typed response. No retries, auth logic or caching.
class ComntoRawApi {
  ComntoRawApi({required this._client, required this._baseUrl});

  final http.Client _client;
  final Uri _baseUrl;

  Future<PostAuthSignupResponse> postAuthSignup({
    required PostAuthSignupBody body,
    String? parent,
    String? pageUrl,
  }) async => _decode(
    await _send(
      'POST',
      _uri('/app/v1/signup', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      jsonBody: body.toJson(),
    ),
    PostAuthSignupResponse.fromJson,
  );

  Future<PostAuthLoginResponse> postAuthLogin({
    required PostAuthLoginBody body,
    String? parent,
    String? pageUrl,
  }) async => _decode(
    await _send(
      'POST',
      _uri('/app/v1/login', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      jsonBody: body.toJson(),
    ),
    PostAuthLoginResponse.fromJson,
  );

  Future<GetAuthMeResponse> getAuthMe({required String bearer}) async =>
      _decode(
        await _send('GET', _uri('/app/v1/me'), bearer: bearer),
        GetAuthMeResponse.fromJson,
      );

  Future<GetAuthMeSiteResponse> getAuthMeSite({
    required String siteSlug,
    required String bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri('/app/v1/${_segment(siteSlug)}/me'),
      bearer: bearer,
    ),
    GetAuthMeSiteResponse.fromJson,
  );

  Future<PostAuthRefreshResponse> postAuthRefresh({
    required PostAuthRefreshBody body,
    String? parent,
    String? pageUrl,
  }) async => _decode(
    await _send(
      'POST',
      _uri('/app/v1/refresh', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      jsonBody: body.toJson(),
    ),
    PostAuthRefreshResponse.fromJson,
  );

  Future<PostAuthLogoutResponse> postAuthLogout() async => _decode(
    await _send('POST', _uri('/app/v1/logout')),
    PostAuthLogoutResponse.fromJson,
  );

  Future<PutProfileUpdateResponse> putProfileUpdate({
    required PutProfileUpdateBody body,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'PUT',
      _uri('/app/v1/profile', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      bearer: bearer,
      jsonBody: body.toJson(),
    ),
    PutProfileUpdateResponse.fromJson,
  );

  Future<GetProfileUsernameCheckResponse> getProfileUsernameCheck({
    required String username,
    required String bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri('/app/v1/profile/username-available', <String, Object>{
        'username': username,
      }),
      bearer: bearer,
    ),
    GetProfileUsernameCheckResponse.fromJson,
  );

  Future<PutAvatarUploadResponse> putAvatarUpload({
    required Stream<List<int>> body,
    required int contentLength,
    required String bearer,
    Future<void>? abortTrigger,
  }) async => _decode(
    await _send(
      'PUT',
      _uri('/app/v1/me/avatar'),
      bearer: bearer,
      bytes: body,
      contentLength: contentLength,
      abortTrigger: abortTrigger,
    ),
    PutAvatarUploadResponse.fromJson,
  );

  Future<DeleteAvatarDeleteResponse> deleteAvatarDelete({
    required String bearer,
  }) async => _decode(
    await _send('DELETE', _uri('/app/v1/me/avatar'), bearer: bearer),
    DeleteAvatarDeleteResponse.fromJson,
  );

  /// The URL to open in a browser; the server answers with a redirect.
  Uri getAppSocialAuthStartUri({
    required String provider,
    GetAppSocialAuthStartMode? mode,
    String? returnTo,
    String? codeChallenge,
    GetAppSocialAuthStartCodeChallengeMethod? codeChallengeMethod,
  }) => _uri('/app/v1/auth/${_segment(provider)}', <String, Object>{
    'mode': ?mode?.toJson(),
    'return_to': ?returnTo,
    'code_challenge': ?codeChallenge,
    'code_challenge_method': ?codeChallengeMethod?.toJson(),
  });

  Future<PostAuthTokenResponse> postAuthToken({
    required PostAuthTokenBody body,
    String? parent,
    String? pageUrl,
  }) async => _decode(
    await _send(
      'POST',
      _uri('/app/v1/auth/token', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      jsonBody: body.toJson(),
    ),
    PostAuthTokenResponse.fromJson,
  );

  Future<GetTopicSummaryResponse> getTopicSummary({
    required String siteSlug,
    required List<String> topic,
    int? previews,
    String? pageUrl,
    String? parent,
  }) async => _decode(
    await _send(
      'GET',
      _uri('/app/v1/${_segment(siteSlug)}/topics/summary', <String, Object>{
        'topic': topic,
        'previews': ?previews?.toString(),
        'page_url': ?pageUrl,
        'parent': ?parent,
      }),
    ),
    GetTopicSummaryResponse.fromJson,
  );

  Future<GetCommentListResponse> getCommentList({
    required String siteSlug,
    required String topicIdentifier,
    String? cursor,
    int? limit,
    SortOrder? sortBy,
    String? include,
    String? preload,
    String? pageUrl,
    String? parent,
    String? bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri(
        '/app/v1/${_segment(siteSlug)}/topics/${_segment(topicIdentifier)}/comments',
        <String, Object>{
          'cursor': ?cursor,
          'limit': ?limit?.toString(),
          'sort_by': ?sortBy?.toJson(),
          'include': ?include,
          'preload': ?preload,
          'page_url': ?pageUrl,
          'parent': ?parent,
        },
      ),
      bearer: bearer,
    ),
    GetCommentListResponse.fromJson,
  );

  Future<PostCommentCreateResponse> postCommentCreate({
    required String siteSlug,
    required String topicIdentifier,
    required PostCommentCreateBody body,
    String? parent,
    String? pageUrl,
    String? bearer,
  }) async => _decode(
    await _send(
      'POST',
      _uri(
        '/app/v1/${_segment(siteSlug)}/topics/${_segment(topicIdentifier)}/comments',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
      jsonBody: body.toJson(),
    ),
    PostCommentCreateResponse.fromJson,
  );

  Future<GetUserListResponse> getUserList({
    required String siteSlug,
    required String topicIdentifier,
    int? page,
    int? perPage,
  }) async => _decode(
    await _send(
      'GET',
      _uri(
        '/app/v1/${_segment(siteSlug)}/topics/${_segment(topicIdentifier)}/users',
        <String, Object>{
          'page': ?page?.toString(),
          'per_page': ?perPage?.toString(),
        },
      ),
    ),
    GetUserListResponse.fromJson,
  );

  Future<GetUserCommentsListResponse> getUserCommentsList({
    required String siteSlug,
    required String userIdentifier,
    int? limit,
    String? cursor,
    String? bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri(
        '/app/v1/${_segment(siteSlug)}/users/${_segment(userIdentifier)}/comments',
        <String, Object>{'limit': ?limit?.toString(), 'cursor': ?cursor},
      ),
      bearer: bearer,
    ),
    GetUserCommentsListResponse.fromJson,
  );

  Future<GetCommentFetchResponse> getCommentFetch({
    required String siteSlug,
    required String commentId,
    String? cursor,
    int? limit,
    SortOrder? sortBy,
    String? bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}',
        <String, Object>{
          'cursor': ?cursor,
          'limit': ?limit?.toString(),
          'sort_by': ?sortBy?.toJson(),
        },
      ),
      bearer: bearer,
    ),
    GetCommentFetchResponse.fromJson,
  );

  Future<PutCommentEditResponse> putCommentEdit({
    required String siteSlug,
    required String commentId,
    required PutCommentEditBody body,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'PUT',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
      jsonBody: body.toJson(),
    ),
    PutCommentEditResponse.fromJson,
  );

  Future<DeleteCommentDeleteResponse> deleteCommentDelete({
    required String siteSlug,
    required String commentId,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'DELETE',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
    ),
    DeleteCommentDeleteResponse.fromJson,
  );

  Future<GetCommentRepliesListResponse> getCommentRepliesList({
    required String siteSlug,
    required String commentId,
    String? cursor,
    int? limit,
    SortOrder? sortBy,
    String? bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}/replies',
        <String, Object>{
          'cursor': ?cursor,
          'limit': ?limit?.toString(),
          'sort_by': ?sortBy?.toJson(),
        },
      ),
      bearer: bearer,
    ),
    GetCommentRepliesListResponse.fromJson,
  );

  Future<PostCommentBatchResponse> postCommentBatch({
    required String siteSlug,
    required PostCommentBatchBody body,
    String? parent,
    String? pageUrl,
    String? bearer,
  }) async => _decode(
    await _send(
      'POST',
      _uri('/app/v1/${_segment(siteSlug)}/comments/batch', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      bearer: bearer,
      jsonBody: body.toJson(),
    ),
    PostCommentBatchResponse.fromJson,
  );

  Future<DeleteCommentUnpinResponse> deleteCommentUnpin({
    required String siteSlug,
    required String commentId,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'DELETE',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}/pin',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
    ),
    DeleteCommentUnpinResponse.fromJson,
  );

  Future<PatchCommentPinResponse> patchCommentPin({
    required String siteSlug,
    required String commentId,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'PATCH',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}/pin',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
    ),
    PatchCommentPinResponse.fromJson,
  );

  Future<GetVoteListResponse> getVoteList({
    required String siteSlug,
    required String commentId,
    int? value,
    String? cursor,
    int? limit,
    String? bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}/vote',
        <String, Object>{
          'value': ?value?.toString(),
          'cursor': ?cursor,
          'limit': ?limit?.toString(),
        },
      ),
      bearer: bearer,
    ),
    GetVoteListResponse.fromJson,
  );

  Future<PostVoteCreateResponse> postVoteCreate({
    required String siteSlug,
    required String commentId,
    required PostVoteCreateBody body,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'POST',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}/vote',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
      jsonBody: body.toJson(),
    ),
    PostVoteCreateResponse.fromJson,
  );

  Future<DeleteVoteDeleteResponse> deleteVoteDelete({
    required String siteSlug,
    required String commentId,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'DELETE',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}/vote',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
    ),
    DeleteVoteDeleteResponse.fromJson,
  );

  Future<PostReportCreateResponse> postReportCreate({
    required String siteSlug,
    required String commentId,
    required PostReportCreateBody body,
    String? parent,
    String? pageUrl,
    String? bearer,
  }) async => _decode(
    await _send(
      'POST',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}/report',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
      jsonBody: body.toJson(),
    ),
    PostReportCreateResponse.fromJson,
  );

  Future<PatchCommentModerateResponse> patchCommentModerate({
    required String siteSlug,
    required String commentId,
    required PatchCommentModerateBody body,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'PATCH',
      _uri(
        '/app/v1/${_segment(siteSlug)}/comments/${_segment(commentId)}/moderate',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
      jsonBody: body.toJson(),
    ),
    PatchCommentModerateResponse.fromJson,
  );

  Future<PostImageUploadResponse> postImageUpload({
    required String siteSlug,
    required Stream<List<int>> body,
    required int contentLength,
    String? parent,
    String? pageUrl,
    Future<void>? abortTrigger,
  }) async => _decode(
    await _send(
      'POST',
      _uri('/app/v1/${_segment(siteSlug)}/upload', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      bytes: body,
      contentLength: contentLength,
      abortTrigger: abortTrigger,
    ),
    PostImageUploadResponse.fromJson,
  );

  Future<PostAuthSSOResponse> postAuthSSO({
    required String siteSlug,
    required PostAuthSSOBody body,
    String? parent,
    String? pageUrl,
  }) async => _decode(
    await _send(
      'POST',
      _uri('/app/v1/${_segment(siteSlug)}/sso', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      jsonBody: body.toJson(),
    ),
    PostAuthSSOResponse.fromJson,
  );

  Future<GetNotificationListResponse> getNotificationList({
    required String siteSlug,
    int? limit,
    String? cursor,
    required String bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri('/app/v1/${_segment(siteSlug)}/notifications', <String, Object>{
        'limit': ?limit?.toString(),
        'cursor': ?cursor,
      }),
      bearer: bearer,
    ),
    GetNotificationListResponse.fromJson,
  );

  Future<PostNotificationReadResponse> postNotificationRead({
    required String siteSlug,
    required int notificationId,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'POST',
      _uri(
        '/app/v1/${_segment(siteSlug)}/notifications/${_segment(notificationId)}/read',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
    ),
    PostNotificationReadResponse.fromJson,
  );

  Future<PostNotificationReadAllResponse> postNotificationReadAll({
    required String siteSlug,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'POST',
      _uri(
        '/app/v1/${_segment(siteSlug)}/notifications/read-all',
        <String, Object>{'parent': ?parent, 'page_url': ?pageUrl},
      ),
      bearer: bearer,
    ),
    PostNotificationReadAllResponse.fromJson,
  );

  Future<PostNotificationReadManyResponse> postNotificationReadMany({
    required String siteSlug,
    required PostNotificationReadManyBody body,
    String? parent,
    String? pageUrl,
    required String bearer,
  }) async => _decode(
    await _send(
      'POST',
      _uri('/app/v1/${_segment(siteSlug)}/notifications/read', <String, Object>{
        'parent': ?parent,
        'page_url': ?pageUrl,
      }),
      bearer: bearer,
      jsonBody: body.toJson(),
    ),
    PostNotificationReadManyResponse.fromJson,
  );

  Future<GetNotificationSummaryResponse> getNotificationSummary({
    required String siteSlug,
    required String bearer,
  }) async => _decode(
    await _send(
      'GET',
      _uri('/app/v1/${_segment(siteSlug)}/notifications/summary'),
      bearer: bearer,
    ),
    GetNotificationSummaryResponse.fromJson,
  );

  Uri _uri(String path, [Map<String, Object> query = const {}]) {
    final base = _baseUrl.path.endsWith('/')
        ? _baseUrl.path.substring(0, _baseUrl.path.length - 1)
        : _baseUrl.path;
    return _baseUrl.replace(
      path: '$base$path',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  /// A [bytes] body is streamed as it is read, so the caller can
  /// track progress, and [abortTrigger] aborts the request where the client
  /// supports it.
  Future<http.Response> _send(
    String method,
    Uri uri, {
    String? bearer,
    Map<String, Object?>? jsonBody,
    Stream<List<int>>? bytes,
    int? contentLength,
    Future<void>? abortTrigger,
  }) async {
    final http.BaseRequest request;
    if (bytes != null) {
      request = _StreamedBodyRequest(method, uri, bytes, abortTrigger)
        ..contentLength = contentLength
        ..headers['Content-Type'] = 'application/octet-stream';
    } else {
      final jsonRequest = http.Request(method, uri);
      if (jsonBody != null) {
        jsonRequest.headers['Content-Type'] = 'application/json';
        jsonRequest.body = jsonEncode(jsonBody);
      }
      request = jsonRequest;
    }
    request.headers['Accept'] = 'application/json';
    if (bearer != null) request.headers['Authorization'] = 'Bearer $bearer';
    return http.Response.fromStream(await _client.send(request));
  }

  T _decode<T>(
    http.Response response,
    T Function(Map<String, Object?> json) fromJson,
  ) {
    final body = _expectSuccess(response);
    try {
      return fromJson(body! as Map<String, Object?>);
    } on Object catch (error, stackTrace) {
      throw ApiFormatException(response.statusCode, error, stackTrace);
    }
  }

  /// Throws [ApiException] outside 2xx; returns the decoded body.
  Object? _expectSuccess(http.Response response) {
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    Object? body;
    if (text.isNotEmpty) {
      try {
        body = jsonDecode(text);
      } on FormatException {
        body = text;
      }
    }
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw ApiException(response.statusCode, response.headers, body);
    }
    return body;
  }
}

String _segment(Object value) => Uri.encodeComponent('$value');

class _StreamedBodyRequest extends http.BaseRequest with http.Abortable {
  _StreamedBodyRequest(super.method, super.url, this._body, this.abortTrigger);

  final Stream<List<int>> _body;

  @override
  final Future<void>? abortTrigger;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_body);
  }
}
