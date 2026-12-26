import 'dart:async';

import '../data/models.dart';

/// Returns a freshly signed SSO token for the user signed in to the host app,
/// or null when nobody is signed in there.
///
/// The package calls it for every SSO exchange, so sign a new token each time
/// (SSO tokens are short-lived), usually by asking your own backend.
///
/// Returning null or an empty token when the host's user signs out also ends
/// the stored session: when the client starts, when a comment list loads and
/// before an action such as a vote (so it is called for those too; return null
/// without any network call when nobody is signed in). A list already on screen
/// finds out at its next load or action, so call `ComntoClient.signOut` as well
/// for it to change at once. A callback that throws leaves the session as it
/// is; with no session the user stays a guest, and it is asked again on the
/// next request.
///
/// A stored SSO session is exchanged again with a fresh token when the client
/// starts, and later whenever the token names a different `user_id`, so a
/// change of user in the host app reaches the comments.
typedef ComntoSsoTokenCallback = Future<String?> Function();

/// Asks the user to sign in, for an action a guest cannot take (for example
/// voting, or commenting on a site without guest comments).
///
/// Complete the future once the user has signed in or given up. The action
/// is then retried once if a session exists: because the callback called
/// `ComntoClient.signInWithGoogle`, or because the host signed its own user
/// in and the SSO exchange that follows succeeds. Otherwise the action fails
/// with `ComntoErrorCode.signInRequired`. Concurrent actions share one call.
typedef ComntoSignInRequiredCallback = Future<void> Function();

/// What a guest tried to do when the comments asked them to sign in.
enum CommentsAuthAction {
  /// An up vote.
  like,

  /// A down vote.
  dislike,

  /// Replying to a comment.
  reply,

  /// Reporting a comment.
  report,

  /// Posting a comment from the composer.
  comment,

  /// The "Sign in" button of the comments.
  signInButton,
}

/// Opens the host app's own sign-in, on a site that accepts only its own
/// accounts (SSO only). [action] says what the user was doing.
///
/// The ready-made comments call it from their "Sign in" button and for any
/// action that needs an account; on other sites they show the package's own
/// sign-in sheet instead. Sign the user in and pass their SSO token the
/// usual way (the `ssoToken` callback of `ComntoClient`, or
/// `ComntoClient.signInWithSso`). If the returned future completes after
/// that, the action that asked is retried once; complete it right away to
/// let the user try again themselves.
typedef CommentsSignInRequestedCallback =
    FutureOr<void> Function(CommentsAuthAction action);

/// Shows the comment [commentId] of [topic] in the host app, after the reader
/// chose "View comment" in a user's profile.
///
/// The package never navigates on its own: without this callback the button is
/// not shown. The profile closes first.
typedef CommentsOpenCommentCallback =
    FutureOr<void> Function(CommentTopicInfo topic, String commentId);
