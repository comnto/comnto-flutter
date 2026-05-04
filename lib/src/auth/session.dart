// The signed-in session behind a ComntoClient; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/access_token_provider.dart';
import '../data/errors.dart';
import '../data/mapping.dart';
import '../data/models.dart';
import '../data/transport.dart';
import '../generated/api.dart';
import '../generated/models.dart' as api;
import '../generated/operations.dart' as api;
import 'callbacks.dart';
import 'google.dart';
import 'token_store.dart';

/// Holds the session tokens, renews them, and signs in through SSO, email and
/// password, Google or the host's sign-in callback.
/// Zone key under which the package's widgets put their own sign-in
/// prompt for the actions they run, in place of the host's
/// `onSignInRequired` (see `clientWithSignInPrompt`).
final Object signInPromptKey = Object();

class AuthSession implements AccessTokenProvider {
  AuthSession({
    required this._api,
    required this._siteSlug,
    required this._store,
    this._ssoToken,
    this._onSignInRequired,
  });

  final ComntoRawApi _api;
  final String _siteSlug;
  final ComntoTokenStore _store;
  final ComntoSsoTokenCallback? _ssoToken;
  final ComntoSignInRequiredCallback? _onSignInRequired;

  final _user = ValueNotifier<ComntoUser?>(null);
  ComntoSessionTokens? _tokens;

  // Who requests are made as. Moves on a sign-in, a sign-out and a change of
  // user; not on a token refresh, nor when a restored session's user loads.
  final _identity = ValueNotifier<int>(0);
  var _renewing = false;
  var _identityRenewed = false;

  // Bumped on every sign-in and sign-out, so work started before one cannot
  // overwrite its result.
  var _generation = 0;
  Future<void>? _restored;
  Future<void>? _autoSso;
  Future<ComntoUser?>? _ssoExchange;
  Future<bool>? _signingIn;
  Future<void>? _hostCheck;
  Future<void>? _startupHostCheck;

  // Bumped when a session ends, so an SSO exchange under way cannot sign the
  // user back in after the host signed them out.
  var _endings = 0;

  // Set by sso_not_configured: the site offers no SSO, so stop asking.
  var _ssoUnavailable = false;

  // The host's `user_id` in the SSO token the session was made from; null
  // for a restored session (until its first check) or an unreadable token.
  String? _ssoSubject;

  // Whether an SSO exchange has confirmed the session's user in this run.
  var _ssoConfirmed = false;

  ValueListenable<ComntoUser?> get user => _user;

  ValueListenable<int> get identity => _identity;

  /// Whether the last [identity] change came from renewing an expired session
  /// (the session ended, or SSO signed in again) while a request was being
  /// retried, not from the user signing in or out.
  bool get identityRenewed => _identityRenewed;

  bool get hasSession => _tokens != null;

  bool get isSso => _tokens?.viaSso ?? false;

  bool get _canTrySso => _ssoToken != null && !_ssoUnavailable;

  @override
  Future<String?> accessToken() async {
    await _restore();
    // A stored SSO session may outlive the host's user: the app was signed out
    // while it was closed, or no longer passes `ssoToken`.
    await (_startupHostCheck ??= checkHostUser());
    if (_tokens == null && _canTrySso) await (_autoSso ??= _trySsoQuietly());
    return _tokens?.accessToken;
  }

  /// Renews the access token. With a refresh token the server no longer
  /// accepts, signs in again through SSO when the host has it, else ends the
  /// session.
  @override
  Future<bool> refresh() async {
    await _restore();
    final tokens = _tokens;
    if (tokens == null) return false;
    final generation = _generation;
    try {
      final r = await send(
        () => _api.postAuthRefresh(
          body: api.PostAuthRefreshBody(refreshToken: tokens.refreshToken),
        ),
      );
      if (generation != _generation) return hasSession;
      await _setSession(
        ComntoSessionTokens(
          accessToken: r.token,
          refreshToken: r.refreshToken,
          viaSso: tokens.viaSso,
        ),
      );
      return true;
    } on ApiException catch (e) {
      if (e.statusCode >= 500) throw exceptionFromApi(e);
    }
    // Any 4xx: the refresh token is spent, expired or unreadable.
    if (generation != _generation) return hasSession;
    _renewing = true;
    try {
      if (_canTrySso && await _trySso() != null) return true;
      await _end();
      return false;
    } finally {
      _renewing = false;
    }
  }

  /// Exchanges a fresh SSO token from the host, replacing any session.
  /// Returns null when nobody is signed in to the host app.
  Future<ComntoUser?> signInWithSso() {
    if (_ssoToken == null) {
      throw StateError('Pass ssoToken to ComntoClient to use SSO.');
    }
    return _exchangeSso().onError<SsoCallbackError>(
      (e, stack) => Error.throwWithStackTrace(e.error, stack),
    );
  }

