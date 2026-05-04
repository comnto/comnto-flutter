import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../auth/callbacks.dart';
import '../auth/google.dart';
import '../auth/guest_details.dart';
import '../auth/session.dart';
import '../auth/token_store.dart';
import '../generated/api.dart';
import '../generated/models.dart' show SelfUser;
import '../generated/operations.dart' as api;
import '../realtime/decision.dart';
import 'errors.dart';
import 'mapping.dart';
import 'models.dart';
import 'transport.dart';
import 'upload_cancel_token.dart';

/// Reads and writes the comments of one Comnto site.
///
/// Every method throws [ComntoException] when the request fails.
///
/// Anyone can read as a guest. Users sign in through the host app's own
/// accounts (SSO, with [ComntoSsoTokenCallback]) or with a Comnto account
/// ([signInWithEmail], [signUpWithEmail], [signInWithGoogle]); the session is kept in a [ComntoTokenStore] and
/// renewed as needed. When a guest tries something that needs an account,
/// the client signs in through SSO if it can, otherwise calls the
/// [ComntoSignInRequiredCallback], and retries once.
class ComntoClient {
  /// Creates a client for the site with slug [siteSlug].
  ///
  /// Pass [httpClient] to control the transport; the client closes it in
  /// [close] only if it created it.
  ///
  /// Writes name one of the site's trusted domains. By default that is the
  /// site's primary domain from [siteSettings], so load the first page of a
  /// topic with `includeSite: true` before writing, or pass [trustedDomain].
  ///
  /// The session is kept in [tokenStore], by default a
  /// [ComntoSecureTokenStore] keyed by the site slug.
  ///
  /// With [ssoToken], users of the host app are signed in through the site's
  /// SSO: on the first request when there is no stored session, when a guest
  /// tries an action that needs an account, and when the session can no
  /// longer be renewed. Call [signInWithSso] when the host's user changes.
  ///
  /// An SSO session is stored, so it outlives the host's own sign-out unless
  /// the host ends it: call [signOut], or stop giving a token (see
  /// [ComntoSsoTokenCallback]). One of the two is a required step of an SSO
  /// integration.
  ///
  /// [onSignInRequired] is called when a guest tries an action that needs an
  /// account and SSO did not sign them in.
  ///
  /// [googleCallbackScheme] is the URL scheme Google sign-in returns to the
  /// app on; it defaults to the app id in lower case.
  ComntoClient({
    required this.siteSlug,
    // Development only, deliberately undocumented: clients always talk to
    // the production API.
    Uri? baseUrl,
    http.Client? httpClient,
    this.trustedDomain,
    ComntoTokenStore? tokenStore,
    ComntoSsoTokenCallback? ssoToken,
    ComntoSignInRequiredCallback? onSignInRequired,
    this.googleCallbackScheme,
  }) : _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null,
       _baseUrl = baseUrl ?? _productionApi {
    // Tokens and passwords travel with every request.
    if (_baseUrl.scheme != 'https' && !kDebugMode) {
      throw ArgumentError.value(baseUrl, 'baseUrl', 'Must be https');
    }
    _api = ComntoRawApi(client: _http, baseUrl: _baseUrl);
    _session = AuthSession(
      api: _api,
      siteSlug: siteSlug,
      store: tokenStore ?? ComntoSecureTokenStore(key: 'comnto.$siteSlug'),
      ssoToken: ssoToken,
      onSignInRequired: onSignInRequired,
    );
    _session.identity.addListener(_forgetGuestOnSignIn);
  }

  /// What this app's guest posts as; forgotten once someone signs in.
  late final GuestDetails _guest = GuestDetails(
    const SecureGuestDetailsStore(),
  );

  void _forgetGuestOnSignIn() {
    if (_session.hasSession) _guest.clear();
  }

  static final Uri _productionApi = Uri.parse('https://api.comnto.com');

  /// Most topics one [topicSummaries] call accepts.
  static const maxSummaryTopics = 50;

  /// Most previews one [topicSummaries] call returns.
  static const maxSummaryPreviews = 3;

  /// The site's slug.
  final String siteSlug;

  /// A domain from the site's trusted list to send with writes, overriding
  /// the primary domain from [siteSettings]. Use it when the primary domain
  /// is not on the site's trusted list.
  final String? trustedDomain;

  /// The URL scheme Google sign-in returns on, or null for the app id.
  final String? googleCallbackScheme;

