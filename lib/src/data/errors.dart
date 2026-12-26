import '../generated/api.dart';
import '../generated/models.dart' show ErrorCode;

/// What went wrong in a [ComntoException], grouped by how an app reacts.
///
/// Several server situations share one value when the reaction is the same;
/// [ComntoException.serverCode] keeps the server's own code for logs and
/// finer handling.
enum ComntoErrorCode {
  /// The request did not reach the server, or the connection failed. Retry
  /// later.
  network,

  /// The request was cancelled by the caller.
  cancelled,

  /// The server answered with a body the package could not read.
  invalidResponse,

  /// The action needs a signed-in user: there is none, the site does not
  /// accept guests for it, or the session ended and could not be renewed.
  /// Ask the user to sign in.
  signInRequired,

  /// The signed-in account belongs to another site. Sign out, then sign in
  /// with an account of this site.
  accountNotAvailable,

  /// A sign-in attempt failed (for example the one-time sign-in code expired).
  /// The user can try again.
  signInFailed,

  /// The email or password is wrong. Accounts made through Google have no
  /// password and fail this way too.
  invalidCredentials,

  /// An account already uses this email. Sign in instead.
  emailTaken,

  /// The site does not offer this feature, for example SSO on a site whose
  /// plan does not include it, or a sign-in provider the server does not
  /// support. Retrying will not help; offer another way.
  featureUnavailable,

  /// The app or the site is set up wrongly: unknown site slug, a trusted
  /// domain the site does not list, an SSO token the site refuses, or a bad
  /// sign-in return address. The user cannot fix this; the developer must.
  configuration,

  /// The site is over its usage allowance. Comments are unavailable for now.
  siteUsageExceeded,

  /// The user is banned from the site.
  banned,

  /// The action is not allowed for this user (for example reporting their own
  /// comment).
  forbidden,

  /// The topic no longer accepts comments.
  topicClosed,

  /// The comment (or the comment replied to) does not exist or is no longer
  /// visible.
  notFound,

  /// There is no vote to clear on the comment.
  voteNotFound,

  /// The request was rejected field by field; see
  /// [ComntoException.fieldErrors].
  validationFailed,

  /// The comment was refused for a content rule without a more specific
  /// value here (mentions or links). See [ComntoException.serverCode].
  invalidContent,

  /// The comment is empty.
  commentEmpty,

  /// The comment is too long, in visible text or in markup.
  commentTooLong,

  /// The site does not accept images.
  imagesNotAllowed,

  /// The comment has more images than the site allows.
  tooManyImages,

  /// The comment repeats a recent one.
  duplicateComment,

  /// The report reason requires details.
  reportDetailsRequired,

  /// The image is larger than the site allows.
  imageTooLarge,

  /// The file is not an image the server accepts.
  unsupportedImage,

  /// Too many requests; see [ComntoException.retryAfter].
  rateLimited,

  /// The server failed. Retry later.
  server,

  /// An error this version of the package does not know.
  unknown,
}

/// An error from a Comnto request.
final class ComntoException implements Exception {
  /// Creates an exception.
  const ComntoException(
    this.code, {
    this.serverCode,
    this.message,
    this.statusCode,
    this.retryAfter,
    this.fieldErrors = const {},
  });

  /// What went wrong.
  final ComntoErrorCode code;

  /// The server's identifier of the error (for example `comment_too_long`),
  /// exactly as sent, including identifiers newer than this package. Null
  /// when the server sent none or the error did not come from the server.
  final String? serverCode;

  /// The server's message, or a description from the package. Meant for
  /// logs; show your own text based on [code].
  final String? message;

  /// The HTTP status, or null when no response was received or the package
  /// refused the request before sending it.
  final int? statusCode;

  /// How long to wait before trying again, when the server says so.
  final Duration? retryAfter;

  /// Messages per request field, when the server rejected fields.
  final Map<String, List<String>> fieldErrors;

  @override
  String toString() =>
      'ComntoException(${code.name}'
      '${serverCode == null ? '' : ', $serverCode'}'
      '${statusCode == null ? '' : ', $statusCode'}'
      '${message == null ? '' : ', $message'})';
}

/// Maps a non-2xx response to a [ComntoException].
ComntoException exceptionFromApi(ApiException e, {DateTime? now}) =>
    ComntoException(
      codeFor(e.statusCode, e.code),
      serverCode: e.code,
      message: e.error,
      statusCode: e.statusCode,
      retryAfter: _retryAfter(e, now ?? DateTime.now()),
      fieldErrors: e.issues ?? const {},
    );

/// Whether a 401 with this server code is worth a token refresh: an expired
/// or unreadable access token, or a 401 the package cannot place.
bool refreshableUnauthorized(String? serverCode) =>
    switch (ErrorCode.fromJson(serverCode)) {
      ErrorCode.tokenExpired || ErrorCode.tokenInvalid => true,
      ErrorCode.unknown => true,
      _ => false,
    };

