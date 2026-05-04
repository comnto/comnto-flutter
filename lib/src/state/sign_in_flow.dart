// The one path every action of the package's widgets takes when it needs a
// signed-in user; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import '../auth/callbacks.dart';
import '../data/client.dart';
import '../data/errors.dart';

/// Asks a guest to sign in for [action] (the widgets' sign-in sheet, the
/// host's callback or a snackbar). Completes when that is over, signed in
/// or not; false when nothing could be shown.
typedef SignInPrompt = Future<bool> Function(CommentsAuthAction action);

/// Runs [body], an action that may need an account. When the client finds
/// it does (no session, or a guest the site refuses), [prompt] asks the
/// user, and the action is retried once if they signed in. Without a
/// [prompt] the client's own flow runs (the host's `onSignInRequired`).
///
/// A `signInRequired` failure that reaches the caller after the prompt was
/// shown needs no message of its own; [onNotShown] runs when the prompt
/// could show nothing.
Future<T> runWithSignIn<T>({
  required ComntoClient client,
  required CommentsAuthAction action,
  required SignInPrompt? prompt,
  required Future<T> Function() body,
  void Function()? onNotShown,
}) {
  if (prompt == null) return body();
  var asked = false;
  Future<void> ask() async {
    asked = true;
    if (!await prompt(action)) onNotShown?.call();
  }

  return clientWithSignInPrompt(ask, () async {
    try {
      return await body();
    } on ComntoException catch (e) {
      if (e.code != ComntoErrorCode.signInRequired || asked) rethrow;
      // A session the server does not take for this action (for example a
      // Comnto account on an SSO-only site): sign in again, retry once.
      if (!await clientSignInForAction(client)) rethrow;
      return body();
    }
  });
}

/// Signs a guest in for [action] before it starts (opening the reply
/// composer or the report sheet). True when a session exists afterwards.
Future<bool> signInFirst({
  required ComntoClient client,
  required CommentsAuthAction action,
  required SignInPrompt? prompt,
  void Function()? onNotShown,
}) => runWithSignIn(
  client: client,
  action: action,
  prompt: prompt,
  onNotShown: onNotShown,
  body: () => clientSignInForAction(client),
);