  final http.Client _http;
  final bool _ownsHttp;
  final Uri _baseUrl;
  late final ComntoRawApi _api;
  late final AuthSession _session;
  SiteSettings? _siteSettings;
  Future<bool>? _refreshing;
  final _topicPages = <String, _TopicPage>{};

  // Whether a topic exists (a first page said so, or a comment created it), and
  // whether its first page has been asked for: what the page's description is
  // sent with depends on these, as in the web widget.
  final _existingTopics = <String>{};
  final _loadedTopics = <String>{};

  // Each topic's realtime decision, from its last first page.
  final _realtime = <String, RealtimeDecision?>{};

  /// The site settings from the last page loaded with `includeSite: true`,
  /// or null before that.
  SiteSettings? get siteSettings => _siteSettings;

  /// The signed-in user, or null for a guest.
  ///
  /// Set by every sign-in and cleared by [signOut] or when the session ends.
  /// A session restored from the [ComntoTokenStore] starts without a user;
  /// call [loadCurrentUser] to fetch it.
  ValueListenable<ComntoUser?> get currentUser => _session.user;

  /// Whether the session came from the site's SSO (the host app's accounts)
  /// rather than a Comnto account. False for a guest.
  bool get isSsoSession => _session.isSso;

  /// Fetches the signed-in user and updates [currentUser]. Returns null for
  /// a guest.
  Future<ComntoUser?> loadCurrentUser() => guard(() async {
    final response = await _withToken(
      (bearer) async => bearer == null
          ? null
          : await _api.getAuthMeSite(siteSlug: siteSlug, bearer: bearer),
    );
    return response == null ? null : _session.setUser(userFrom(response.data));
  });

  /// Saves the signed-in user's profile and updates [currentUser].
  ///
  /// [currentPassword] is required when anything changes. Set [newPassword]
  /// with [newPasswordConfirmation] to change the password as well.
  ///
  /// Fails with [ComntoErrorCode.emailTaken], or with
  /// [ComntoErrorCode.validationFailed] where [ComntoException.serverCode] says
  /// which rule refused it: `current_password_required`,
  /// `current_password_incorrect`, `password_confirmation_mismatch`,
  /// `username_taken`, `username_invalid`, and `validation_failed` with
  /// [ComntoException.fieldErrors]. Accounts made through Google or SSO have no
  /// password, and the server refuses their changes as
  /// `current_password_incorrect`.
  Future<ComntoUser> updateProfile({
    required String name,
    required String email,
    required String username,
    String? currentPassword,
    String? newPassword,
    String? newPasswordConfirmation,
  }) => guard(() async {
    final response = await _withToken(
      access: _Access.account,
      (bearer) => _api.putProfileUpdate(
        body: api.PutProfileUpdateBody(
          name: name,
          email: email,
          username: username,
          currentPassword: currentPassword,
          newPassword: newPassword,
          newPasswordConfirmation: newPasswordConfirmation,
        ),
        bearer: bearer!,
      ),
    );
    return _ownUserChanged(response.data);
  });

  /// Whether the signed-in user can take [username], and how it would be
  /// stored.
  Future<UsernameCheck> checkUsername(String username) => guard(() async {
    final response = await _withToken(
      access: _Access.account,
      (bearer) =>
          _api.getProfileUsernameCheck(username: username, bearer: bearer!),
    );
    return usernameCheckFrom(response);
  });

  /// Replaces the signed-in user's avatar with the image [bytes], sent as they
  /// are, and updates [currentUser].
  ///
  /// Fails with [ComntoErrorCode.imageTooLarge],
  /// [ComntoErrorCode.unsupportedImage] or [ComntoErrorCode.rateLimited].
  Future<ComntoUser> uploadAvatar(List<int> bytes) => guard(() async {
    if (bytes.isEmpty) throw ArgumentError.value(bytes, 'bytes', 'Empty image');
    final response = await _withToken(
      access: _Access.account,
      (bearer) => _api.putAvatarUpload(
        body: _chunked(bytes, null, null),
        contentLength: bytes.length,
        bearer: bearer!,
      ),
    );
    return _ownUserChanged(response.data);
  });

  /// Removes the signed-in user's avatar and updates [currentUser].
  Future<ComntoUser> deleteAvatar() => guard(() async {
    final response = await _withToken(
      access: _Access.account,
      (bearer) => _api.deleteAvatarDelete(bearer: bearer!),
    );
    return _ownUserChanged(response.data);
  });

