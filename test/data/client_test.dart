import 'dart:async';
import 'dart:convert';

import 'package:comnto/src/data/client.dart';
import 'package:comnto/src/data/errors.dart';
import 'package:comnto/src/data/models.dart';
import 'package:comnto/src/data/transport.dart';
import 'package:comnto/src/generated/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fixtures.dart';

void main() {
  final requests = <http.Request>[];
  late List<http.Response> responses;

  ComntoClient client({MemoryTokenStore? tokens, String? trustedDomain}) =>
      ComntoClient(
        siteSlug: 'demo',
        baseUrl: Uri.parse('https://api.example.com'),
        tokenStore: tokens ?? MemoryTokenStore(),
        trustedDomain: trustedDomain,
        httpClient: MockClient((request) async {
          requests.add(request);
          return responses.removeAt(0);
        }),
      );

  setUp(requests.clear);

  Matcher throwsCode(ComntoErrorCode code) =>
      throwsA(isA<ComntoException>().having((e) => e.code, 'code', code));

  group('auth', () {
    http.Response refreshed(String token) => json(200, {
      'success': true,
      'token': token,
      'refresh_token': 'refresh-$token',
    });

    test(
      'a refused token is refreshed once and the call retried once',
      () async {
        final tokens = MemoryTokenStore.of('old');
        responses = [
          error(401, 'Unauthorized', code: 'token_expired'),
          refreshed('new'),
          json(200, listJson()),
        ];

        await client(tokens: tokens).listComments('t');

        expect(requests.map((r) => r.url.path), [
          '/app/v1/demo/topics/t/comments',
          '/app/v1/refresh',
          '/app/v1/demo/topics/t/comments',
        ]);
        expect(requests[1].body, '{"refresh_token":"refresh-0"}');
        expect(requests[1].headers.containsKey('Authorization'), isFalse);
        expect(requests.map((r) => r.headers['Authorization']), [
          'Bearer old',
          null,
          'Bearer new',
        ]);
        expect(tokens.tokens?.accessToken, 'new');
        expect(tokens.tokens?.refreshToken, 'refresh-new');
      },
    );

    test('token_invalid refreshes too; other 401 codes do not', () async {
      responses = [
        error(401, 'Unauthorized', code: 'token_invalid'),
        refreshed('new'),
        json(200, listJson()),
        error(401, 'Unauthorized', code: 'unauthorized'),
      ];
      final c = client(tokens: MemoryTokenStore.of('old'));

      await c.listComments('t');
      await expectLater(
        c.listComments('t'),
        throwsCode(ComntoErrorCode.signInRequired),
      );
      expect(requests, hasLength(4));
    });

    test('a second 401 is an auth error, without another refresh', () async {
      responses = [
        error(401, 'Unauthorized', code: 'token_expired'),
        refreshed('new'),
        error(401, 'Unauthorized', code: 'token_expired'),
      ];

      await expectLater(
        client(tokens: MemoryTokenStore.of('old')).listComments('t'),
        throwsCode(ComntoErrorCode.signInRequired),
      );
      expect(requests, hasLength(3));
    });

    test('when the session cannot be renewed it ends and reads go on as a '
        'guest', () async {
      final tokens = MemoryTokenStore.of('old');
      responses = [
        error(401, 'Unauthorized', code: 'token_expired'),
        error(401, 'Invalid refresh token', code: 'refresh_token_invalid'),
        json(200, listJson()),
      ];
      final c = client(tokens: tokens);

      await c.listComments('t');

      expect(requests.last.headers.containsKey('Authorization'), isFalse);
      expect(tokens.tokens, isNull);
      expect(tokens.clears, 1);
      expect(c.currentUser.value, isNull);
    });

    test('a refresh that fails on the network keeps the session', () async {
      final tokens = MemoryTokenStore.of('old');
      var calls = 0;
      final c = ComntoClient(
        siteSlug: 'demo',
        tokenStore: tokens,
        httpClient: MockClient((request) async {
          if (calls++ == 0) {
            return error(401, 'Unauthorized', code: 'token_expired');
          }
          throw http.ClientException('offline');
        }),
      );

      await expectLater(
        c.listComments('t'),
        throwsCode(ComntoErrorCode.network),
      );
      expect(tokens.tokens?.accessToken, 'old');
    });

    test('concurrent 401s share one refresh', () async {
      final tokens = MemoryTokenStore.of('old');
      var refreshes = 0;
      final c = ComntoClient(
        siteSlug: 'demo',
        tokenStore: tokens,
        httpClient: MockClient((request) async {
          if (request.url.path == '/app/v1/refresh') {
            refreshes++;
            return refreshed('new');
          }
          return request.headers['Authorization'] == 'Bearer old'
              ? error(401, 'Unauthorized', code: 'token_expired')
              : json(200, listJson());
        }),
      );

      await Future.wait([c.listComments('a'), c.listComments('b')]);

      expect(refreshes, 1);
    });

    test('a guest sends no token and never refreshes', () async {
      responses = [error(401, 'Unauthorized', code: 'token_expired')];

      await expectLater(
        client().listComments('t'),
        throwsCode(ComntoErrorCode.signInRequired),
      );
      expect(requests.single.headers.containsKey('Authorization'), isFalse);
    });

    test('voting signed out fails without a request', () async {
      await expectLater(
        client(trustedDomain: 'example.com').vote('c1', Vote.up),
        throwsCode(ComntoErrorCode.signInRequired),
      );
      expect(requests, isEmpty);
    });

    test('topic summaries never send the token', () async {
      responses = [
        json(200, {'success': true, 'data': <Object?>[]}),
      ];

      await client(tokens: MemoryTokenStore.of('jwt')).topicSummaries(['a']);

      expect(requests.single.headers.containsKey('Authorization'), isFalse);
    });
  });

  group('errors', () {
    test('a request that never answers fails as a network error', () async {
      await expectLater(
        send(
          () => Completer<void>().future,
          timeout: const Duration(milliseconds: 10),
        ),
        throwsA(
          isA<ComntoException>().having(
            (e) => e.code,
            'code',
            ComntoErrorCode.network,
          ),
        ),
      );
    });

    Future<ComntoException> failWith(http.Response response) async {
      responses = [response];
      try {
        await client().listComments('t');
      } on ComntoException catch (e) {
        return e;
      }
      fail('no exception');
    }

    test('server codes map to codes; the server code is kept', () async {
      final cases = {
        error(403, 'errors.topicClosed', code: 'topic_closed'):
            ComntoErrorCode.topicClosed,
        error(403, 'Untrusted domain', code: 'untrusted_domain'):
            ComntoErrorCode.configuration,
        error(
          422,
          'errors.commentMarkupTooLarge',
          code: 'comment_markup_too_large',
        ): ComntoErrorCode.commentTooLong,
        error(
          403,
          'Guest comments are disabled',
          code: 'guest_comments_disabled',
        ): ComntoErrorCode.signInRequired,
        error(401, 'SSO not configured for site', code: 'sso_not_configured'):
            ComntoErrorCode.featureUnavailable,
        error(404, 'Vote not found', code: 'vote_not_found'):
            ComntoErrorCode.voteNotFound,
        error(500, 'Internal Server Error', code: 'internal_error'):
            ComntoErrorCode.server,
      };
      for (final MapEntry(key: response, value: code) in cases.entries) {
        final e = await failWith(response);
        expect(e.code, code, reason: e.message);
        expect(e.serverCode, isNotNull);
        expect(e.statusCode, response.statusCode);
      }
    });

    test('a missing or new code falls back on the status', () async {
      final cases = {
        // English messages no longer decide anything.
        error(403, 'errors.topicClosed'): ComntoErrorCode.forbidden,
        error(422, 'Something new', code: 'brand_new_rule'):
            ComntoErrorCode.invalidContent,
        error(404, 'Comment not found'): ComntoErrorCode.notFound,
        error(503, 'Something went wrong'): ComntoErrorCode.server,
        error(409, 'Conflict', code: 'brand_new_conflict'):
            ComntoErrorCode.unknown,
        http.Response('<html>', 502): ComntoErrorCode.server,
      };
      for (final MapEntry(key: response, value: code) in cases.entries) {
        final e = await failWith(response);
        expect(e.code, code, reason: e.message);
      }
      final e = await failWith(error(418, 'x', code: 'brand_new_rule'));
      expect(e.serverCode, 'brand_new_rule');
    });

    test('throttling carries the wait time', () async {
      final e = await failWith(
        json(
          429,
          {
            'success': false,
            'error': 'errors.commentThrottled',
            'code': 'comment_throttled',
            'wait_seconds': 42,
          },
          headers: {'retry-after': '42'},
        ),
      );
      expect(e.code, ComntoErrorCode.rateLimited);
      expect(e.retryAfter, const Duration(seconds: 42));
    });

    test('a 429 with only a reset time waits until then', () {
      final now = DateTime.utc(2026, 10, 31, 12);
      final reset = now.add(const Duration(seconds: 90));
      final e = exceptionFromApi(
        ApiException(429, {
          'x-ratelimit-reset': '${reset.millisecondsSinceEpoch ~/ 1000}',
        }, null),
        now: now,
      );
      expect(e.retryAfter, const Duration(seconds: 90));
    });

    test('validation issues are kept per field', () async {
      final e = await failWith(
        json(400, {
          'success': false,
          'error': 'Required',
          'code': 'validation_failed',
          'issues': {
            'body': ['Required'],
          },
        }),
      );
      expect(e.code, ComntoErrorCode.validationFailed);
      expect(e.fieldErrors, {
        'body': ['Required'],
      });
    });

    test('a malformed success body is an invalid response', () async {
      final e = await failWith(json(200, {'success': true}));
      expect(e.code, ComntoErrorCode.invalidResponse);
    });

    test('transport failures are network errors', () async {
      final c = ComntoClient(
        siteSlug: 'demo',
        tokenStore: MemoryTokenStore(),
        httpClient: MockClient((_) => throw http.ClientException('offline')),
      );
      await expectLater(
        c.listComments('t'),
        throwsCode(ComntoErrorCode.network),
      );
    });
  });

  group('topic summaries', () {
    test('invalid requests are refused before sending', () {
      final c = client();
      expect(() => c.topicSummaries([]), throwsArgumentError);
      expect(() => c.topicSummaries(List.filled(51, 'a')), throwsArgumentError);
      expect(() => c.topicSummaries(['']), throwsArgumentError);
      expect(() => c.topicSummaries(['a'], previews: 4), throwsRangeError);
      expect(
        () => c.topicSummaries(['a', 'b'], previews: 1),
        throwsArgumentError,
      );
      expect(requests, isEmpty);
    });

    test('previews are sent only when asked for', () async {
      responses = [
        json(200, {'success': true, 'data': <Object?>[]}),
        json(200, {'success': true, 'data': <Object?>[]}),
      ];
      final c = client();

      await c.topicSummaries(['a', 'b']);
      await c.topicSummaries(['a'], previews: 3);

      expect(requests[0].url.queryParametersAll, {
        'topic': ['a', 'b'],
      });
      expect(requests[1].url.queryParameters['previews'], '3');
    });
  });

  group('paging', () {
    test(
      'the first page carries topic and count; later pages do not',
      () async {
        responses = [
          json(
            200,
            listJson(
              data: [commentJson('c1')],
              nextCursor: 'next',
              hasMore: true,
              total: 7,
              site: siteJson(),
              topic: {
                'uuid': 't',
                'identifier': 't',
                'title': 'T',
                'is_closed': true,
              },
            ),
          ),
          json(200, listJson(data: [commentJson('c2')])),
        ];
        final c = client();

        final first = await c.listComments(
          't',
          sort: CommentSort.oldest,
          limit: 10,
          includeSite: true,
        );
        final second = await c.listComments(
          't',
          sort: CommentSort.oldest,
          cursor: first.nextCursor,
        );

        expect(requests[0].url.queryParameters, {
          'limit': '10',
          'sort_by': 'oldest',
          'include': 'site-topic-counts',
        });
        expect(requests[1].url.queryParameters, {
          'cursor': 'next',
          'sort_by': 'oldest',
        });
        expect(first.hasMore, isTrue);
        expect(first.total, 7);
        expect(first.topic!.isClosed, isTrue);
        expect(first.comments.single.votes.userVote, Vote.up);
        expect(second.comments.single.id, 'c2');
        expect(second.hasMore, isFalse);
        expect(second.nextCursor, isNull);
        expect(second.total, isNull);

        final site = c.siteSettings!;
        expect(site.primaryDomain, 'example.com');
        expect(site.defaultSort, CommentSort.latest);
        expect(site.disabledEditorTools, {EditorTool.spoiler});
      },
    );
  });

  group('topic metadata', () {
    http.Response created(String id) =>
        json(201, {'success': true, 'data': commentJson(id)});
    Map<String, Object?> body(http.Request r) =>
        (jsonDecode(r.body) as Map).cast<String, Object?>();
    const topic = <String, Object?>{
      'uuid': 'x',
      'identifier': 't',
      'title': null,
      'is_closed': false,
    };

    test('an app deep link is never sent', () async {
      final c = client(trustedDomain: 'site.test')
        ..describeTopic('t', url: 'myapp://topics/7', title: 'A page');
      responses = [json(200, listJson()), created('a')];
      await c.listComments('t');
      expect(requests[0].url.queryParameters.containsKey('page_url'), isFalse);
      await c.createComment('t', '<p>x</p>');
      expect(body(requests[1]).containsKey('page_url'), isFalse);
      expect(body(requests[1])['page_title'], 'A page');
    });

    test('sent as the widget sends them while the topic is new', () async {
      final c = client(trustedDomain: 'site.test')
        ..describeTopic(
          't',
          url: 'https://site.test/p',
          title: 'A page',
          description: 'About it',
        );
      responses = [
        json(200, listJson()),
        json(200, listJson()),
        created('a'),
        created('b'),
      ];

      await c.listComments('t');
      await c.listComments('t');
      expect(
        requests[0].url.queryParameters['page_url'],
        'https://site.test/p',
      );
      expect(requests[1].url.queryParameters.containsKey('page_url'), isFalse);
      expect(
        requests[1].url.queryParameters.containsKey('page_title'),
        isFalse,
        reason: 'the list route reads only the address',
      );

      await c.createComment('t', '<p>First</p>');
      expect(
        body(requests[2]),
        containsPair('page_url', 'https://site.test/p'),
      );
      expect(body(requests[2]), containsPair('page_title', 'A page'));
      expect(body(requests[2]), containsPair('page_desc', 'About it'));

      await c.createComment('t', '<p>Second</p>');
      expect(body(requests[3]).containsKey('page_title'), isFalse);
      expect(body(requests[3]).containsKey('page_url'), isFalse);
    });

    test('not sent for a topic the first page says exists', () async {
      final c = client(trustedDomain: 'site.test')
        ..describeTopic('t', title: 'A page');
      responses = [json(200, listJson(topic: topic)), created('a')];
      await c.listComments('t');
      await c.createComment('t', '<p>Hi</p>');
      expect(body(requests[1]).containsKey('page_title'), isFalse);
    });

    test('blanks are not sent; too long is cut or left out', () async {
      final c = client(trustedDomain: 'site.test')
        ..describeTopic(
          't',
          url: 'https://site.test/${'u' * 300}',
          title: 'T' * 301,
          description: '  ',
        );
      responses = [created('a')];
      await c.createComment('t', '<p>Hi</p>');
      final sent = body(requests.single);
      expect(sent.containsKey('page_url'), isFalse);
      expect(sent.containsKey('page_desc'), isFalse);
      expect((sent['page_title']! as String).length, 300);
    });

    test('the composer\'s own values win', () async {
      final c = client(trustedDomain: 'site.test')
        ..describeTopic('t', title: 'Told');
      responses = [created('a')];
      await c.createComment('t', '<p>Hi</p>', pageTitle: 'Own');
      expect(body(requests.single), containsPair('page_title', 'Own'));
    });
  });

  group('trusted domain', () {
    test('writes need a domain before site settings are loaded', () async {
      await expectLater(
        client().createComment('t', '<p>Hi</p>'),
        throwsA(isA<StateError>()),
      );
      expect(requests, isEmpty);
    });

    test('writes send the primary domain; reads do not', () async {
      responses = [
        json(200, listJson(site: siteJson())),
        json(200, {'success': true, 'data': commentJson('c9', parent: 'c1')}),
      ];
      final c = client();

      await c.listComments('t', includeSite: true);
      final reply = await c.createComment(
        't',
        '<p>Hi</p>',
        parentId: 'c1',
        guestName: 'Kim',
      );

      expect(requests[0].url.queryParameters.containsKey('parent'), isFalse);
      expect(requests[1].url.queryParameters['parent'], 'https://example.com');
      expect(requests[1].body, contains('"parent_uuid":"c1"'));
      expect(requests[1].body, contains('"author_name":"Kim"'));
      expect(reply.parentId, 'c1');
    });

    test('an explicit trusted domain wins', () async {
      responses = [json(200, votesJson())];

      final votes = await client(
        tokens: MemoryTokenStore.of('jwt'),
        trustedDomain: 'www.example.org',
      ).vote('c1', Vote.down);

      expect(
        requests.single.url.queryParameters['parent'],
        'https://www.example.org',
      );
      expect(requests.single.body, '{"value":-1}');
      expect(votes.userVote, Vote.down);
    });
  });
}
