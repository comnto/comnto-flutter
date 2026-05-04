import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The tokens of a signed-in session.
final class ComntoSessionTokens {
  /// Creates session tokens.
  const ComntoSessionTokens({
    required this.accessToken,
    required this.refreshToken,
    this.viaSso = false,
  });

  /// Sent with requests to act as the signed-in user.
  final String accessToken;

  /// Exchanged for new tokens when the access token expires.
  final String refreshToken;

  /// Whether the session came from the site's SSO, not a Comnto account. Keep
  /// it in a custom store: without it a restored SSO session reads as a Comnto
  /// one, and `ComntoClient.isSsoSession` is wrong until the next sign-in.
  final bool viaSso;
}

/// Keeps the signed-in session between app runs.
///
/// The package reads the store once, before its first request, and writes it
/// whenever the tokens change. Implement it to keep tokens somewhere other
/// than [ComntoSecureTokenStore]; the tokens are credentials, so keep them as
/// safe as your own.
abstract interface class ComntoTokenStore {
  /// The stored tokens, or null when there is no session.
  Future<ComntoSessionTokens?> read();

  /// Replaces the stored tokens.
  Future<void> write(ComntoSessionTokens tokens);

  /// Removes the stored tokens.
  Future<void> clear();
}

/// The default [ComntoTokenStore]: the platform's secure storage.
///
/// On iOS the Keychain; on Android values encrypted with a key held in the
/// Android Keystore. On the web, browser storage encrypted with a key kept
/// beside it, which protects little against scripts running on the page.
final class ComntoSecureTokenStore implements ComntoTokenStore {
  /// Creates a store that keeps the session under [key].
  ComntoSecureTokenStore({this.key = 'comnto.session'});

  /// The storage key of the session.
  final String key;

  static const _storage = FlutterSecureStorage();

  @override
  Future<ComntoSessionTokens?> read() async {
    final raw = await _storage.read(key: key);
    if (raw == null) return null;
    try {
      return switch (jsonDecode(raw)) {
        {'access': final String access, 'refresh': final String refresh} &&
            final Map<String, Object?> json =>
          ComntoSessionTokens(
            accessToken: access,
            refreshToken: refresh,
            viaSso: json['sso'] == true,
          ),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(ComntoSessionTokens tokens) => _storage.write(
    key: key,
    value: jsonEncode({
      'access': tokens.accessToken,
      'refresh': tokens.refreshToken,
      if (tokens.viaSso) 'sso': true,
    }),
  );

  @override
  Future<void> clear() => _storage.delete(key: key);
}