  ComntoUser _ownUserChanged(SelfUser data) {
    final user = userFrom(data);
    final merged = ComntoUser(
      id: user.id,
      name: user.name,
      username: user.username,
      email: user.email,
      // These routes know no site, so they always answer false here.
      isModerator: currentUser.value?.isModerator ?? user.isModerator,
      smallAvatarUrl: user.smallAvatarUrl,
      mediumAvatarUrl: user.mediumAvatarUrl,
    );
    return _session.setUser(merged) ?? merged;
  }

  /// Signs in the host app's current user through the site's SSO, with a
  /// fresh token from the `ssoToken` callback, replacing any session. Call it
  /// when the host's user signs in or changes.
  ///
  /// Returns null, leaving any session as it is, when the callback returns
  /// null. Fails with [ComntoErrorCode.featureUnavailable] when the site does
  /// not offer SSO (its plan, or its settings); later calls then fail the
  /// same way without asking the server again.
  Future<ComntoUser?> signInWithSso() => _session.signInWithSso();

  /// Whether Comnto's own sign-in (email and password, and Google) is
  /// offered on this site. False when the loaded [siteSettings] say the site
  /// accepts only its own accounts ([SiteSettings.ssoOnly]); the host app
  /// then signs users in, through SSO. True before the settings are loaded.
  bool get isComntoSignInOffered => !(_siteSettings?.ssoOnly ?? false);

  /// The web page where users of Comnto accounts reset a forgotten password.
  /// Open it in the browser; the package has no reset flow of its own.
  static final Uri passwordResetPage = Uri.parse(
    'https://app.comnto.com/forgot-password',
  );

