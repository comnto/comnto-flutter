import 'dart:convert';

import 'package:comnto/src/auth/google.dart';
import 'package:comnto/src/auth/token_store.dart';
import 'package:comnto/src/data/client.dart';
import 'package:comnto/src/data/errors.dart';
import 'package:comnto/src/data/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../data/fixtures.dart';

/// Answers by "METHOD /path", in order, and records every request.
class FakeServer {
  final requests = <http.Request>[];
  final _routes = <String, List<http.Response Function(http.Request)>>{};

  void on(String route, http.Response Function(http.Request) respond) =>
      (_routes[route] ??= []).add(respond);

  List<http.Request> to(String route) => [
    for (final r in requests)
      if ('${r.method} ${r.url.path}' == route) r,
  ];

  late final client = MockClient((request) async {
    requests.add(request);
    final key = '${request.method} ${request.url.path}';
    final queue = _routes[key];
    if (queue == null || queue.isEmpty) fail('unexpected request $key');
    return queue.removeAt(0)(request);
  });
}

class FakeBrowser implements AuthBrowser {
  FakeBrowser(this.respond);

  final String Function(Uri url) respond;
  final opened = <Uri>[];
  final schemes = <String>[];

  @override
  Future<String> authenticate({
    required Uri url,
    required String callbackScheme,
  }) async {
    opened.add(url);
    schemes.add(callbackScheme);
    return respond(url);
  }
}

const list = 'GET /app/v1/demo/topics/t/comments';
const sso = 'POST /app/v1/demo/sso';
const refresh = 'POST /app/v1/refresh';
const create = 'POST /app/v1/demo/topics/t/comments';
const vote = 'POST /app/v1/demo/comments/c1/vote';
const exchange = 'POST /app/v1/auth/token';
const login = 'POST /app/v1/login';
const signup = 'POST /app/v1/signup';

Matcher throwsCode(ComntoErrorCode code) =>
    throwsA(isA<ComntoException>().having((e) => e.code, 'code', code));