/// The [ComntoErrorCode] for a server code, falling back on [status] when the
/// code is missing or newer than this package.
ComntoErrorCode codeFor(int status, String? serverCode) =>
    switch (ErrorCode.fromJson(serverCode)) {
      ErrorCode.unauthorized ||
      ErrorCode.tokenExpired ||
      ErrorCode.tokenInvalid ||
      ErrorCode.refreshTokenInvalid ||
      ErrorCode.guestCommentsDisabled ||
      ErrorCode.guestReportsDisabled => ComntoErrorCode.signInRequired,
      ErrorCode.accountSiteMismatch => ComntoErrorCode.accountNotAvailable,
      ErrorCode.invalidGrant => ComntoErrorCode.signInFailed,
      ErrorCode.invalidCredentials => ComntoErrorCode.invalidCredentials,
      ErrorCode.emailTaken => ComntoErrorCode.emailTaken,
      ErrorCode.ssoNotConfigured ||
      ErrorCode.providerUnsupported => ComntoErrorCode.featureUnavailable,
      ErrorCode.invalidSiteSlug ||
      ErrorCode.untrustedDomain ||
      ErrorCode.parentRequired ||
      ErrorCode.invalidReturnTo ||
      ErrorCode.invalidCodeChallenge ||
      ErrorCode.ssoTokenMalformed ||
      ErrorCode.ssoSignatureInvalid ||
      ErrorCode.ssoTokenExpired ||
      ErrorCode.ssoSiteMismatch => ComntoErrorCode.configuration,
      ErrorCode.siteUsageExceeded => ComntoErrorCode.siteUsageExceeded,
      ErrorCode.banned => ComntoErrorCode.banned,
      ErrorCode.forbidden ||
      ErrorCode.cannotReportOwnComment => ComntoErrorCode.forbidden,
      ErrorCode.topicClosed => ComntoErrorCode.topicClosed,
      ErrorCode.notFound ||
      ErrorCode.commentNotFound ||
      ErrorCode.parentCommentNotFound ||
      ErrorCode.notificationNotFound ||
      ErrorCode.userNotFound => ComntoErrorCode.notFound,
      ErrorCode.voteNotFound => ComntoErrorCode.voteNotFound,
      // Account management and batch routes the package does not call.
      ErrorCode.validationFailed ||
      ErrorCode.currentPasswordRequired ||
      ErrorCode.currentPasswordIncorrect ||
      ErrorCode.passwordConfirmationMismatch ||
      ErrorCode.noChanges ||
      ErrorCode.usernameInvalid ||
      ErrorCode.usernameTaken ||
      ErrorCode.batchTooLarge => ComntoErrorCode.validationFailed,
      ErrorCode.mentionsDisabled ||
      ErrorCode.tooManyMentions ||
      ErrorCode.linkTooLong ||
      ErrorCode.tooManyLinks => ComntoErrorCode.invalidContent,
      ErrorCode.commentEmpty => ComntoErrorCode.commentEmpty,
      ErrorCode.commentTooLong ||
      ErrorCode.commentMarkupTooLarge => ComntoErrorCode.commentTooLong,
      ErrorCode.imagesDisabled => ComntoErrorCode.imagesNotAllowed,
      ErrorCode.tooManyImages => ComntoErrorCode.tooManyImages,
      ErrorCode.duplicateComment => ComntoErrorCode.duplicateComment,
      ErrorCode.reportDetailsRequired => ComntoErrorCode.reportDetailsRequired,
      ErrorCode.imageTooLarge => ComntoErrorCode.imageTooLarge,
      ErrorCode.imageEmpty ||
      ErrorCode.unsupportedFileType => ComntoErrorCode.unsupportedImage,
      ErrorCode.rateLimited ||
      ErrorCode.commentThrottled ||
      ErrorCode.reportThrottled => ComntoErrorCode.rateLimited,
      ErrorCode.internalError => ComntoErrorCode.server,
      ErrorCode.unknown => switch (status) {
        400 => ComntoErrorCode.validationFailed,
        401 => ComntoErrorCode.signInRequired,
        403 => ComntoErrorCode.forbidden,
        404 => ComntoErrorCode.notFound,
        422 => ComntoErrorCode.invalidContent,
        429 => ComntoErrorCode.rateLimited,
        >= 500 && < 600 => ComntoErrorCode.server,
        _ => ComntoErrorCode.unknown,
      },
    };

Duration? _retryAfter(ApiException e, DateTime now) {
  if (e.waitSeconds case final seconds?) return Duration(seconds: seconds);
  if (e.statusCode != 429) return null;
  if (int.tryParse(e.headers['retry-after'] ?? '') case final seconds?) {
    return Duration(seconds: seconds);
  }
  // Upload throttling sends only the window's reset time, in epoch seconds.
  if (int.tryParse(e.headers['x-ratelimit-reset'] ?? '') case final reset?) {
    final wait = DateTime.fromMillisecondsSinceEpoch(
      reset * 1000,
    ).difference(now);
    return wait.isNegative ? Duration.zero : wait;
  }
  return null;
}