  /// Signs in with the email and password of a Comnto account, replacing
  /// any session.
  ///
  /// Fails with [ComntoErrorCode.invalidCredentials] when the email or
  /// password is wrong (accounts made through Google have no password),
  /// [ComntoErrorCode.validationFailed] with [ComntoException.fieldErrors]
  /// (`email`, `password`) when a field is malformed, for example a
  /// password shorter than 8 characters, [ComntoErrorCode.rateLimited] after
  /// too many attempts, and [ComntoErrorCode.featureUnavailable] where
  /// [isComntoSignInOffered] is false.
  Future<ComntoUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _requireComntoSignIn();
    return _session.signInWithEmail(email: email.trim(), password: password);
  }

  /// Creates a Comnto account and signs in with it, replacing any session.
  ///
  /// [name] is 2 to 100 characters and [password] 8 to 100. Fails with
  /// [ComntoErrorCode.emailTaken] when an account already uses the email,
  /// [ComntoErrorCode.validationFailed] with [ComntoException.fieldErrors]
  /// (`name`, `email`, `password`) when a field is refused,
  /// [ComntoErrorCode.rateLimited] after too many sign-ups from the device's
  /// network, and [ComntoErrorCode.featureUnavailable] where
  /// [isComntoSignInOffered] is false.
  Future<ComntoUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    _requireComntoSignIn();
    return _session.signUpWithEmail(
      name: name.trim(),
      email: email.trim(),
      password: password,
    );
  }

  /// Whether [signInWithGoogle] can run here: on Android and iOS, not on the
  /// web.
  bool get isGoogleSignInSupported => GooglePlatform.isSupported();

  /// Signs in with Google in the system browser, replacing any session.
  ///
  /// Fails with [ComntoErrorCode.cancelled] when the user closes the browser
  /// or declines, and [ComntoErrorCode.featureUnavailable] where
  /// [isComntoSignInOffered] is false. Throws [UnsupportedError] where
  /// [isGoogleSignInSupported] is false.
  ///
  /// The app must register [googleCallbackScheme] (by default the app id in
  /// lower case) for the browser to return to it; see the package README.
  Future<ComntoUser> signInWithGoogle() async {
    _requireComntoSignIn();
    return _session.signInWithGoogle(callbackScheme: googleCallbackScheme);
  }

  void _requireComntoSignIn() {
    if (!isComntoSignInOffered) {
      throw const ComntoException(
        ComntoErrorCode.featureUnavailable,
        message: 'The site accepts only its own accounts (SSO)',
      );
    }
  }

  /// Ends the session on this device, whichever way it was made, and clears
  /// the stored tokens. The client then acts as a guest and does not sign in
  /// through SSO again until an action needs an account or [signInWithSso] is
  /// called. Comment lists on screen reload once as a guest.
  ///
  /// Call it when the host app's user signs out, as an SSO user has no sign-out
  /// in the comments. Their `ssoToken` callback must stop returning a token
  /// too, or the next action that needs an account signs them back in.
  Future<void> signOut() => _session.signOut();

  /// Describes the page of [topic], so that the topic is created with it.
  ///
  /// The server keeps [title] (up to 300 characters, longer ones are cut),
  /// [url] (up to 300, a longer one is not sent) and [description] (up to
  /// 2000, longer ones are cut) when the first comment on the topic creates it;
  /// [createComment] sends them then, and they do not change a topic that
  /// already exists. [url] is also sent with the first [listComments] of the
  /// topic. A web address must be on one of the site's trusted domains, or both
  /// fail with [ComntoErrorCode.configuration]. Anything else, such as an app
  /// deep link, is not sent at all, and only makes the comments shareable.
  void describeTopic(
    String topic, {
    String? url,
    String? title,
    String? description,
  }) => _topicPages[topic] = _TopicPage(
    url: _clean(url),
    title: _clean(title),
    description: _clean(description),
  );

  static String? _clean(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  static String? _clip(String? value, int max) =>
      value != null && value.length > max ? value.substring(0, max) : value;

  /// Loads a page of top-level comments of [topic], the identifier the site
  /// uses for the page.
  ///
  /// Without [cursor] this is the first page, which also carries the topic
  /// and its comment count. Pass a page's [CommentPage.nextCursor] with the
  /// same [sort] to get the next one. Without [sort] the site's default order
  /// applies. [limit] is 1 to 100 (server default 20).
  ///
  /// [includeSite] adds the site's settings to the page. Request them once
  /// per comments screen view: the server counts each such request as a page
  /// view, so do not include them on refreshes or later pages.
  ///
  /// [preload], a comment's id, puts that comment first on the first page,
  /// and when it is a reply, its top-level comment with the chain of replies
  /// down to it in [Comment.replies]. That top-level comment can come again
  /// on a later page, where it would otherwise be. A comment the reader may not see, or of another topic,
  /// is ignored. Only sent without [cursor].
  Future<CommentPage> listComments(
    String topic, {
    CommentSort? sort,
    String? cursor,
    int? limit,
    bool includeSite = false,
    String? preload,
  }) => guard(() async {
    final include = [
      if (includeSite) 'site',
      if (cursor == null) ...['topic', 'counts'],
    ];
    final response = await _withToken(
      (bearer) => _api.getCommentList(
        siteSlug: siteSlug,
        topicIdentifier: topic,
        cursor: cursor,
        limit: limit,
        sortBy: sortTo(sort),
        include: include.isEmpty ? null : include.join('-'),
        preload: cursor == null ? preload : null,
        pageUrl: cursor == null && !_loadedTopics.contains(topic)
            ? _topicPages[topic]?.webUrl
            : null,
        bearer: bearer,
      ),
    );
    final page = commentListPageFrom(response);
    if (page.site != null) _siteSettings = page.site;
    if (cursor == null) {
      _realtime[topic] = realtimeDecisionFrom(response);
      _loadedTopics.add(topic);
      if (page.topic != null) _existingTopics.add(topic);
    }
    return page;
  });

  /// Loads a page of direct replies to the comment [commentId].
  ///
  /// Paging works as in [listComments]. Each reply carries its own
  /// [Comment.repliesCount], so deeper levels load on demand.
  Future<CommentPage> listReplies(
    String commentId, {
    CommentSort? sort,
    String? cursor,
    int? limit,
  }) => guard(() async {
    final response = await _withToken(
      (bearer) => _api.getCommentRepliesList(
        siteSlug: siteSlug,
        commentId: commentId,
        cursor: cursor,
        limit: limit,
        sortBy: sortTo(sort),
        bearer: bearer,
      ),
    );
    return repliesPageFrom(response);
  });

  /// Loads the comment [commentId], with the first page of its replies in
  /// [Comment.replies] ([repliesLimit] of them, server default 20). Load more
  /// replies with [listReplies].
  Future<Comment> getComment(
    String commentId, {
    CommentSort? sort,
    int? repliesLimit,
  }) => guard(() async {
    final response = await _withToken(
      (bearer) => _api.getCommentFetch(
        siteSlug: siteSlug,
        commentId: commentId,
        limit: repliesLimit,
        sortBy: sortTo(sort),
        bearer: bearer,
      ),
    );
    return commentFrom(response.data, replies: response.data.replies);
  });

  /// Posts a comment on [topic], or a reply when [parentId] is given.
  ///
  /// [bodyHtml] uses the HTML subset comments are stored in. When no user is
  /// signed in, the comment is posted as a guest named [guestName] (or
  /// anonymously without one), if the site allows guests.
  ///
  /// The first comment on a topic creates it: [pageTitle], [pageUrl] (on a
  /// trusted domain) and [pageDescription] describe the page, and default to
  /// what [describeTopic] was told while the topic is not known to exist.
  ///
  /// The returned comment may be [CommentStatus.pending]. A reply may be
  /// attached higher up than [parentId]; see [Comment.parentId].
  Future<Comment> createComment(
    String topic,
    String bodyHtml, {
    String? parentId,
    String? guestName,
    String? guestEmail,
    String? pageTitle,
    String? pageUrl,
    String? pageDescription,
  }) => guard(() async {
    final parent = _parent();
    final page = _existingTopics.contains(topic) ? null : _topicPages[topic];
    final title = _clip(pageTitle ?? page?.title, 300);
    final url = pageUrl ?? page?.webUrl;
    final description = _clip(pageDescription ?? page?.description, 2000);
    final response = await _withToken(
      access: _Access.action,
      (bearer) => _api.postCommentCreate(
        siteSlug: siteSlug,
        topicIdentifier: topic,
        body: api.PostCommentCreateBody(
          body: bodyHtml,
          parentUuid: parentId,
          // The server ignores these for signed-in users.
          authorName: guestName,
          authorEmail: guestEmail,
          pageTitle: title,
          pageUrl: url != null && url.length > 300 ? null : url,
          pageDesc: description,
        ),
        parent: parent,
        bearer: bearer,
      ),
    );
    _existingTopics.add(topic);
    return commentFrom(response.data);
  });

  /// Votes [vote] on the comment [commentId], replacing the user's previous
  /// vote. Requires a signed-in user. Returns the new counts.
  Future<CommentVotes> vote(String commentId, Vote vote) => guard(() async {
    final parent = _parent();
    final response = await _withToken(
      access: _Access.account,
      (bearer) => _api.postVoteCreate(
        siteSlug: siteSlug,
        commentId: commentId,
        body: api.PostVoteCreateBody(value: vote == Vote.up ? 1 : -1),
        parent: parent,
        bearer: bearer!,
      ),
    );
    return votesFrom(response.data.votes);
  });

  /// Removes the user's vote on the comment [commentId]. Requires a signed-in
  /// user. Fails with [ComntoErrorCode.notFound] when there is no vote.
  /// Returns the new counts.
  Future<CommentVotes> clearVote(String commentId) => guard(() async {
    final parent = _parent();
    final response = await _withToken(
      access: _Access.account,
      (bearer) => _api.deleteVoteDelete(
        siteSlug: siteSlug,
        commentId: commentId,
        parent: parent,
        bearer: bearer!,
      ),
    );
    return votesFrom(response.data.votes);
  });

  /// Loads a page of the users who voted [vote] on the comment [commentId],
  /// latest first. Paging works as in [listComments]. Guests' votes are
  /// counted but not listed; see [VoterPage.voters].
  Future<VoterPage> listVoters(
    String commentId,
    Vote vote, {
    String? cursor,
    int? limit,
  }) => guard(() async {
    final response = await _withToken(
      (bearer) => _api.getVoteList(
        siteSlug: siteSlug,
        commentId: commentId,
        value: vote == Vote.up ? 1 : -1,
        cursor: cursor,
        limit: limit,
        bearer: bearer,
      ),
    );
    return voterPageFrom(response);
  });

  /// The members who commented or voted on [topic] (and the moderators, when
  /// the site sets it), for the mention picker: one page of up to 1000, as the
  /// web widget asks. Each with their id and their name, else username.
  Future<List<TopicUser>> _topicUsers(String topic) => guard(() async {
    final response = await send(
      () => _api.getUserList(
        siteSlug: siteSlug,
        topicIdentifier: topic,
        page: 1,
        perPage: 1000,
      ),
    );
    return [
      for (final user in response.data)
        if (user.uuid case final id? when id.isNotEmpty)
          if ([
                plainName(user.name),
                plainName(user.username),
              ].firstWhere((n) => n != null && n.isNotEmpty, orElse: () => null)
              case final label?)
            (
              id: id,
              label: label,
              username: plainName(user.username),
              avatarUrl: user.avatarSmallUrl,
            ),
    ];
  });

  /// Loads the profile of the user [userId] ([MemberAuthor.id]) with a page of
  /// their comments on this site, latest first, leaving out what the current
  /// viewer may not see. Paging works as in [listComments]; [limit] is 1 to 50
  /// (server default 10). Fails with [ComntoErrorCode.notFound] when there is
  /// no such user.
  Future<UserProfilePage> loadUserProfile(
    String userId, {
    String? cursor,
    int? limit,
  }) => guard(() async {
    final response = await _withToken(
      (bearer) => _api.getUserCommentsList(
        siteSlug: siteSlug,
        userIdentifier: userId,
        cursor: cursor,
        limit: limit,
        bearer: bearer,
      ),
    );
    return userProfilePageFrom(response);
  });

  /// Replaces the body of the comment [commentId] with [bodyHtml], in the
  /// HTML subset comments are stored in. Only its author can edit it (and the
  /// site's moderators). The server moderates the new body again, so the
  /// returned comment's [Comment.status] may differ from before.
  ///
  /// The returned comment carries no [Comment.repliesCount] (0) and may carry
  /// no votes of the current user: keep those from the comment you have.
  Future<Comment> editComment(String commentId, String bodyHtml) =>
      guard(() async {
        final parent = _parent();
        final response = await _withToken(
          access: _Access.account,
          (bearer) => _api.putCommentEdit(
            siteSlug: siteSlug,
            commentId: commentId,
            body: api.PutCommentEditBody(body: bodyHtml),
            parent: parent,
            bearer: bearer!,
          ),
        );
        return commentFrom(response.data);
      });

  /// Deletes the comment [commentId]: its author or a moderator of the site.
  /// The comment stays in lists as deleted ([Comment.isDeleted], no body) so
  /// that its replies keep their place, unless the site hides deleted
  /// comments.
  Future<void> deleteComment(String commentId) => guard(() async {
    final parent = _parent();
    await _withToken(
      access: _Access.account,
      (bearer) => _api.deleteCommentDelete(
        siteSlug: siteSlug,
        commentId: commentId,
        parent: parent,
        bearer: bearer!,
      ),
    );
  });

  /// Reports the comment [commentId]. [details] (up to 250 characters) are
  /// required for [ReportReason.other]. Guests can report only if the site
  /// allows it.
  Future<void> report(
    String commentId,
    ReportReason reason, {
    String? details,
  }) => guard(() async {
    final parent = _parent();
    await _withToken(
      access: _Access.action,
      (bearer) => _api.postReportCreate(
        siteSlug: siteSlug,
        commentId: commentId,
        body: api.PostReportCreateBody(
          reason: reportReasonTo(reason),
          details: details,
        ),
        parent: parent,
        bearer: bearer,
      ),
    );
  });

  /// Loads the comment counts of [topics] (1 to [maxSummaryTopics]
  /// identifiers), in the same order.
  ///
  /// With exactly one topic, [previews] (0 to [maxSummaryPreviews]) adds that
  /// many top-level comment previews. Summaries are public and may be up to a
  /// minute old.
  Future<List<TopicSummary>> topicSummaries(
    List<String> topics, {
    int previews = 0,
  }) {
    if (topics.isEmpty || topics.length > maxSummaryTopics) {
      throw ArgumentError.value(
        topics.length,
        'topics',
        'Pass 1 to $maxSummaryTopics topics',
      );
    }
    for (final topic in topics) {
      if (topic.isEmpty || topic.length > 100) {
        throw ArgumentError.value(
          topic,
          'topics',
          'Topic identifiers are 1 to 100 characters',
        );
      }
    }
    if (previews < 0 || previews > maxSummaryPreviews) {
      throw RangeError.range(previews, 0, maxSummaryPreviews, 'previews');
    }
    if (previews > 0 && topics.length != 1) {
      throw ArgumentError.value(
        previews,
        'previews',
        'Previews need exactly one topic',
      );
    }
    return guard(() async {
      final response = await send(
        () => _api.getTopicSummary(
          siteSlug: siteSlug,
          topic: topics,
          previews: previews == 0 ? null : previews,
        ),
      );
      return [for (final s in response.data) topicSummaryFrom(s)];
    });
  }

  /// Uploads an image for use in a comment.
  ///
  /// [bytes] are sent as they are: convert, downscale and strip metadata
  /// first. When [siteSettings] are loaded, the upload is refused before
  /// sending if the site does not allow images or the image is larger than
  /// [SiteSettings.maxImageBytes]. Whether a comment may hold another image
  /// ([SiteSettings.maxImagesPerComment]) is up to the caller.
  ///
  /// [onProgress] reports bytes handed to the HTTP client so far, and the
  /// total. On the web the whole body is read before it is sent, so progress
  /// there reaches the total before the request goes out.
  ///
  /// Cancel with [cancelToken]; the call then fails with
  /// [ComntoErrorCode.cancelled].
  Future<UploadedImage> uploadImage(
    List<int> bytes, {
    void Function(int sent, int total)? onProgress,
    UploadCancelToken? cancelToken,
  }) => guard(() async {
    if (bytes.isEmpty) throw ArgumentError.value(bytes, 'bytes', 'Empty image');
    if (_siteSettings case final site?) {
      if (!site.imagesAllowed) {
        throw const ComntoException(
          ComntoErrorCode.imagesNotAllowed,
          message: 'The site does not allow images',
        );
      }
      if (bytes.length > site.maxImageBytes) {
        throw ComntoException(
          ComntoErrorCode.imageTooLarge,
          message:
              'The image is ${bytes.length} bytes; the limit is '
              '${site.maxImageBytes}',
        );
      }
    }
    final parent = _parent();
    if (cancelToken?.isCancelled ?? false) {
      throw const ComntoException(ComntoErrorCode.cancelled);
    }

    // No bearer: the route ignores identity, and a stale one would get a 401.
    final upload = send(
      () => _api.postImageUpload(
        siteSlug: siteSlug,
        body: _chunked(bytes, onProgress, cancelToken),
        contentLength: bytes.length,
        parent: parent,
        abortTrigger: cancelToken?.whenCancelled,
      ),
      timeout: null,
    );
    if (cancelToken == null) return uploadedImageFrom((await upload).data);

    // Not every http.Client can abort, so stop waiting on cancel either way.
    final done = Completer<api.PostImageUploadResponse>();
    unawaited(
      upload.then(
        (r) => done.isCompleted ? null : done.complete(r),
        onError: (Object e, StackTrace s) =>
            done.isCompleted ? null : done.completeError(e, s),
      ),
    );
    unawaited(
      cancelToken.whenCancelled.then((_) {
        if (!done.isCompleted) {
          done.completeError(const ComntoException(ComntoErrorCode.cancelled));
        }
      }),
    );
    return uploadedImageFrom((await done.future).data);
  });

  static const _uploadChunkBytes = 64 * 1024;

  /// Yields [bytes] in chunks, reporting each one once the HTTP client has
  /// taken it.
  static Stream<List<int>> _chunked(
    List<int> bytes,
    void Function(int sent, int total)? onProgress,
    UploadCancelToken? cancelToken,
  ) async* {
    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    for (var start = 0; start < data.length; start += _uploadChunkBytes) {
      if (cancelToken?.isCancelled ?? false) return;
      final end = min(start + _uploadChunkBytes, data.length);
      yield Uint8List.sublistView(data, start, end);
      onProgress?.call(end, data.length);
    }
  }

  /// Closes the HTTP client if this client created it, and releases
  /// [currentUser].
  void close() {
    _session.dispose();
    if (_ownsHttp) _http.close();
  }

  String _parent() {
    final domain = trustedDomain ?? _siteSettings?.primaryDomain;
    if (domain == null) {
      throw StateError(
        'No trusted domain for writes: load a page with includeSite: true '
        'first, or pass trustedDomain to ComntoClient.',
      );
    }
    return domain.contains('://') ? domain : 'https://$domain';
  }

  /// Runs [call] with the current token, if any. On a 401 for the token,
  /// renews it once and retries once. When the session cannot be renewed,
  /// reads go on as a guest; actions that need an account first try to sign
  /// the user in (see [_afterSignIn]).
  Future<T> _withToken<T>(
    Future<T> Function(String? bearer) call, {
    _Access access = _Access.read,
  }) async {
    // Never act as a user who has left the host app.
    if (access != _Access.read) await _session.checkHostUser();
    final token = await _session.accessToken();
    if (token == null && access == _Access.account) {
      return _afterSignIn(
        call,
        const ComntoException(
          ComntoErrorCode.signInRequired,
          message: 'Sign-in required',
        ),
      );
    }
    try {
      return await send(() => call(token));
    } on ApiException catch (e) {
      if (token != null &&
          e.statusCode == 401 &&
          refreshableUnauthorized(e.code)) {
        final fresh = await _refreshAfter(token);
        if (fresh != null) return send(() => call(fresh));
        // The session ended.
        if (access == _Access.read) return send(() => call(null));
        return _afterSignIn(call, e);
      }
      if (token == null &&
          access == _Access.action &&
          codeFor(e.statusCode, e.code) == ComntoErrorCode.signInRequired) {
        return _afterSignIn(call, e);
      }
      rethrow;
    }
  }

  /// Signs the user in for an action that needs an account, then retries
  /// [call] once. Throws [error] when no session results.
  Future<T> _afterSignIn<T>(
    Future<T> Function(String? bearer) call,
    Exception error,
  ) async {
    if (!await _session.signInForAction()) throw error;
    final token = await _session.accessToken();
    return send(() => call(token));
  }

  /// Returns a token to retry with, or null when the session ended.
  Future<String?> _refreshAfter(String refused) async {
    // Another request may have refreshed while this one was in flight.
    final current = await _session.accessToken();
    if (current != null && current != refused) return current;
    final refreshed = await (_refreshing ??= _session.refresh().whenComplete(
      () => _refreshing = null,
    ));
    return refreshed ? _session.accessToken() : null;
  }
}

