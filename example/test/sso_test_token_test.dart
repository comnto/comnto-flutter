import 'dart:convert';

import 'package:comnto_example/sso_test_token.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const config = SsoTestConfig(
    secret: 's3cret',
    user: {'user_id': 'u1', 'name': 'نور', 'avatar': ''},
  );
  final now = DateTime.utc(2026, 11, 6, 12);
  final seconds = now.millisecondsSinceEpoch ~/ 1000;

  test('the signature covers the payload as the server checks it', () {
    final parts = config.mint('example-site', now: now).split('.');
    expect(parts, hasLength(2));
    expect(parts[0], isNot(contains('=')));
    expect(
      parts[1],
      Hmac(
        sha256,
        utf8.encode('s3cret'),
      ).convert(utf8.encode(parts[0])).toString(),
    );
  });

  test('claims: site, ten minutes, no blanks', () {
    final payload = config.mint('example-site', now: now).split('.').first;
    final bytes = base64Url.decode(base64Url.normalize(payload));
    expect(jsonDecode(utf8.decode(bytes)), {
      'user_id': 'u1',
      'name': 'نور',
      'site': 'example-site',
      'iat': seconds,
      'exp': seconds + 600,
    });
  });

  test('needs a secret and a user id', () {
    expect(config.isSet, isTrue);
    expect(const SsoTestConfig(user: {'user_id': 'u1'}).isSet, isFalse);
    expect(const SsoTestConfig(secret: 'x').isSet, isFalse);
  });
}
