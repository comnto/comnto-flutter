import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// TEST ONLY: signs SSO tokens inside the app, so SSO can be tried without a
/// backend. A real app gets its tokens from its own server and never ships the
/// site's SSO secret: anyone holding it can sign in as any user of the site.
///
/// Read from `config/sso_test.json` (git-ignored; copy
/// `config/sso_test.example.json`).
class SsoTestConfig {
  const SsoTestConfig({this.secret = '', this.user = const {}});

  final String secret;

  /// The token's user claims: `user_id`, and optionally `name`, `email`,
  /// `username`, `avatar`.
  final Map<String, Object?> user;

  bool get isSet => secret.isNotEmpty && '${user['user_id'] ?? ''}'.isNotEmpty;

  static Future<SsoTestConfig> load(AssetBundle bundle) async {
    try {
      final json = jsonDecode(await bundle.loadString('config/sso_test.json'));
      if (json is! Map<String, Object?>) return const SsoTestConfig();
      final user = json['user'];
      return SsoTestConfig(
        secret: (json['sso_secret'] as String?)?.trim() ?? '',
        user: user is Map<String, Object?> ? user : const {},
      );
    } catch (e) {
      debugPrint('config/sso_test.json not loaded: $e');
      return const SsoTestConfig();
    }
  }

  /// A token for [siteSlug], good for 10 minutes from [now].
  String mint(String siteSlug, {DateTime? now}) {
    final seconds = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    final claims = jsonEncode({
      for (final entry in user.entries)
        if ('${entry.value ?? ''}'.isNotEmpty) entry.key: entry.value,
      'site': siteSlug,
      'iat': seconds,
      'exp': seconds + 600,
    });
    final payload = base64Url
        .encode(utf8.encode(claims))
        .replaceAll('=', '');
    final signature = Hmac(
      sha256,
      utf8.encode(secret),
    ).convert(utf8.encode(payload));
    return '$payload.$signature';
  }
}