/// What [ComntoClient.describeTopic] was told.
class _TopicPage {
  const _TopicPage({this.url, this.title, this.description});

  final String? url;
  final String? title;
  final String? description;

  /// [url] if the server can take it: it reads any other address's first part
  /// as a host, and refuses the request when that is not a trusted domain.
  String? get webUrl {
    final scheme = Uri.tryParse(url ?? '')?.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https' ? url : null;
  }
}

/// What a request does without a signed-in user.
enum _Access {
  /// Reads as a guest.
  read,

  /// Posts as a guest if the site allows it, else asks the user to sign in.
  action,

  /// Always needs an account.
  account,
}

// For the package's own widgets; not exported.

/// The address [ComntoClient.describeTopic] was given for [topic].
String? clientTopicUrl(ComntoClient client, String topic) =>
    client._topicPages[topic]?.url;

/// A member of a topic, for the mention picker: id, name (else username),
/// username and small avatar.
typedef TopicUser = ({
  String id,
  String label,
  String? username,
  String? avatarUrl,
});

/// See [ComntoClient._topicUsers].
Future<List<TopicUser>> clientTopicUsers(ComntoClient client, String topic) =>
    client._topicUsers(topic);

/// The name, e-mail and anonymous choice [client]'s guest posts with.
GuestDetails clientGuestDetails(ComntoClient client) => client._guest;