void main() {
  late FakeServer server;
  late MemoryTokenStore store;
  late List<String?> ssoTokens;
  late int prompts;

  setUp(() {
    server = FakeServer();
    store = MemoryTokenStore();
    ssoTokens = [];
    prompts = 0;
  });
  tearDown(GooglePlatform.reset);

  ComntoClient client({
    bool withSso = false,
    Future<void> Function()? onSignInRequired,
    String? googleCallbackScheme,
  }) => ComntoClient(
    siteSlug: 'demo',
    httpClient: server.client,
    tokenStore: store,
    trustedDomain: 'example.com',
    ssoToken: withSso
        ? () async => ssoTokens.isEmpty ? null : ssoTokens.removeAt(0)
        : null,
    onSignInRequired: onSignInRequired,
    googleCallbackScheme: googleCallbackScheme,
  );

  String? bearer(http.Request r) => r.headers['Authorization'];

  group('SSO', () {
    test(
      'signInWithSso exchanges a fresh token and stores the session',
      () async {
        ssoTokens = ['signed.sso-token'];
        server.on(sso, (_) => json(200, sessionJson('a1')));
        server.on(list, (_) => json(200, listJson()));
        final c = client(withSso: true);

        final user = await c.signInWithSso();
        await c.listComments('t');

        expect(jsonDecode(server.to(sso).single.body), {
          'sso': 'signed.sso-token',
        });
        expect(server.to(sso).single.url.queryParameters, isEmpty);
        expect(user?.email, 'sam@example.com');
        expect(c.currentUser.value?.name, 'Sam');
        expect(store.tokens?.accessToken, 'a1');
        expect(bearer(server.to(list).single), 'Bearer a1');
      },
    );

    test('the first request signs in through SSO once, on demand', () async {
      ssoTokens = ['signed.sso-token'];
      server.on(sso, (_) => json(200, sessionJson('a1')));
      server.on(list, (_) => json(200, listJson()));
      server.on(list, (_) => json(200, listJson()));
      final c = client(withSso: true);

      await Future.wait([c.listComments('t'), c.listComments('t')]);

      expect(server.to(sso), hasLength(1));
      expect(server.to(list).map(bearer), ['Bearer a1', 'Bearer a1']);
    });

    test('no host user means a guest, asked once', () async {
      server.on(list, (_) => json(200, listJson()));
      server.on(list, (_) => json(200, listJson()));
      final c = client(withSso: true);

      await c.listComments('t');
      await c.listComments('t');

      expect(server.to(sso), isEmpty);
      expect(server.to(list).map(bearer), [null, null]);
    });

    test(
      'a refresh token the server refuses leads to a new SSO exchange',
      () async {
        store = MemoryTokenStore.of('old');
        ssoTokens = ['fresh.sso-token'];
        server.on(
          list,
          (_) => error(401, 'Unauthorized', code: 'token_expired'),
        );
        server.on(
          refresh,
          (_) => error(401, 'Invalid', code: 'refresh_token_invalid'),
        );
        server.on(sso, (_) => json(200, sessionJson('a2')));
        server.on(list, (_) => json(200, listJson()));
        final c = client(withSso: true);

        await c.listComments('t');

        expect(jsonDecode(server.to(sso).single.body), {
          'sso': 'fresh.sso-token',
        });
        expect(server.to(list).map(bearer), ['Bearer old', 'Bearer a2']);
        expect(store.tokens?.accessToken, 'a2');
        expect(c.currentUser.value, isNotNull);
      },
    );

    String hostToken(String userId) =>
        '${base64Url.encode(utf8.encode(jsonEncode({'user_id': userId}))).replaceAll('=', '')}.sig';

    test(
      'a stored SSO session is exchanged again before use, so a host user '
      'switched while the app was closed does not keep the old session',
      () async {
        store = MemoryTokenStore(
          const ComntoSessionTokens(
            accessToken: 'old',
            refreshToken: 'r',
            viaSso: true,
          ),
        );
        ssoTokens = [hostToken('bob')];
        server.on(sso, (_) => json(200, sessionJson('bob-token')));
        server.on(list, (_) => json(200, listJson()));
        final c = client(withSso: true);

        await c.listComments('t');

        expect(server.to(sso), hasLength(1));
        expect(bearer(server.to(list).single), 'Bearer bob-token');
        expect(store.tokens?.accessToken, 'bob-token');
      },
    );

    test('a live SSO session follows the host to another user', () async {
      ssoTokens = [hostToken('amy'), hostToken('amy'), hostToken('bob')];
      server.on(sso, (_) => json(200, sessionJson('amy-token')));
      server.on(sso, (_) => json(200, sessionJson('bob-token')));
      server.on(list, (_) => json(200, listJson()));
      final c = client(withSso: true);

      await c.signInWithSso();
      await clientCheckHostUser(c);
      expect(server.to(sso), hasLength(1), reason: 'same user: no exchange');
      await clientCheckHostUser(c);
      await c.listComments('t');

      expect(server.to(sso), hasLength(2));
      expect(bearer(server.to(list).single), 'Bearer bob-token');
    });

    test('a throwing ssoToken callback leaves a guest, and is asked again '
        'on the next request', () async {
      var calls = 0;
      final c = ComntoClient(
        siteSlug: 'demo',
        httpClient: server.client,
        tokenStore: store,
        ssoToken: () async {
          calls++;
          if (calls == 1) throw StateError('host backend down');
          return 'host.token';
        },
      );
      server.on(list, (_) => json(200, listJson()));
      server.on(sso, (_) => json(200, sessionJson('a1')));
      server.on(list, (_) => json(200, listJson()));

      await c.listComments('t');
      await c.listComments('t');

      expect(server.to(list).map(bearer), [null, 'Bearer a1']);
    });

    test('signInWithSso passes on what the callback threw', () async {
      final c = ComntoClient(
        siteSlug: 'demo',
        httpClient: server.client,
        tokenStore: store,
        ssoToken: () async => throw StateError('host'),
      );

      await expectLater(c.signInWithSso(), throwsStateError);
    });

    test('sso_not_configured is reported once and never retried', () async {
      final reported = <String>[];
      final previous = debugPrint;
      debugPrint = (message, {wrapWidth}) => reported.add(message ?? '');
      addTearDown(() => debugPrint = previous);

      ssoTokens = ['t1', 't2', 't3'];
      server.on(
        sso,
        (_) => error(401, 'SSO not configured', code: 'sso_not_configured'),
      );
      server.on(list, (_) => json(200, listJson()));
      server.on(list, (_) => json(200, listJson()));
      final c = client(withSso: true);

      await c.listComments('t');
      await c.listComments('t');
      await expectLater(
        c.signInWithSso(),
        throwsCode(ComntoErrorCode.featureUnavailable),
      );

      expect(server.to(sso), hasLength(1));
      expect(reported, hasLength(1));
      expect(server.to(list).map(bearer), [null, null]);
    });
  });

  group('sign-in required', () {
    test(
      'a guest action signs in through the host and is retried once',
      () async {
        server.on(
          create,
          (_) => error(
            403,
            'Guest comments are disabled',
            code: 'guest_comments_disabled',
          ),
        );
        server.on(
          create,
          (_) => json(200, {'success': true, 'data': commentJson('c9')}),
        );
        late ComntoClient c;
        c = client(
          withSso: true,
          onSignInRequired: () async {
            prompts++;
            // The host signs its user in; the package then exchanges SSO.
            ssoTokens.add('after.prompt');
          },
        );
        server.on(sso, (_) => json(200, sessionJson('a1')));

        final comment = await c.createComment('t', '<p>Hi</p>');

        expect(comment.id, 'c9');
        expect(prompts, 1);
        expect(server.to(create).map(bearer), [null, 'Bearer a1']);
      },
    );

    test(
      'a vote as a guest prompts, then votes with the new session',
      () async {
        server.on(exchange, (_) => json(200, sessionJson('g1')));
        server.on(vote, (_) => json(200, votesJson()));
        GooglePlatform.isSupported = () => true;
        GooglePlatform.browser = FakeBrowser(
          (_) => 'app.example:/comnto-auth?code=one',
        );
        late ComntoClient c;
        c = client(
          googleCallbackScheme: 'app.example',
          onSignInRequired: () async {
            prompts++;
            await c.signInWithGoogle();
          },
        );

        await c.vote('c1', Vote.up);

        expect(prompts, 1);
        expect(server.to(vote).map(bearer), ['Bearer g1']);
      },
    );

    test(
      'no session after the prompt: the action fails, prompted once',
      () async {
        server.on(
          create,
          (_) => error(
            403,
            'Guest comments are disabled',
            code: 'guest_comments_disabled',
          ),
        );
        final c = client(onSignInRequired: () async => prompts++);

        await expectLater(
          c.createComment('t', '<p>Hi</p>'),
          throwsCode(ComntoErrorCode.signInRequired),
        );
        expect(prompts, 1);
        expect(server.to(create), hasLength(1));
      },
    );

    test('concurrent actions share one prompt', () async {
      final c = client(onSignInRequired: () async => prompts++);

      await Future.wait([
        expectLater(
          c.vote('c1', Vote.up),
          throwsCode(ComntoErrorCode.signInRequired),
        ),
        expectLater(
          c.vote('c1', Vote.down),
          throwsCode(ComntoErrorCode.signInRequired),
        ),
      ]);

      expect(prompts, 1);
    });

    test('reads never prompt', () async {
      store = MemoryTokenStore.of('old');
      server.on(list, (_) => error(401, 'Unauthorized', code: 'token_expired'));
      server.on(refresh, (_) => error(401, 'x', code: 'refresh_token_invalid'));
      server.on(list, (_) => json(200, listJson()));
      final c = client(onSignInRequired: () async => prompts++);

      await c.listComments('t');

      expect(prompts, 0);
    });
  });

  group('email and password', () {
    test('sign-in sends trimmed email, stores the session', () async {
      server.on(login, (_) => json(200, sessionJson('a1')));
      server.on(list, (_) => json(200, listJson()));
      final c = client();

      final user = await c.signInWithEmail(
        email: ' sam@example.com ',
        password: ' secret pw ',
      );
      await c.listComments('t');

      final request = server.to(login).single;
      expect(jsonDecode(request.body), {
        'email': 'sam@example.com',
        'password': ' secret pw ',
      });
      expect(request.url.queryParameters, isEmpty);
      expect(bearer(request), isNull);
      expect(user.email, 'sam@example.com');
      expect(c.currentUser.value?.name, 'Sam');
      expect(store.tokens?.refreshToken, 'refresh-a1');
      expect(bearer(server.to(list).single), 'Bearer a1');
    });

    test('sign-up sends name, email and password and signs in', () async {
      server.on(signup, (_) => json(200, sessionJson('a2')));
      final c = client();

      await c.signUpWithEmail(
        name: ' Sam ',
        email: 'sam@example.com',
        password: 'password1',
      );

      expect(jsonDecode(server.to(signup).single.body), {
        'name': 'Sam',
        'email': 'sam@example.com',
        'password': 'password1',
      });
      expect(store.tokens?.accessToken, 'a2');
      expect(c.currentUser.value, isNotNull);
    });

    test('errors map by code and leave the session alone', () async {
      store = MemoryTokenStore.of('kept');
      server.on(login, (_) => error(401, 'No', code: 'invalid_credentials'));
      server.on(signup, (_) => error(409, 'Taken', code: 'email_taken'));
      server.on(
        login,
        (_) => json(400, {
          'success': false,
          'error': 'Too short',
          'code': 'validation_failed',
          'issues': {
            'password': ['Too short'],
          },
        }),
      );
      server.on(login, (_) => error(429, 'Later', code: 'rate_limited'));
      final c = client();

      await expectLater(
        c.signInWithEmail(email: 'a@b.co', password: 'wrongpass'),
        throwsCode(ComntoErrorCode.invalidCredentials),
      );
      await expectLater(
        c.signUpWithEmail(name: 'Sam', email: 'a@b.co', password: 'password'),
        throwsCode(ComntoErrorCode.emailTaken),
      );
      await expectLater(
        c.signInWithEmail(email: 'a@b.co', password: 'short'),
        throwsA(
          isA<ComntoException>()
              .having((e) => e.code, 'code', ComntoErrorCode.validationFailed)
              .having((e) => e.fieldErrors, 'fieldErrors', {
                'password': ['Too short'],
              }),
        ),
      );
      await expectLater(
        c.signInWithEmail(email: 'a@b.co', password: 'password'),
        throwsCode(ComntoErrorCode.rateLimited),
      );
      expect(store.tokens?.accessToken, 'kept');
    });

    test('an SSO-only site offers none of Comnto\'s own sign-in', () async {
      final site = siteJson();
      (site['config']! as Map<String, Object?>)
        ..['sso_enabled'] = true
        ..['sso_only'] = true;
      server.on(list, (_) => json(200, listJson(site: site)));
      GooglePlatform.isSupported = () => true;
      final browser = FakeBrowser((_) => fail('opened a browser'));
      GooglePlatform.browser = browser;
      final c = client(googleCallbackScheme: 'app.example');

      expect(c.isComntoSignInOffered, isTrue);
      await c.listComments('t', includeSite: true);
      expect(c.isComntoSignInOffered, isFalse);

      await expectLater(
        c.signInWithEmail(email: 'a@b.co', password: 'password'),
        throwsCode(ComntoErrorCode.featureUnavailable),
      );
      await expectLater(
        c.signUpWithEmail(name: 'Sam', email: 'a@b.co', password: 'password'),
        throwsCode(ComntoErrorCode.featureUnavailable),
      );
      await expectLater(
        c.signInWithGoogle(),
        throwsCode(ComntoErrorCode.featureUnavailable),
      );
      expect(server.to(login), isEmpty);
      expect(server.to(signup), isEmpty);
      expect(browser.opened, isEmpty);
    });
  });

  group('Google', () {
    test('PKCE S256 challenge (RFC 7636 appendix B)', () {
      expect(
        codeChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
      final verifier = newCodeVerifier();
      expect(verifier, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      expect(newCodeVerifier(), isNot(verifier));
    });

    test(
      'opens the app-mode start URL and exchanges the code with the verifier',
      () async {
        GooglePlatform.isSupported = () => true;
        GooglePlatform.appId = () async => 'Com.Example.App';
        final browser = FakeBrowser(
          (_) => 'com.example.app:/comnto-auth?code=one-time',
        );
        GooglePlatform.browser = browser;
        server.on(exchange, (_) => json(200, sessionJson('g1')));
        final c = client();

        final user = await c.signInWithGoogle();

        final url = browser.opened.single;
        expect(url.path, '/app/v1/auth/google');
        expect(url.queryParameters['mode'], 'app');
        expect(
          url.queryParameters['return_to'],
          'com.example.app:/comnto-auth',
        );
        expect(url.queryParameters['code_challenge_method'], 'S256');
        expect(browser.schemes.single, 'com.example.app');

        final body =
            jsonDecode(server.to(exchange).single.body) as Map<String, Object?>;
        expect(body['code'], 'one-time');
        expect(
          codeChallenge(body['code_verifier']! as String),
          url.queryParameters['code_challenge'],
        );
        expect(
          server.to(exchange).single.headers.containsKey('Authorization'),
          isFalse,
        );
        expect(user.email, 'sam@example.com');
        expect(store.tokens?.accessToken, 'g1');
        expect(c.currentUser.value, isNotNull);
      },
    );

    test('cancel and errors from the browser leg', () async {
      GooglePlatform.isSupported = () => true;
      final c = client(googleCallbackScheme: 'app.example');

      GooglePlatform.browser = FakeBrowser(
        (_) => throw PlatformException(code: 'CANCELED'),
      );
      await expectLater(
        c.signInWithGoogle(),
        throwsCode(ComntoErrorCode.cancelled),
      );

      GooglePlatform.browser = FakeBrowser(
        (_) => 'app.example:/comnto-auth?error=access_denied',
      );
      await expectLater(
        c.signInWithGoogle(),
        throwsCode(ComntoErrorCode.cancelled),
      );

      GooglePlatform.browser = FakeBrowser(
        (_) => 'app.example:/comnto-auth?error=email_not_verified',
      );
      await expectLater(
        c.signInWithGoogle(),
        throwsA(
          isA<ComntoException>()
              .having((e) => e.code, 'code', ComntoErrorCode.signInFailed)
              .having((e) => e.serverCode, 'serverCode', 'email_not_verified'),
        ),
      );

      GooglePlatform.browser = FakeBrowser(
        (_) => 'app.example:/comnto-auth?code=stale',
      );
      server.on(
        exchange,
        (_) => error(400, 'Invalid grant', code: 'invalid_grant'),
      );
      await expectLater(
        c.signInWithGoogle(),
        throwsCode(ComntoErrorCode.signInFailed),
      );
      expect(store.tokens, isNull);
    });

    test('is not offered on the web', () async {
      GooglePlatform.isSupported = () => false;
      final browser = FakeBrowser((_) => fail('opened a browser'));
      GooglePlatform.browser = browser;
      final c = client(googleCallbackScheme: 'app.example');

      expect(c.isGoogleSignInSupported, isFalse);
      expect(c.signInWithGoogle, throwsUnsupportedError);
      expect(browser.opened, isEmpty);
    });

    test(
      'an app id that is not a URL scheme needs an explicit scheme',
      () async {
        GooglePlatform.isSupported = () => true;
        GooglePlatform.appId = () async => 'com.example.my_app';
        await expectLater(client().signInWithGoogle(), throwsArgumentError);
        await expectLater(
          client(googleCallbackScheme: 'Upper').signInWithGoogle(),
          throwsArgumentError,
        );
      },
    );
  });

  group('session storage', () {
    test('a stored session is used, and sign-out clears it', () async {
      store = MemoryTokenStore.of('stored');
      server.on(list, (_) => json(200, listJson()));
      server.on(
        'GET /app/v1/demo/me',
        (_) => json(200, {'success': true, 'data': selfUserJson()}),
      );
      server.on(list, (_) => json(200, listJson()));
      final c = client(withSso: true);
      ssoTokens = ['never.used'];

      await c.listComments('t');
      expect((await c.loadCurrentUser())?.email, 'sam@example.com');
      await c.signOut();
      await c.listComments('t');

      expect(server.to(list).map(bearer), ['Bearer stored', null]);
      expect(store.tokens, isNull);
      expect(c.currentUser.value, isNull);
      expect(server.to(sso), isEmpty, reason: 'no SSO straight after sign-out');
    });

    test(
      'remembers an SSO session through a refresh, not a Comnto one',
      () async {
        final server = FakeServer();
        final tokens = MemoryTokenStore();
        final client = ComntoClient(
          siteSlug: 'demo',
          httpClient: server.client,
          tokenStore: tokens,
          ssoToken: () async => 'host',
        );
        server.on(sso, (_) => json(200, sessionJson('a')));
        await client.signInWithSso();
        expect(client.isSsoSession, isTrue);

        server
          ..on(list, (_) => error(401, 'x', code: 'token_expired'))
          ..on(refresh, (_) => json(200, sessionJson('b')))
          ..on(list, (_) => json(200, listJson()));
        await client.listComments('t');
        expect(tokens.tokens?.accessToken, 'b');
        expect(tokens.tokens?.viaSso, isTrue);
        expect(client.isSsoSession, isTrue);

        server.on(login, (_) => json(200, sessionJson('c')));
        await client.signInWithEmail(email: 'a@b.c', password: 'secret12');
        expect(client.isSsoSession, isFalse);
        expect(tokens.tokens?.viaSso, isFalse);

        await client.signOut();
        expect(client.isSsoSession, isFalse);
      },
    );

    test(
      'the secure store round-trips and ignores unreadable values',
      () async {
        FlutterSecureStorage.setMockInitialValues({'broken': 'not json'});
        final secure = ComntoSecureTokenStore(key: 'k');

        expect(await secure.read(), isNull);
        await secure.write(
          const ComntoSessionTokens(accessToken: 'a', refreshToken: 'r'),
        );
        expect((await secure.read())?.refreshToken, 'r');
        expect((await secure.read())?.viaSso, isFalse);
        await secure.write(
          const ComntoSessionTokens(
            accessToken: 'a',
            refreshToken: 'r',
            viaSso: true,
          ),
        );
        expect((await secure.read())?.viaSso, isTrue);
        expect(await ComntoSecureTokenStore(key: 'other').read(), isNull);
        expect(await ComntoSecureTokenStore(key: 'broken').read(), isNull);
        await secure.clear();
        expect(await secure.read(), isNull);
      },
    );
  });
}