  Future<ComntoUser> signInWithGoogle({String? callbackScheme}) async {
    final r = await googleSignIn(_api, scheme: callbackScheme);
    return _start(r.token, r.refreshToken, r.data);
  }

  Future<ComntoUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final r = await guard(
      () => send(
        () => _api.postAuthLogin(
          body: api.PostAuthLoginBody(email: email, password: password),
        ),
      ),
    );
    return _start(r.token, r.refreshToken, r.data);
  }

  Future<ComntoUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    final r = await guard(
      () => send(
        () => _api.postAuthSignup(
          body: api.PostAuthSignupBody(
            name: name,
            email: email,
            password: password,
          ),
        ),
      ),
    );
    return _start(r.token, r.refreshToken, r.data);
  }

  Future<ComntoUser> _start(
    String token,
    String refreshToken,
    api.SelfUser data,
  ) async {
    final user = userFrom(data);
    await _setSession(
      ComntoSessionTokens(accessToken: token, refreshToken: refreshToken),
      user: user,
    );
    return user;
  }

  /// Gets a session for an action a guest cannot take: SSO first, else the
  /// host's sign-in callback (then SSO again, in case the host signed its
  /// user in). Concurrent actions share one attempt. True when signed in.
  Future<bool> signInForAction() =>
      _signingIn ??= _signInForAction().whenComplete(() => _signingIn = null);

  Future<bool> _signInForAction() async {
    if (_canTrySso && await _trySso() != null) return true;
    final prompt =
        Zone.current[signInPromptKey] as ComntoSignInRequiredCallback? ??
        _onSignInRequired;
    if (prompt == null) return false;
    await prompt();
    if (hasSession) return true;
    return _canTrySso && await _trySso() != null;
  }

  Future<void> signOut() async {
    await _restore();
    // Don't sign straight back in through SSO on the next request.
    _autoSso = Future.value();
    await _end();
  }

  /// Ends an SSO session whose user has left the host app: there is no
  /// `ssoToken` callback any more, or it returns null or an empty token. A
  /// callback that fails says nothing about the user, so the session stays.
  Future<void> checkHostUser() {
    final check = _hostCheck ??= _checkHostUser().whenComplete(
      () => _hostCheck = null,
    );
    _startupHostCheck ??= check;
    return check;
  }

  Future<void> _checkHostUser() async {
    await _restore();
    if (!isSso) return;
    final generation = _generation;
    final callback = _ssoToken;
    if (callback != null) {
      String? token;
      try {
        token = await callback();
      } on Object catch (e) {
        _report(e, 'while checking the host app\'s user');
        return;
      }
      if (token != null && token.isNotEmpty) {
        if (generation == _generation) await _checkSsoUser(token);
        return;
      }
    }
    if (generation != _generation) return;
    _autoSso = Future.value();
    await _end();
  }

  /// The host is signed in, but maybe as someone else: a stored session's
  /// user is unknown, so it is exchanged again; a live one is compared by the
  /// token's `user_id`. A failed exchange keeps the session.
  Future<void> _checkSsoUser(String token) async {
    final subject = ssoTokenSubject(token);
    final known = _ssoSubject;
    if (_ssoConfirmed &&
        (subject == null || known == null || subject == known)) {
      return;
    }
    try {
      await _exchangeSso(token: token);
    } on Object catch (e) {
      _report(e, 'while checking the host app\'s user');
    }
  }

  /// Records [user] as the current user if a session still exists.
  ComntoUser? setUser(ComntoUser user) {
    if (!hasSession) return null;
    return _user.value = user;
  }

  void dispose() {
    _user.dispose();
    _identity.dispose();
  }

  void _identityChanged() {
    _identityRenewed = _renewing;
    _identity.value++;
  }

  // A store that fails (for example secure storage on an insecure web
  // origin) must not break comments: its errors are reported, not thrown.
  Future<void> _restore() => _restored ??= () async {
    final generation = _generation;
    ComntoSessionTokens? stored;
    try {
      stored = await _store.read();
    } on Object catch (e) {
      _report(e, 'while reading the stored session');
    }
    if (generation == _generation) _tokens = stored;
  }();

  /// Exchanges [token], or a fresh one from the host's callback. A callback
  /// that throws fails with [SsoCallbackError].
  Future<ComntoUser?> _exchangeSso({String? token}) => _ssoExchange ??=
      _doExchangeSso(token).whenComplete(() => _ssoExchange = null);

  Future<String?> _hostToken() async {
    try {
      return await _ssoToken!();
    } on Object catch (e, stack) {
      Error.throwWithStackTrace(SsoCallbackError(e), stack);
    }
  }

  Future<ComntoUser?> _doExchangeSso(String? given) async {
    if (_ssoUnavailable) throw _ssoUnavailableError;
    final endings = _endings;
    final token = given ?? await _hostToken();
    if (token == null || token.isEmpty) return null;
    try {
      final r = await send(
        () => _api.postAuthSSO(
          siteSlug: _siteSlug,
          body: api.PostAuthSSOBody(sso: token),
        ),
      );
      if (endings != _endings) return null;
      _ssoSubject = ssoTokenSubject(token);
      _ssoConfirmed = true;
      final user = userFrom(r.data);
      await _setSession(
        ComntoSessionTokens(
          accessToken: r.token,
          refreshToken: r.refreshToken,
          viaSso: true,
        ),
        user: user,
      );
      return user;
    } on ApiException catch (e) {
      final error = exceptionFromApi(e);
      if (error.code == ComntoErrorCode.featureUnavailable) {
        _ssoUnavailable = true;
      }
      throw error;
    }
  }

  static const _ssoUnavailableError = ComntoException(
    ComntoErrorCode.featureUnavailable,
    serverCode: 'sso_not_configured',
    message: 'SSO is not available for this site',
  );

  /// SSO where it is one option among others: a site without SSO, or a
  /// callback that throws, is reported and treated as "no user"; other
  /// failures propagate.
  Future<ComntoUser?> _trySso() async {
    try {
      return await _exchangeSso();
    } on SsoCallbackError catch (e) {
      _report(e.error, 'in the ssoToken callback');
      return null;
    } on ComntoException catch (e) {
      if (e.code != ComntoErrorCode.featureUnavailable) rethrow;
      _report(e, 'while signing in with SSO');
      return null;
    }
  }

  /// SSO on demand, before the first request: a failure leaves the user a
  /// guest. Problems only the developer can fix are reported. A failure that
  /// may pass (a throwing callback, the network) is tried again on the next
  /// request instead of being remembered.
  Future<void> _trySsoQuietly() async {
    try {
      await _exchangeSso();
    } on SsoCallbackError catch (e) {
      _report(e.error, 'in the ssoToken callback');
      _autoSso = null;
    } on ComntoException catch (e) {
      switch (e.code) {
        case ComntoErrorCode.featureUnavailable ||
            ComntoErrorCode.configuration:
          _report(e, 'while signing in with SSO');
        default:
          _autoSso = null;
      }
    }
  }

  Future<void> _setSession(
    ComntoSessionTokens tokens, {
    ComntoUser? user,
  }) async {
    _generation++;
    // The stored session is out of date from here on.
    _restored ??= Future.value();
    _startupHostCheck ??= Future.value();
    final known = _user.value;
    final changed =
        user != null &&
        (_tokens == null ||
            // A restored session's user is unknown: an explicit sign-in may be
            // someone else, while renewing it stays the same person.
            (known == null ? !_renewing : known.id != user.id));
    _tokens = tokens;
    if (user != null) _user.value = user;
    if (changed) _identityChanged();
    try {
      await _store.write(tokens);
    } on Object catch (e) {
      _report(e, 'while saving the session');
    }
  }

  Future<void> _end() async {
    _generation++;
    _ssoSubject = null;
    _ssoConfirmed = false;
    _endings++;
    _restored ??= Future.value();
    final hadSession = _tokens != null;
    _tokens = null;
    _user.value = null;
    if (hadSession) _identityChanged();
    try {
      await _store.clear();
    } on Object catch (e) {
      _report(e, 'while clearing the session');
    }
  }

  // Debug builds only: in release FlutterError.reportError can reach the
  // host's crash reporter, and these problems never break comments.
  static void _report(Object error, String context) {
    if (!kDebugMode) return;
    debugPrint('comnto: $context: $error');
  }
}

/// What the host's `ssoToken` callback threw, so callers can tell it from the
/// package's own errors.
class SsoCallbackError implements Exception {
  const SsoCallbackError(this.error);

  final Object error;

  @override
  String toString() => 'ssoToken callback failed: $error';
}

/// The `user_id` claim of an SSO token in the API's format,
/// `base64url(JSON claims).signature`; null when it can't be read.
@visibleForTesting
String? ssoTokenSubject(String token) {
  final dot = token.lastIndexOf('.');
  if (dot <= 0) return null;
  try {
    final payload = base64Url.normalize(token.substring(0, dot));
    final claims = jsonDecode(utf8.decode(base64Url.decode(payload)));
    return switch (claims) {
      {'user_id': final String id} when id.isNotEmpty => id,
      {'user_id': final num id} => '$id',
      _ => null,
    };
  } on FormatException {
    return null;
  }
}