/// Whether [client] holds a session (tokens), whether or not its user has
/// been loaded.
bool clientHasSession(ComntoClient client) => client._session.hasSession;

/// Restores a stored session or exchanges the host's SSO token if one is due,
/// so that what the client requests next goes out as the right user.
Future<void> clientSessionReady(ComntoClient client) =>
    client._session.accessToken();

/// Ends an SSO session whose user has left the host app (no token any more).
Future<void> clientCheckHostUser(ComntoClient client) =>
    client._session.checkHostUser();

/// Moves when who the client's requests are made as changes: a sign-in, a
/// sign-out, a different user. Not on a token refresh.
ValueListenable<int> clientIdentity(ComntoClient client) =>
    client._session.identity;

/// Whether the last [clientIdentity] change came from renewing a session
/// during a request, which that request then retried as the new identity.
bool clientIdentityRenewed(ComntoClient client) =>
    client._session.identityRenewed;

/// Runs [client]'s sign-in flow for an action a guest cannot take (SSO, else
/// the prompt: the one of [clientWithSignInPrompt] when inside it, else the
/// host's `onSignInRequired`). True when a session exists afterwards.
Future<bool> clientSignInForAction(ComntoClient client) =>
    client._session.signInForAction();

/// Runs [body] with [prompt] as the client's way to ask the user to sign
/// in, for every call it makes (a zone value, so the client's own
/// sign-in-required path, deep inside a vote or a post, uses it too). The
/// package's widgets ask through this; the host's `onSignInRequired` stays
/// for hosts that call [ComntoClient] directly.
Future<T> clientWithSignInPrompt<T>(
  Future<void> Function() prompt,
  Future<T> Function() body,
) => runZoned(body, zoneValues: {signInPromptKey: prompt});

/// The server's realtime decision from [topic]'s last first page, or null.
RealtimeDecision? clientRealtime(ComntoClient client, String topic) =>
    client._realtime[topic];

/// The address of the socket a [decision] opens.
Uri clientRealtimeSocketUrl(ComntoClient client, RealtimeDecision decision) {
  final base = client._baseUrl;
  return base.replace(
    scheme: base.scheme == 'http' ? 'ws' : 'wss',
    path: '/app/v1/ws/${Uri.encodeComponent(decision.topicId!)}',
    queryParameters: {'site': client.siteSlug, 'ticket': decision.ticket!},
  );
}
