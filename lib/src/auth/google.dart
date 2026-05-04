// Google sign-in through the system browser; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../data/errors.dart';
import '../data/transport.dart';
import '../generated/api.dart';
import '../generated/operations.dart' as api;

/// Opens `url` in a browser and completes with the URL the page finally sent
/// the user to, on `callbackScheme`.
abstract interface class AuthBrowser {
  Future<String> authenticate({
    required Uri url,
    required String callbackScheme,
  });
}

/// The system browser (Custom Tabs / Auth Tab on Android,
/// ASWebAuthenticationSession on iOS).
final class SystemAuthBrowser implements AuthBrowser {
  const SystemAuthBrowser();

  @override
  Future<String> authenticate({
    required Uri url,
    required String callbackScheme,
  }) => FlutterWebAuth2.authenticate(
    url: url.toString(),
    callbackUrlScheme: callbackScheme,
  );
}

/// Platform access, replaceable in tests.
abstract final class GooglePlatform {
  static AuthBrowser browser = const SystemAuthBrowser();

  static bool Function() isSupported = _isMobile;

  /// The app's id (Android application id, iOS bundle id).
  static Future<String> Function() appId = _packageName;

  static void reset() {
    browser = const SystemAuthBrowser();
    isSupported = _isMobile;
    appId = _packageName;
  }
}

bool _isMobile() =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<String> _packageName() async =>
    (await PackageInfo.fromPlatform()).packageName;

/// The path of the return address; only the scheme routes it to the app.
const returnPath = '/comnto-auth';

// RFC 3986 scheme, lower case: the browser lower-cases the scheme it returns
// to, and Android matches schemes case-sensitively.
final _scheme = RegExp(r'^[a-z][a-z0-9+.-]*$');

/// A PKCE code verifier (RFC 7636): 32 random bytes, base64url, 43 characters.
String newCodeVerifier([Random? random]) {
  final r = random ?? Random.secure();
  return _base64Url(List<int>.generate(32, (_) => r.nextInt(256)));
}

/// The S256 challenge for [verifier].
String codeChallenge(String verifier) =>
    _base64Url(sha256.convert(ascii.encode(verifier)).bytes);

String _base64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

Future<String> callbackScheme(String? override) async {
  final scheme = override ?? (await GooglePlatform.appId()).toLowerCase();
  if (!_scheme.hasMatch(scheme)) {
    throw ArgumentError.value(
      scheme,
      'googleCallbackScheme',
      override == null
          ? 'The app id is not a valid URL scheme; pass googleCallbackScheme '
                'to ComntoClient'
          : 'Not a URL scheme: use lower-case letters, digits, "+", "." and '
                '"-", starting with a letter',
    );
  }
  return scheme;
}

/// Runs the browser leg and exchanges the one-time code for a session.
Future<api.PostAuthTokenResponse> googleSignIn(
  ComntoRawApi raw, {
  String? scheme,
}) async {
  if (!GooglePlatform.isSupported()) {
    throw UnsupportedError(
      'Google sign-in is available on Android and iOS only. On the web, '
      'use guest access or SSO.',
    );
  }
  final callback = await callbackScheme(scheme);
  final verifier = newCodeVerifier();
  final url = raw.getAppSocialAuthStartUri(
    provider: 'google',
    mode: api.GetAppSocialAuthStartMode.app,
    returnTo: '$callback:$returnPath',
    codeChallenge: codeChallenge(verifier),
    codeChallengeMethod: api.GetAppSocialAuthStartCodeChallengeMethod.s256,
  );

  final String result;
  try {
    result = await GooglePlatform.browser.authenticate(
      url: url,
      callbackScheme: callback,
    );
  } on PlatformException catch (e) {
    if (e.code == 'CANCELED') {
      throw const ComntoException(ComntoErrorCode.cancelled);
    }
    throw ComntoException(
      ComntoErrorCode.signInFailed,
      message: 'Browser: ${e.code} ${e.message ?? ''}'.trim(),
    );
  }

  final params = Uri.tryParse(result)?.queryParameters ?? const {};
  if (params['error'] case final error?) {
    throw ComntoException(
      error == 'access_denied'
          ? ComntoErrorCode.cancelled
          : ComntoErrorCode.signInFailed,
      serverCode: error,
      message: 'Google sign-in returned $error',
    );
  }
  final code = params['code'];
  if (code == null || code.isEmpty) {
    throw const ComntoException(
      ComntoErrorCode.signInFailed,
      message: 'The sign-in page returned no code',
    );
  }
  return guard(
    () => send(
      () => raw.postAuthToken(
        body: api.PostAuthTokenBody(code: code, codeVerifier: verifier),
      ),
    ),
  );
}
