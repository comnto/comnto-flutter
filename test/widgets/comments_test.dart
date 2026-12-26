import 'dart:async';

import 'package:comnto/src/auth/callbacks.dart';
import 'package:comnto/src/auth/token_store.dart';
import 'package:comnto/src/data/client.dart';
import 'package:comnto/src/data/models.dart';
import 'package:comnto/src/state/comments_controller.dart';
import 'package:comnto/src/state/composer_controller.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:comnto/src/theming/icons.dart';
import 'package:comnto/src/uploads/avatar_picker.dart';
import 'package:comnto/src/widgets/account_actions.dart';
import 'package:comnto/src/widgets/account_button.dart';
import 'package:comnto/src/widgets/account_sheet.dart';
import 'package:comnto/src/widgets/comment_tile.dart';
import 'package:comnto/src/widgets/comments_scope.dart';
import 'package:comnto/src/widgets/comments_style.dart';
import 'package:comnto/src/widgets/comments_view.dart';
import 'package:comnto/src/widgets/list_parts.dart';
import 'package:comnto/src/widgets/menu.dart';
import 'package:comnto/src/widgets/profile_sheet.dart';
import 'package:comnto/src/widgets/share_link.dart';
import 'package:comnto/src/widgets/skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../data/fixtures.dart';
import 'fake_server.dart';

final now = DateTime.utc(2026, 11, 4, 12);

FakeComment c(
  String id, {
  List<FakeComment> replies = const [],
  int? repliesCount,
  int up = 0,
  int? vote,
}) => FakeComment(
  id,
  'Name $id',
  '<p>Body $id</p>',
  age: const Duration(hours: 1),
  replies: replies,
  repliesCount: repliesCount,
  up: up,
  vote: vote,
);

void main() {
  group('controller', () {
    test('first page counts one view and takes the site order', () async {
      final server = FakeServer(
        [for (var i = 0; i < 25; i++) c('c$i')],
        now: now,
        defaultSorting: 'latest',
      );
      final controller = CommentsController(
        client: server.client(),
        topic: 't',
      );
      await controller.load();
      expect(controller.status, CommentsStatus.ready);
      expect(controller.sort, CommentSort.latest);
      expect(controller.roots, hasLength(20));
      expect(controller.total, 25);
      expect(server.requests.single, contains('include=site-topic-counts'));
      expect(server.requests.single, isNot(contains('sort_by')));

      await controller.loadMore();
      expect(controller.roots, hasLength(25));
      expect(controller.hasMore, isFalse);
      expect(server.requests.last, contains('cursor=20'));
      expect(server.requests.last, isNot(contains('include')));

      await controller.setSort(CommentSort.oldest);
      expect(server.requests.last, contains('sort_by=oldest'));
      expect(server.requests.last, isNot(contains('site')));
      expect(controller.roots, hasLength(20));
    });

    test('replies load on open, page by cursor, stay after closing', () async {
      final server = FakeServer([
        c('a', replies: [for (var i = 0; i < 23; i++) c('a$i')]),
      ], now: now);
      final controller = CommentsController(
        client: server.client(),
        topic: 't',
      );
      await controller.load();
      final a = controller.roots.single;
      expect(a.repliesCount, 23);
      expect(a.expanded, isFalse);

      await controller.toggleReplies(a);
      expect(a.expanded, isTrue);
      expect(a.replies, hasLength(20));
      expect(a.repliesHasMore, isTrue);
      expect(a.unloadedReplies, 3);
      expect(a.replies.first.depth, 1);

      await controller.loadReplies(a);
      expect(a.replies, hasLength(23));
      expect(a.repliesHasMore, isFalse);
      expect(server.requests.last, contains('/comments/a/replies'));
      expect(server.requests.last, contains('cursor=20'));

      final before = server.requests.length;
      await controller.toggleReplies(a);
      expect(a.expanded, isFalse);
      await controller.toggleReplies(a);
      expect(a.replies, hasLength(23));
      expect(server.requests, hasLength(before));
    });

    test('a vote shows at once and rolls back when refused', () async {
      final server = FakeServer([c('a', up: 4)], now: now);
      final controller = CommentsController(
        client: server.client(tokens: MemoryTokenStore.of('token')),
        topic: 't',
      );
      await controller.load();
      final a = controller.roots.single;

      final voting = controller.vote(a, Vote.up);
      expect(a.votes.upvotes, 5);
      expect(a.votes.userVote, Vote.up);
      await voting;
      expect(a.votes.upvotes, 5);

      // The same vote again takes it back.
      await controller.vote(a, Vote.up);
      expect(a.votes.upvotes, 4);
      expect(a.votes.userVote, isNull);
      expect(server.requests.last, startsWith('DELETE'));

      server.voteError = (429, 'rate_limited');
      final refused = controller.vote(a, Vote.down);
      expect(a.votes.downvotes, 1);
      await refused;
      expect(a.votes.downvotes, 0);
      expect(a.votes.userVote, isNull);
      expect(a.failure?.kind, ActionKind.vote);
    });

    test('a guest vote asks to sign in and changes nothing if not', () async {
      var prompts = 0;
      final server = FakeServer([c('a', up: 4)], now: now);
      final controller = CommentsController(
        client: server.client(onSignInRequired: () async => prompts++),
        topic: 't',
      );
      await controller.load();
      final a = controller.roots.single;
      final voting = controller.vote(a, Vote.up);
      expect(a.votes.upvotes, 4, reason: 'no optimistic vote for a guest');
      await voting;
      expect(prompts, 1);
      expect(a.votes.upvotes, 4);
      expect(a.failure?.error.code.name, 'signInRequired');
    });

    test('reply on a site without guest comments asks to sign in', () async {
      var prompts = 0;
      final server = FakeServer([c('a')], now: now);
      final controller = CommentsController(
        client: server.client(onSignInRequired: () async => prompts++),
        topic: 't',
      );
      await controller.load();
      final a = controller.roots.single;
      await controller.reply(a);
      expect(prompts, 1);
      expect(controller.replyTarget.value, isNull);
      expect(a.failure?.kind, ActionKind.reply);

      final signedIn = CommentsController(
        client: server.client(tokens: MemoryTokenStore.of('token')),
        topic: 't',
      );
      await signedIn.load();
      await signedIn.reply(signedIn.roots.single);
      expect(signedIn.replyTarget.value, signedIn.roots.single);
    });

    group('SSO only, with a stored Comnto session', () {
      // The server takes an email or Google account for a guest on such a
      // site; a post then answers `guest_comments_disabled`.
      int sso(FakeServer server) =>
          server.requests.where((r) => r.contains('/sso')).length;

      Future<(FakeServer, ComposerController, List<CommentsAuthAction>)> setUp({
        required Set<String> guests,
        Future<String?> Function()? ssoToken,
      }) async {
        final server = FakeServer([c('a')], now: now, ssoOnly: true)
          ..guestBearers = guests;
        final controller = CommentsController(
          client: server.client(
            tokens: MemoryTokenStore.of('stored'),
            ssoToken: ssoToken,
          ),
          topic: 't',
        );
        addTearDown(controller.dispose);
        await controller.load();
        final prompts = <CommentsAuthAction>[];
        final draft = controller.topDraft
          ..signInPrompt = (action) async {
            prompts.add(action);
            return true;
          };
        draft.editor.replaceText(
          0,
          0,
          'Hello',
          const TextSelection.collapsed(offset: 5),
        );
        return (server, draft, prompts);
      }

      test('signs in again through SSO once and posts', () async {
        final (server, draft, prompts) = await setUp(
          guests: {'Bearer stored'},
          ssoToken: () async => 'host',
        );
        final posted = await draft.submit(ComntoStrings.forLanguage('en'));
        expect(posted, isNotNull);
        expect(sso(server), 1);
        expect(server.postBearers, ['Bearer stored', 'Bearer sso-token']);
        expect(prompts, isEmpty, reason: 'SSO alone signed them in');
      });

      test(
        'the server still says guest: one sign-in, one retry, no loop',
        () async {
          final (server, draft, prompts) = await setUp(
            guests: {'Bearer stored', 'Bearer sso-token'},
            ssoToken: () async => 'host',
          );
          final posted = await draft.submit(ComntoStrings.forLanguage('en'));
          final requests = server.requests.length;
          await pumpEventQueue(times: 100);
          expect(posted, isNull);
          expect(sso(server), 1);
          expect(server.postBearers, ['Bearer stored', 'Bearer sso-token']);
          expect(prompts, isEmpty);
          expect(server.requests, hasLength(requests), reason: 'nothing more');
        },
      );

      test('no SSO token: asks once, retries once, then stops', () async {
        final (server, draft, prompts) = await setUp(guests: {'Bearer stored'});
        final posted = await draft.submit(ComntoStrings.forLanguage('en'));
        await pumpEventQueue();
        expect(posted, isNull);
        expect(prompts, [CommentsAuthAction.comment]);
        expect(sso(server), 0);
        // The stored session still counts as one, so the retry goes out with
        // it once, and the refusal ends there.
        expect(server.postBearers, ['Bearer stored', 'Bearer stored']);
        expect(draft.error, isNull, reason: 'the prompt has said it');
      });
    });

    group('reload after auth changes', () {
      int lists(FakeServer server) => server.listBearers.length;
      int sso(FakeServer server) =>
          server.requests.where((r) => r.contains('/sso')).length;

      test('an SSO token from the start loads once, as the user', () async {
        final server = FakeServer([c('a')], now: now);
        final controller = CommentsController(
          client: server.client(ssoToken: () async => 'host'),
          topic: 't',
        );
        await controller.load();
        await pumpEventQueue();
        expect(sso(server), 1);
        expect(server.listBearers, ['Bearer sso-token']);
        expect(server.requests.first, contains('/sso'));
        expect(
          server.requests.where((r) => r.endsWith('/me?')),
          isEmpty,
          reason: 'the exchange brought the user',
        );
      });

      test(
        'a restored session loads once, and its user does not reload',
        () async {
          final server = FakeServer([c('a')], now: now);
          final controller = CommentsController(
            client: server.client(tokens: MemoryTokenStore.of('token')),
            topic: 't',
          );
          await controller.load();
          await pumpEventQueue();
          expect(controller.client.currentUser.value?.id, 'u1');
          expect(server.listBearers, ['Bearer token']);
        },
      );

      group('the host signs out of SSO', () {
        Future<(FakeServer, CommentsController, MemoryTokenStore)> signedIn(
          Future<String?> Function() ssoToken,
        ) async {
          final server = FakeServer([c('a')], now: now);
          final tokens = MemoryTokenStore();
          final controller = CommentsController(
            client: server.client(tokens: tokens, ssoToken: ssoToken),
            topic: 't',
          );
          await controller.load();
          await pumpEventQueue();
          expect(tokens.tokens?.viaSso, isTrue);
          return (server, controller, tokens);
        }

        test('by signOut: clears the store, one reload as a guest', () async {
          final (server, controller, tokens) = await signedIn(
            () async => 'host',
          );
          await controller.client.signOut();
          await pumpEventQueue();
          expect(tokens.tokens, isNull);
          expect(controller.client.currentUser.value, isNull);
          expect(server.listBearers, ['Bearer sso-token', null]);
          expect(controller.status, CommentsStatus.ready);
        });

        for (final gone in const [null, '']) {
          test('by a token of ${gone == null ? 'null' : 'empty'}: '
              'clears the store at the next load, one request', () async {
            String? token = 'host';
            final (server, controller, tokens) = await signedIn(
              () async => token,
            );
            token = gone;
            await controller.load();
            await pumpEventQueue();
            expect(tokens.tokens, isNull);
            expect(controller.client.isSsoSession, isFalse);
            expect(server.listBearers, ['Bearer sso-token', null]);
          });
        }

        test(
          'a list on screen: an action never goes out as the old user',
          () async {
            String? token = 'host';
            final (server, controller, tokens) = await signedIn(
              () async => token,
            );
            token = null;
            await controller.vote(controller.roots.single, Vote.up);
            await pumpEventQueue();
            expect(tokens.tokens, isNull);
            expect(server.requests.where((r) => r.contains('/vote')), isEmpty);
            expect(server.listBearers, ['Bearer sso-token', null]);
          },
        );

        const stored = ComntoSessionTokens(
          accessToken: 'stored',
          refreshToken: 'r',
          viaSso: true,
        );

        test('a stored SSO session with no callback any more', () async {
          final server = FakeServer([c('a')], now: now);
          final tokens = MemoryTokenStore(stored);
          final controller = CommentsController(
            client: server.client(tokens: tokens),
            topic: 't',
          );
          await controller.load();
          await pumpEventQueue();
          expect(tokens.tokens, isNull);
          expect(server.listBearers, [null]);
        });

        test('a stored SSO session whose host user is gone', () async {
          final server = FakeServer([c('a')], now: now);
          final tokens = MemoryTokenStore(stored);
          final client = server.client(
            tokens: tokens,
            ssoToken: () async => null,
          );
          // Not through a list: any first request checks it.
          await client.listComments('t');
          expect(tokens.tokens, isNull);
          expect(server.listBearers, [null]);
        });

        test('a callback that fails keeps the session', () async {
          var fail = false;
          final (server, controller, tokens) = await signedIn(() async {
            if (fail) throw StateError('backend down');
            return 'host';
          });
          fail = true;
          await controller.load();
          await pumpEventQueue();
          expect(tokens.tokens, isNotNull);
          expect(server.listBearers.last, 'Bearer sso-token');
        });

        test('a Comnto session is not touched', () async {
          final server = FakeServer([c('a')], now: now);
          final tokens = MemoryTokenStore.of('token');
          final controller = CommentsController(
            client: server.client(tokens: tokens, ssoToken: () async => null),
            topic: 't',
          );
          await controller.load();
          await pumpEventQueue();
          expect(tokens.tokens, isNotNull);
          expect(server.listBearers, ['Bearer token']);
        });

        test('an exchange under way does not sign them back in', () async {
          final token = Completer<String?>();
          final server = FakeServer([c('a')], now: now);
          final tokens = MemoryTokenStore();
          final client = server.client(
            tokens: tokens,
            ssoToken: () => token.future,
          );
          final exchange = client.signInWithSso();
          await client.signOut();
          token.complete('host');
          expect(await exchange, isNull);
          expect(tokens.tokens, isNull);
          expect(client.currentUser.value, isNull);
        });
      });

      test('a refresh during the first load does not reload', () async {
        final server = FakeServer([c('a')], now: now)..expireNextList = true;
        final controller = CommentsController(
          client: server.client(tokens: MemoryTokenStore.of('old')),
          topic: 't',
        );
        await controller.load();
        await pumpEventQueue();
        expect(server.listBearers, ['Bearer old', 'Bearer refreshed']);
      });

      test(
        'a session ending during the first load retries as a guest, once',
        () async {
          final server = FakeServer([c('a')], now: now)
            ..expireNextList = true
            ..refuseRefresh = true;
          final controller = CommentsController(
            client: server.client(tokens: MemoryTokenStore.of('old')),
            topic: 't',
          );
          await controller.load();
          await pumpEventQueue();
          expect(server.listBearers, ['Bearer old', null]);
          expect(controller.status, CommentsStatus.ready);
        },
      );

      test('SSO renewing a dead session during the first load, once', () async {
        final server = FakeServer([c('a')], now: now)
          ..expireNextList = true
          ..refuseRefresh = true;
        final controller = CommentsController(
          client: server.client(
            tokens: MemoryTokenStore.of('old'),
            ssoToken: () async => 'host',
          ),
          topic: 't',
        );
        await controller.load();
        await pumpEventQueue();
        expect(server.listBearers, ['Bearer old', 'Bearer sso-token']);
      });

      test('sign-in and sign-out reload once, without a page view', () async {
        final server = FakeServer([c('a')], now: now);
        final controller = CommentsController(
          client: server.client(),
          topic: 't',
        );
        await controller.load();
        expect(lists(server), 1);

        await controller.client.signInWithEmail(
          email: 'sam@example.com',
          password: 'secret12',
        );
        await pumpEventQueue();
        expect(server.listBearers, [null, 'Bearer signed-in']);
        expect(server.requests.last, isNot(contains('site')));

        await controller.signOut();
        await pumpEventQueue();
        expect(server.listBearers, [null, 'Bearer signed-in', null]);
      });

      test('SSO again: the same user stays, a different one reloads', () async {
        final server = FakeServer([c('a')], now: now);
        final controller = CommentsController(
          client: server.client(ssoToken: () async => 'host'),
          topic: 't',
        );
        await controller.load();
        await controller.client.signInWithSso();
        await pumpEventQueue();
        expect(lists(server), 1);

        server.ssoUserId = 'someone-else';
        await controller.client.signInWithSso();
        await pumpEventQueue();
        expect(lists(server), 2);
      });

      test('a token refresh after the first load does not reload', () async {
        final server = FakeServer([c('a')], now: now);
        final controller = CommentsController(
          client: server.client(tokens: MemoryTokenStore.of('old')),
          topic: 't',
        );
        await controller.load();
        await pumpEventQueue();
        server.voteError = (401, 'token_expired');
        await controller.vote(controller.roots.single, Vote.up);
        await pumpEventQueue();
        expect(controller.roots.single.votes.userVote, Vote.up);
        expect(
          server.requests.where((r) => r.contains('/refresh')),
          hasLength(1),
        );
        expect(lists(server), 1);
      });

      test(
        'a sign-in during the first load starts it again as the user',
        () async {
          final server = FakeServer([c('a')], now: now);
          final held = Completer<void>();
          final client = server.client();
          server.override = (request) async {
            // Only the first list request waits.
            server.override = null;
            await held.future;
            return json(200, listJson());
          };
          final controller = CommentsController(client: client, topic: 't');
          final loading = controller.load();
          await pumpEventQueue();
          await client.signInWithEmail(
            email: 'sam@example.com',
            password: 'secret12',
          );
          await pumpEventQueue();
          held.complete();
          await loading;
          await pumpEventQueue();
          expect(server.listBearers.last, 'Bearer signed-in');
          expect(
            controller.roots.single.id,
            'a',
            reason: 'the guest page is dropped',
          );
        },
      );

      test(
        'a reload keeps the place: count, open threads, reply target',
        () async {
          final server = FakeServer([
            for (var i = 0; i < 30; i++)
              c(
                'c$i',
                replies: [
                  c('c$i-r', replies: [c('c$i-r-r')]),
                ],
              ),
          ], now: now);
          final controller = CommentsController(
            client: server.client(),
            topic: 't',
          );
          await controller.load();
          await controller.loadMore();
          expect(controller.roots, hasLength(30));
          final first = controller.roots.first;
          await controller.toggleReplies(first);
          await controller.toggleReplies(first.replies.single);
          controller.replyTarget.value = controller.roots[1];

          final before = controller.roots.first;
          await controller.client.signInWithEmail(
            email: 'sam@example.com',
            password: 'secret12',
          );
          expect(
            controller.status,
            CommentsStatus.ready,
            reason: 'no skeleton',
          );
          expect(controller.roots.first, before, reason: 'on screen meanwhile');
          await pumpEventQueue();

          expect(server.listBearers, hasLength(3));
          expect(
            server.requests.lastWhere((r) => r.contains('/topics/')),
            contains('limit=30'),
          );
          expect(controller.roots, hasLength(30));
          expect(controller.roots.first, isNot(before));
          expect(controller.hasMore, isFalse);
          final reopened = controller.roots.first;
          expect(reopened.expanded, isTrue);
          expect(reopened.replies.single.expanded, isTrue);
          expect(reopened.replies.single.replies.single.id, 'c0-r-r');
          expect(controller.replyTarget.value, controller.roots[1]);
        },
      );

      test('a reload that fails keeps the list, and retry reloads', () async {
        final server = FakeServer([c('a')], now: now);
        final client = server.client();
        final controller = CommentsController(client: client, topic: 't');
        await controller.load();
        server.override = (request) async => request.url.path.endsWith('/login')
            ? json(200, sessionJson('signed-in'))
            : throw http.ClientException('offline');
        await client.signInWithEmail(
          email: 'sam@example.com',
          password: 'secret12',
        );
        await pumpEventQueue();
        expect(controller.status, CommentsStatus.ready);
        expect(controller.roots.map((n) => n.id), ['a']);
        expect(controller.reloadFailed, isTrue);
        expect(controller.loadMoreError?.code.name, 'network');

        server.override = null;
        await controller.loadMore();
        expect(controller.reloadFailed, isFalse);
        expect(controller.loadMoreError, isNull);
      });
    });

    test('a failed first page is an error state', () async {
      final server = FakeServer(const [], now: now)
        ..override = (_) async => throw http.ClientException('offline');
      final controller = CommentsController(
        client: server.client(),
        topic: 't',
      );
      await controller.load();
      expect(controller.status, CommentsStatus.error);
      expect(controller.error?.code.name, 'network');
    });
  });

  group('widget', () {
    Future<FakeServer> pump(
      WidgetTester tester,
      List<FakeComment> roots, {
      double height = 800,
      CommentsStyle? style,
      ThemeData? theme,
      bool ssoOnly = false,
      MemoryTokenStore? tokens,
      CommentsSignInRequestedCallback? onSignInRequested,
      bool? showSignInButton,
      CommentsAccountButton accountButton = CommentsAccountButton.avatarAndName,
      Future<String?> Function()? ssoToken,
      CommentsOpenCommentCallback? onOpenComment,
      String? topicUrl,
      FakeServer? server,
    }) async {
      tester.view.physicalSize = Size(390, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fake = server ?? FakeServer(roots, now: now, ssoOnly: ssoOnly);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: ComntoComments(
              client: fake.client(
                tokens: tokens,
                onSignInRequired: () async =>
                    fail('the comments ask by themselves'),
                ssoToken: ssoToken,
              ),
              topic: 't',
              now: () => now,
              style: style,
              onSignInRequested: onSignInRequested,
              showSignInButton: showSignInButton,
              accountButton: accountButton,
              onOpenComment: onOpenComment,
              topicUrl: topicUrl,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return fake;
    }

    testWidgets(
      '"View replies" takes taps on its text only, below the actions',
      (tester) async {
        final server = await pump(tester, [
          c('a', replies: [c('b')]),
          c('next'),
        ]);
        final label = find.text('View 1 reply');
        expect(tester.widget<Text>(label).style!.fontSize, 14);
        final area = find.ancestor(of: label, matching: find.byType(InkWell));
        final rect = tester.getRect(area.first);
        expect(rect.height, 44);

        final text = tester.getRect(label);
        expect(text.left - rect.left, 12);
        expect(text.center.dy - rect.top, 16, reason: 'no space added on top');
        final chevron = find.descendant(
          of: area.first,
          matching: find.byType(CommentsIconView),
        );
        expect(rect.right - tester.getRect(chevron).right, 12);

        final like = find.bySemanticsLabel(RegExp('^Like, ')).first;
        expect(tester.getRect(like).bottom, lessThanOrEqualTo(rect.top));

        final requests = server.requests.length;
        await tester.tapAt(Offset(rect.right + 8, rect.center.dy));
        await tester.pumpAndSettle();
        expect(server.requests.length, requests, reason: 'empty space');

        final next = find.text('Body next');
        expect(
          tester.getRect(next).top - rect.bottom,
          greaterThan(0),
          reason: 'the tail stays clear of the next comment',
        );

        await tester.tapAt(Offset(rect.center.dx, rect.bottom - 2));
        await tester.pumpAndSettle();
        expect(find.text('Hide'), findsOneWidget);
      },
    );

    testWidgets('opens a thread, closes it from the line', (tester) async {
      await pump(tester, [
        c('a', replies: [c('b')]),
      ]);
      expect(find.text('Body b'), findsNothing);
      await tester.tap(find.text('View 1 reply'));
      await tester.pumpAndSettle();
      expect(find.text('Body b'), findsOneWidget);
      expect(find.text('Hide'), findsOneWidget);

      // The gutter under the avatar, left of the reply.
      final avatar = tester.getRect(find.byType(CommentAvatar).first);
      await tester.tapAt(Offset(avatar.center.dx, avatar.bottom + 30));
      await tester.pumpAndSettle();
      expect(find.text('Body b'), findsNothing);
      expect(find.text('View 1 reply'), findsOneWidget);
    });

    testWidgets('shows every level the API returns, whatever the plan', (
      tester,
    ) async {
      // A basic-plan site (max_reply_depth 2) with old data eight levels
      // deep: all of it shows; only the indent stops at level 5.
      FakeComment chain(int level) => FakeComment(
        'd$level',
        'N$level',
        '<p>Level $level</p>',
        age: const Duration(hours: 1),
        replies: level < 8 ? [chain(level + 1)] : const [],
      );
      tester.view.physicalSize = const Size(320, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final server = FakeServer([chain(0)], now: now, plan: 'basic');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComntoComments(
              client: server.client(),
              topic: 't',
              now: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder level(int i) =>
          find.textContaining('Level $i', findRichText: true);
      for (var i = 1; i <= 8; i++) {
        await tester.tap(find.text('View 1 reply'));
        await tester.pumpAndSettle();
        expect(level(i), findsOneWidget);
      }
      expect(
        server.requests.where((r) => r.contains('/replies')),
        hasLength(8),
      );
      final x5 = tester.getTopLeft(level(5)).dx;
      for (final i in [6, 7, 8]) {
        expect(tester.getTopLeft(level(i)).dx, x5);
      }
      expect(find.textContaining('@N5', findRichText: true), findsOneWidget);
    });

    testWidgets('loads the next page near the end', (tester) async {
      final server = await pump(tester, [
        for (var i = 0; i < 30; i++) c('c$i'),
      ]);
      expect(server.requests, hasLength(1));
      await tester.dragUntilVisible(
        find.text('Body c19'),
        find.byType(CustomScrollView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(server.requests, hasLength(2));
      expect(server.requests.last, contains('cursor=20'));
      await tester.dragUntilVisible(
        find.text('Body c29'),
        find.byType(CustomScrollView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(find.text('Powered by Comnto'), findsOneWidget);
    });

    testWidgets('reports through the ⋯ menu', (tester) async {
      final server = await pump(tester, [
        c('a'),
      ], tokens: MemoryTokenStore.of('token'));
      await tester.tap(find.bySemanticsLabel('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Report'));
      await tester.pump();
      expect(find.text('Choose a reason.'), findsOneWidget);

      await tester.ensureVisible(find.text('Other'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Other'));
      await tester.tap(find.text('Report'));
      await tester.pump();
      expect(find.text('Describe the issue.'), findsWidgets);

      await tester.enterText(find.byType(TextField), 'Not about the page');
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(server.requests.last, startsWith('POST'));
      expect(server.requests.last, contains('/comments/a/report'));
      expect(
        find.text(
          'Thank you. Your report has been submitted and will be reviewed',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'the ⋯ button is 24 and solid, in the time colour, over 44 by 44',
      (tester) async {
        await pump(
          tester,
          [c('a'), c('b')],
          style: const CommentsStyle.light(
            timeTextStyle: TextStyle(color: Color(0xFF445566)),
          ),
        );
        final more = find.bySemanticsLabel('More options').first;
        final area = tester.getRect(more);
        expect(area.width, 44);
        expect(area.height, 44);
        final icon = tester.widget<CommentsIconView>(
          find.descendant(of: more, matching: find.byType(CommentsIconView)),
        );
        final time = tester.widget<Text>(find.text('1h ago').first);
        expect(icon.size, 24);
        final drawn = find.descendant(
          of: more,
          matching: find.byType(CommentsIconView),
        );
        expect(tester.getSize(drawn), const Size.square(24));
        // Centred on the name line.
        final name = tester.getRect(find.text('Name a'));
        expect(
          tester.getCenter(drawn).dy,
          moreOrLessEquals(name.center.dy, epsilon: 0.5),
        );
        expect((icon.icon as PathIcon).filled, isTrue);
        expect(icon.color, const Color(0xFF445566));
        expect(icon.color, time.style!.color);
        // The far corner of the area, away from the icon, still opens it.
        await tester.tapAt(area.bottomLeft + const Offset(2, -2));
        await tester.pumpAndSettle();
        expect(find.text('Report'), findsOneWidget);
      },
    );

    testWidgets('comment spacing and 44x44 action tap targets without overlap', (
      tester,
    ) async {
      final server = await pump(tester, [
        c('a', replies: [c('r1'), c('r2')]),
        c('b'),
        c('c'),
      ], tokens: MemoryTokenStore.of('token'));

      Rect tileActionRow(String bodyText) {
        final tile = find.ancestor(
          of: find.text(bodyText),
          matching: find.byType(CommentTile),
        );
        final like = find
            .descendant(
              of: tile,
              matching: find.bySemanticsLabel(RegExp('^Like, ')),
            )
            .first;
        final rect = tester.getRect(like);
        const s = CommentsStyle.light();
        return Rect.fromLTRB(
          rect.left,
          rect.top + s.actionTapTop,
          rect.right,
          rect.bottom - s.actionTail,
        );
      }

      // Inside a comment: name -> body is 8, body -> 28-high action row is 8.
      final nameA = tester.getRect(find.text('Name a'));
      final bodyA = tester.getRect(find.text('Body a'));
      final actionRowA = tileActionRow('Body a');
      expect(bodyA.top - nameA.bottom, 8);
      expect(actionRowA.top - bodyA.bottom, 8);

      // Like, dislike, reply: each at least 44x44, spaced apart, no overlap.
      final tileA = find.ancestor(
        of: find.text('Body a'),
        matching: find.byType(CommentTile),
      );
      final buttons = tester
          .widgetList<ActionButton>(
            find.descendant(of: tileA, matching: find.byType(ActionButton)),
          )
          .toList();
      expect(buttons, hasLength(3));
      final rects = [
        for (var i = 0; i < 3; i++)
          tester.getRect(
            find
                .descendant(of: tileA, matching: find.byType(ActionButton))
                .at(i),
          ),
      ];
      final avatarA = tester.getRect(
        find.descendant(of: tileA, matching: find.byType(CommentAvatar)),
      );
      expect(
        rects.first.left,
        greaterThanOrEqualTo(avatarA.right),
        reason: 'first action tap target does not overlap the avatar',
      );
      expect(
        rects.first.top,
        greaterThanOrEqualTo(bodyA.bottom),
        reason: 'action tap target does not overlap the body',
      );
      for (final r in rects) {
        expect(r.width, greaterThanOrEqualTo(44));
        expect(r.height, 44);
      }
      expect(rects[1].left - rects[0].right, 8);
      expect(rects[2].left - rects[1].right, 8);

      // The outer left edge of Like (which hangs into avatarGap) takes taps.
      await tester.tapAt(Offset(rects[0].left + 1, rects[0].top + 2));
      await tester.pumpAndSettle();
      expect(server.requests.last, contains('/comments/a/vote'));

      // Actions row and "View replies" row: 44-tall each, no overlap,
      // visible gap ~12-16.
      final toggleLabel = find.text('View 2 replies');
      final toggleInk = find
          .ancestor(of: toggleLabel, matching: find.byType(InkWell))
          .first;
      final toggleTap = tester.getRect(toggleInk);
      expect(toggleTap.height, 44);
      expect(rects[0].bottom, lessThanOrEqualTo(toggleTap.top));
      final likeIcon = tester.getRect(
        find
            .descendant(
              of: find
                  .descendant(of: tileA, matching: find.byType(ActionButton))
                  .first,
              matching: find.byType(CommentsIconView),
            )
            .first,
      );
      final chevron = tester.getRect(
        find.descendant(of: toggleInk, matching: find.byType(CommentsIconView)),
      );
      final visibleGap = chevron.top - actionRowA.bottom;
      expect(visibleGap, inInclusiveRange(12, 16));
      expect(toggleTap.top - likeIcon.bottom, inInclusiveRange(12, 16));

      // 24 between top-level comments (both after a toggle and without one).
      final nameB = tester.getRect(find.text('Name b'));
      final nameC = tester.getRect(find.text('Name c'));
      final toggleRowBottom = toggleTap.top + 32;
      expect(nameB.top - toggleRowBottom, 24);
      expect(nameC.top - tileActionRow('Body b').bottom, 24);

      // Open replies: 12 from parent actions to first reply, 12 between replies.
      await tester.tap(toggleLabel);
      await tester.pumpAndSettle();
      final nameR1 = tester.getRect(find.text('Name r1'));
      final nameR2 = tester.getRect(find.text('Name r2'));
      expect(nameR1.top - tileActionRow('Body a').bottom, 12);
      expect(nameR2.top - tileActionRow('Body r1').bottom, 12);
    });

    for (final rtl in [false, true]) {
      testWidgets('show/hide replies start at the comment text at every depth '
          '(${rtl ? 'RTL' : 'LTR'})', (tester) async {
        tester.view.physicalSize = const Size(390, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // a > b > c > d > e > f > g > h: depth 0 to 7.
        FakeComment chain(int i) {
          final id = 'abcdefgh'[i];
          return c(id, replies: [if (i < 7) chain(i + 1)]);
        }

        final server = FakeServer([chain(0)], now: now);
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: Scaffold(
                body: ComntoComments(
                  client: server.client(),
                  topic: 't',
                  now: () => now,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        double start(Finder f) =>
            rtl ? tester.getTopRight(f).dx : tester.getTopLeft(f).dx;

        for (var i = 0; i < 7; i++) {
          final id = 'abcdefgh'[i];
          final view = find.text('View 1 reply');
          expect(view, findsOneWidget);
          expect(
            start(view),
            start(find.textContaining('Body $id')),
            reason: id,
          );
          await tester.tap(view);
          await tester.pumpAndSettle();
          if (i == 0) {
            expect(start(find.text('Hide')), start(find.text('Body a')));
          }
        }
      });
    }

    group('sign-in', () {
      Finder likeOf(String id) => find.bySemanticsLabel(RegExp('^Like, '));
      Finder headerSignIn() => find.descendant(
        of: find.byType(HeaderSignInButton),
        matching: find.text('Login'),
      );

      testWidgets('our sign-in: a guest action opens the sheet saying why', (
        tester,
      ) async {
        final server = await pump(tester, [c('a', up: 4)]);
        expect(headerSignIn(), findsOneWidget);

        await tester.tap(likeOf('a'));
        await tester.pumpAndSettle();
        expect(find.text('Sign in to like comments.'), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Please sign in to continue'), findsNothing);
        expect(find.text('4'), findsOneWidget);
        expect(server.requests.where((r) => r.contains('/vote')), isEmpty);

        // Report asks before its own sheet, and says nothing else.
        await tester.tap(find.bySemanticsLabel('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Report'));
        await tester.pumpAndSettle();
        expect(find.text('Sign in to report comments.'), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Report'), findsNothing);
        expect(find.text("You can't report this comment."), findsNothing);

        await tester.tap(headerSignIn());
        await tester.pumpAndSettle();
        expect(find.text('Forgot password?'), findsOneWidget);
      });

      testWidgets('SSO only with a host callback: the host signs in', (
        tester,
      ) async {
        final asked = <CommentsAuthAction>[];
        await pump(
          tester,
          [c('a')],
          ssoOnly: true,
          onSignInRequested: asked.add,
        );
        await tester.tap(headerSignIn());
        await tester.pumpAndSettle();
        await tester.tap(likeOf('a'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reply'));
        await tester.pumpAndSettle();
        expect(asked, [
          CommentsAuthAction.signInButton,
          CommentsAuthAction.like,
          CommentsAuthAction.reply,
        ]);
        expect(find.text('Forgot password?'), findsNothing);
        expect(find.text('Please sign in to continue'), findsNothing);
      });

      testWidgets('SSO only without a callback: no button, a short message', (
        tester,
      ) async {
        await pump(tester, [c('a')], ssoOnly: true);
        expect(headerSignIn(), findsNothing);
        await tester.tap(likeOf('a'));
        await tester.pumpAndSettle();
        expect(find.text('Please sign in to continue'), findsOneWidget);
        expect(find.text('Forgot password?'), findsNothing);
      });

      testWidgets('no button with a session', (tester) async {
        await pump(tester, [c('a')], tokens: MemoryTokenStore.of('token'));
        expect(headerSignIn(), findsNothing);
      });

      testWidgets('the host can always show the button', (tester) async {
        // The site alone would hide it: SSO only, no host callback.
        await pump(tester, [c('a')], ssoOnly: true, showSignInButton: true);
        expect(headerSignIn(), findsOneWidget);
        await tester.tap(headerSignIn());
        await tester.pumpAndSettle();
        expect(find.text('Please sign in to continue'), findsOneWidget);
        expect(find.text('Forgot password?'), findsNothing);
      });

      testWidgets('showing the button does not outlive the session', (
        tester,
      ) async {
        await pump(
          tester,
          [c('a')],
          tokens: MemoryTokenStore.of('token'),
          showSignInButton: true,
        );
        expect(headerSignIn(), findsNothing);
      });

      testWidgets('hiding the button keeps the sign-in requirement', (
        tester,
      ) async {
        final server = await pump(tester, [
          c('a', up: 4),
        ], showSignInButton: false);
        expect(headerSignIn(), findsNothing);
        await tester.tap(likeOf('a'));
        await tester.pumpAndSettle();
        expect(find.text('Sign in to like comments.'), findsOneWidget);
        expect(server.requests.where((r) => r.contains('/vote')), isEmpty);
      });
    });

    testWidgets(
      'the sort chip and its check follow the chosen order',
      (tester) async {
        final server = await pump(tester, [c('a'), c('b')]);
        Finder chip(String label) => find.descendant(
          of: find.byType(SortChip),
          matching: find.text(label),
        );
        Finder check() => find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.byType(CommentsIconView),
        );
        String checkedLabel() {
          final item = find.ancestor(
            of: check(),
            matching: find.byType(MenuItemButton),
          );
          return tester
              .widget<Text>(
                find.descendant(of: item, matching: find.byType(Text)),
              )
              .data!;
        }

        expect(chip('Popular'), findsOneWidget);
        for (final (label, sort) in [
          ('Latest', 'latest'),
          ('Oldest', 'oldest'),
          ('Popular', 'popular'),
        ]) {
          await tester.tap(find.byType(SortChip));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MenuItemButton, label));
          await tester.pumpAndSettle();
          expect(server.requests.last, contains('sort_by=$sort'));
          expect(chip(label), findsOneWidget, reason: label);

          await tester.tap(find.byType(SortChip));
          await tester.pumpAndSettle();
          expect(check(), findsOneWidget);
          expect(checkedLabel(), label);
          await tester.tapAt(const Offset(5, 795));
          await tester.pumpAndSettle();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'menus are compact and as wide as their longest label',
      (tester) async {
        await pump(tester, [c('a')]);
        await tester.tap(find.text('Popular'));
        await tester.pumpAndSettle();
        final items = find.byType(MenuItemButton);
        expect(items, findsNWidgets(3));
        final widths = <double>{};
        for (final item in items.evaluate()) {
          final size = (item.renderObject! as RenderBox).size;
          expect(size.height, 48);
          widths.add(size.width);
        }
        // One width for all rows, set by the longest label, not a fixed width.
        expect(widths, hasLength(1));
        final newest = tester.getSize(
          find.descendant(of: items.at(1), matching: find.text('Latest')),
        );
        expect(widths.single, lessThan(newest.width + 80));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    group('menus by platform', () {
      const phones = {TargetPlatform.android, TargetPlatform.iOS};
      const computers = {
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      };

      testWidgets(
        'a sheet on phones and tablets, at any size',
        (tester) async {
          // Portrait and landscape, phone and tablet: the same rows.
          for (final size in const [
            Size(390, 844),
            Size(844, 390),
            Size(820, 1180),
            Size(1180, 820),
          ]) {
            await pump(tester, [c('a')]);
            tester.view.physicalSize = size;
            await tester.pumpAndSettle();
            await tester.tap(find.byType(SortChip));
            await tester.pumpAndSettle();
            expect(find.byType(MenuItemButton), findsNothing, reason: '$size');
            expect(find.text('Sort by'), findsOneWidget, reason: '$size');
            final row = find.ancestor(
              of: find.text('Latest'),
              matching: find.byType(InkWell),
            );
            expect(tester.getSize(row).height, 48, reason: '$size');
            await tester.tap(find.text('Latest'));
            await tester.pumpAndSettle();
            expect(find.text('Sort by'), findsNothing);
            expect(
              find.descendant(
                of: find.byType(SortChip),
                matching: find.text('Latest'),
              ),
              findsOneWidget,
              reason: '$size',
            );
          }
        },
        variant: const TargetPlatformVariant(phones),
      );

      testWidgets(
        'a dropdown on computers, even on a narrow window',
        (tester) async {
          await pump(tester, [c('a')]);
          await tester.tap(find.byType(SortChip));
          await tester.pumpAndSettle();
          expect(find.byType(MenuItemButton), findsNWidgets(3));
          expect(find.text('Sort by'), findsNothing);
        },
        variant: const TargetPlatformVariant(computers),
      );

      for (final rtl in [false, true]) {
        testWidgets('the sheet marks the current order after its label '
            '(${rtl ? 'RTL' : 'LTR'})', (tester) async {
          tester.view.physicalSize = const Size(390, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final server = FakeServer([c('a')], now: now);
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: child!,
              ),
              home: Scaffold(
                body: ComntoComments(
                  client: server.client(),
                  topic: 't',
                  now: () => now,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byType(SortChip));
          await tester.pumpAndSettle();
          Finder iconsOf(String label) => find.descendant(
            of: find.ancestor(
              of: find.descendant(
                of: find.byType(CommentsMenuSheet<CommentSort>),
                matching: find.text(label),
              ),
              matching: find.byType(InkWell),
            ),
            matching: find.byType(CommentsIconView),
          );
          expect(iconsOf('Latest'), findsOneWidget);
          expect(iconsOf('Popular'), findsNWidgets(2));
          final first = tester.getCenter(iconsOf('Popular').first).dx;
          final last = tester.getCenter(iconsOf('Popular').last).dx;
          final label = tester
              .getCenter(
                find.descendant(
                  of: find.byType(CommentsMenuSheet<CommentSort>),
                  matching: find.text('Popular'),
                ),
              )
              .dx;
          expect(rtl ? first > label : first < label, isTrue);
          expect(rtl ? last < label : last > label, isTrue);
        });
      }

      testWidgets('the ⋯ sheet opens the report sheet', (tester) async {
        await pump(tester, [c('a')], tokens: MemoryTokenStore.of('token'));
        await tester.tap(find.bySemanticsLabel('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Report'));
        await tester.pumpAndSettle();
        expect(find.text('Report'), findsOneWidget);
      });

      testWidgets('titles: visible on sort, for screen readers on ⋯', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, [c('a')]);
        await tester.tap(find.byType(SortChip));
        await tester.pumpAndSettle();
        final title = tester.widget<Text>(find.text('Sort by'));
        expect(title.textAlign, TextAlign.center);
        expect(title.style!.fontSize, 17);
        expect(title.style!.fontWeight, FontWeight.w600);
        expect(find.byType(IconButton), findsNothing);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.text('Sort by'), findsNothing);

        await tester.tap(find.bySemanticsLabel('More options'));
        await tester.pumpAndSettle();
        expect(find.text('Comment actions'), findsNothing);
        expect(find.bySemanticsLabel('Comment actions'), findsOneWidget);
        expect(find.byType(IconButton), findsNothing);
        final row = tester.widget<Text>(find.text('Report'));
        expect(row.style!.fontSize, 15);
        await tester.drag(find.text('Report'), const Offset(0, 300));
        await tester.pumpAndSettle();
        expect(find.text('Report'), findsNothing);
        semantics.dispose();
      });
    });

    testWidgets('text sizes come from the style and can be overridden', (
      tester,
    ) async {
      double size(Finder text) {
        final paragraph = tester.renderObject<RenderParagraph>(text);
        return paragraph.text.style!.fontSize ??
            (paragraph.text as TextSpan).children!.first.style!.fontSize!;
      }

      await pump(tester, [c('a', up: 3)]);
      expect(size(find.text('Body a')), 15);
      expect(size(find.text('Name a')), 14);
      expect(size(find.text('1h ago')), 13);
      expect(size(find.text('3')), 14);
      expect(size(find.text('Reply')), 14);

      await pump(
        tester,
        [c('a', up: 3)],
        style: const CommentsStyle.light(
          bodyTextStyle: TextStyle(fontSize: 17),
          nameTextStyle: TextStyle(fontSize: 16),
          timeTextStyle: TextStyle(fontSize: 11),
          actionTextStyle: TextStyle(fontSize: 12),
        ),
      );
      expect(size(find.text('Body a')), 17);
      expect(size(find.text('Name a')), 16);
      expect(size(find.text('1h ago')), 11);
      expect(size(find.text('3')), 12);
    });

    testWidgets('text takes the host font, or the comments font if set', (
      tester,
    ) async {
      String? family(Finder text) {
        final span = tester.renderObject<RenderParagraph>(text).text;
        return span.style?.fontFamily ??
            (span as TextSpan).children?.first.style?.fontFamily;
      }

      Future<void> openReport() async {
        await tester.tap(find.bySemanticsLabel('More options'));
        await tester.pumpAndSettle();
      }

      final comments = [
        FakeComment(
          'a',
          'Name a',
          '<p>Body <code>x</code></p>',
          age: const Duration(hours: 1),
        ),
      ];
      await pump(
        tester,
        comments,
        theme: ThemeData(fontFamily: 'Host'),
        tokens: MemoryTokenStore.of('token'),
      );
      expect(family(find.text('Name a')), 'Host');
      expect(family(find.text('1h ago')), 'Host');
      expect(family(find.text('Popular')), 'Host');
      await openReport();
      expect(family(find.text('Report')), 'Host');
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(family(find.text('Report')), 'Host');
      expect(family(find.text('Spam')), 'Host');
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();

      await pump(
        tester,
        comments,
        theme: ThemeData(fontFamily: 'Host'),
        tokens: MemoryTokenStore.of('token'),
        style: const CommentsStyle.light(
          fontFamily: 'Comments',
          fontFamilyFallback: ['Fallback'],
        ),
      );
      await tester.pumpAndSettle();
      expect(family(find.text('Name a')), 'Comments');
      expect(family(find.text('Popular')), 'Comments');
      final body = tester
          .renderObject<RenderParagraph>(find.textContaining('Body'))
          .text;
      expect(body.style!.fontFamily, 'Comments');
      expect(body.style!.fontFamilyFallback, ['Fallback']);
      // Code keeps its monospace font.
      final families = <String?>[];
      body.visitChildren((span) {
        if (span is TextSpan && (span.text ?? '').contains('x')) {
          families.add(span.style?.fontFamily);
        }
        return true;
      });
      expect(families, ['monospace']);
      await openReport();
      expect(family(find.text('Report')), 'Comments');
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(family(find.text('Report')), 'Comments');
      expect(family(find.text('Spam')), 'Comments');
    });

    group('signing in from an action', () {
      Future<void> signIn(WidgetTester tester) async {
        await tester.enterText(find.byType(TextField).first, 'sam@example.com');
        await tester.enterText(find.byType(TextField).last, 'secret12');
        final button = find.widgetWithText(FilledButton, 'Sign In');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      testWidgets(
        'a guest like: the vote goes through, then the list reloads',
        (tester) async {
          final comment = c('a', up: 4);
          final server = await pump(tester, [comment]);
          await tester.tap(find.bySemanticsLabel(RegExp('^Like, ')));
          await tester.pumpAndSettle();
          await signIn(tester);

          final sent = server.requests.map((r) => r.split('?').first).toList();
          final vote = sent.indexWhere((r) => r.endsWith('/vote'));
          final lists = [
            for (var i = 0; i < sent.length; i++)
              if (sent[i].endsWith('/comments')) i,
          ];
          expect(lists, hasLength(2));
          expect(
            vote,
            lessThan(lists.last),
            reason: 'the reload sees the vote',
          );
          expect(server.listBearers, [null, 'Bearer signed-in']);
          expect(comment.vote, 1);
          expect(find.text('5'), findsOneWidget);
          expect(find.bySemanticsLabel('Like, 5'), findsOneWidget);
        },
      );

      testWidgets('a guest report: the report sheet still opens after it', (
        tester,
      ) async {
        await pump(tester, [c('a')]);
        await tester.tap(find.bySemanticsLabel('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Report'));
        await tester.pumpAndSettle();
        await signIn(tester);
        expect(find.text('Report'), findsOneWidget);
      });

      testWidgets('the header button: one reload, and the user shows', (
        tester,
      ) async {
        final server = await pump(tester, [c('a')]);
        await tester.tap(
          find.descendant(
            of: find.byType(HeaderSignInButton),
            matching: find.text('Login'),
          ),
        );
        await tester.pumpAndSettle();
        await signIn(tester);
        expect(server.listBearers, [null, 'Bearer signed-in']);
        expect(
          find.descendant(
            of: find.byType(HeaderAccountButton),
            matching: find.text('Sam'),
          ),
          findsOneWidget,
        );
      });
    });

    group('signed-in header', () {
      Finder account() => find.byType(HeaderAccountButton);
      Finder name() =>
          find.descendant(of: account(), matching: find.text('Sam'));
      Finder signIn() => find.descendant(
        of: find.byType(HeaderSignInButton),
        matching: find.text('Login'),
      );

      testWidgets('a restored session loads its user and can sign out', (
        tester,
      ) async {
        final tokens = MemoryTokenStore.of('token');
        final server = await pump(tester, [c('a')], tokens: tokens);
        expect(name(), findsOneWidget);
        expect(signIn(), findsNothing);
        expect(server.requests.where((r) => r.endsWith('/me?')), hasLength(1));

        await tester.tap(name());
        await tester.pumpAndSettle();
        expect(
          find.text('Sam'),
          findsOneWidget,
          reason: 'no title in the menu',
        );
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(find.text('Sign out'), findsNothing);
        expect(name(), findsNothing);
        expect(signIn(), findsOneWidget);
        expect(tokens.tokens, isNull);
      });

      testWidgets('sign-out still works when the user could not be loaded', (
        tester,
      ) async {
        final tokens = MemoryTokenStore.of('token');
        final server = FakeServer([c('a')], now: now);
        final answer = server.client(tokens: tokens);
        tester.view.physicalSize = const Size(390, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        server.meError = (500, 'internal_error');
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ComntoComments(client: answer, topic: 't', now: () => now),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Account'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(signIn(), findsOneWidget);
      });

      testWidgets('SSO: avatar and name only, no menu and no sign-out', (
        tester,
      ) async {
        final tokens = MemoryTokenStore();
        await pump(
          tester,
          [c('a')],
          tokens: tokens,
          ssoToken: () async => 'host-token',
        );
        expect(tokens.tokens?.viaSso, isTrue);
        expect(name(), findsOneWidget);
        await tester.tap(name());
        await tester.pumpAndSettle();
        expect(find.text('Sign out'), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        expect(tokens.tokens, isNotNull);
      });

      testWidgets(
        'hiding the sign-in button does not hide the signed-in user',
        (tester) async {
          await pump(
            tester,
            [c('a')],
            tokens: MemoryTokenStore.of('token'),
            showSignInButton: false,
          );
          expect(name(), findsOneWidget);
        },
      );

      testWidgets('the host can hide the signed-in user', (tester) async {
        await pump(
          tester,
          [c('a')],
          tokens: MemoryTokenStore.of('token'),
          accountButton: CommentsAccountButton.hidden,
        );
        expect(name(), findsNothing);
        expect(
          find.descendant(of: account(), matching: find.byType(PersonAvatar)),
          findsNothing,
        );
        expect(signIn(), findsNothing, reason: 'still signed in');
      });

      testWidgets('the avatar alone still opens the menu', (tester) async {
        await pump(
          tester,
          [c('a')],
          tokens: MemoryTokenStore.of('token'),
          accountButton: CommentsAccountButton.avatarOnly,
        );
        expect(name(), findsNothing);
        expect(
          find.descendant(of: account(), matching: find.byType(PersonAvatar)),
          findsOneWidget,
        );
        await tester.tap(account());
        await tester.pumpAndSettle();
        expect(find.text('Sign out'), findsOneWidget);
      });

      testWidgets(
        'a dropdown with the name on computers',
        (tester) async {
          await pump(tester, [c('a')], tokens: MemoryTokenStore.of('token'));
          await tester.tap(name());
          await tester.pumpAndSettle();
          expect(
            find.widgetWithText(MenuItemButton, 'Sign out'),
            findsOneWidget,
          );
          expect(
            find.text('Sam'),
            findsNWidgets(2),
            reason: 'button and heading',
          );
          expect(find.byType(BottomSheet), findsNothing);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    });

    group('account settings', () {
      final pngBytes = Uint8List.fromList(const [
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
      ]);
      Finder header(String text) => find.descendant(
        of: find.byType(HeaderAccountButton),
        matching: find.text(text),
      );
      Finder input(String label) => find.widgetWithText(TextField, label).first;

      Future<FakeServer> open(
        WidgetTester tester, {
        Map<String, Object?>? self,
      }) async {
        final server = FakeServer([
          FakeComment(
            'a',
            'Sam',
            '<p>Mine</p>',
            age: const Duration(hours: 1),
            authorId: 'u1',
          ),
        ], now: now);
        if (self != null) server.self = self;
        await pump(
          tester,
          const [],
          tokens: MemoryTokenStore.of('token'),
          server: server,
        );
        await tester.tap(header('Sam'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit profile'));
        await tester.pumpAndSettle();
        return server;
      }

      Future<void> save(WidgetTester tester) async {
        final button = find.text('Save changes');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      testWidgets('nothing changed: saves without a password', (tester) async {
        final server = await open(tester);
        expect(tester.widget<TextField>(input('Name')).controller!.text, 'Sam');
        await save(tester);
        expect(
          server.profileSaves.single.containsKey('current_password'),
          isFalse,
        );
        expect(find.text('Your profile was updated.'), findsOneWidget);
      });

      testWidgets('a change needs the current password, as in the widget', (
        tester,
      ) async {
        final server = await open(tester);
        await tester.enterText(input('Name'), 'Samira');
        await save(tester);
        expect(
          find.text('Please enter your current password.'),
          findsOneWidget,
        );
        expect(server.profileSaves, isEmpty);
      });

      testWidgets('refuses what the widget refuses, before sending', (
        tester,
      ) async {
        final server = await open(tester);
        Future<void> refused(String field, String value, String message) async {
          final before = tester
              .widget<TextField>(input(field))
              .controller!
              .text;
          await tester.enterText(input(field), value);
          await save(tester);
          expect(find.textContaining(message), findsWidgets, reason: value);
          await tester.enterText(input(field), before);
          await tester.pumpAndSettle();
        }

        await refused('Name', 'S', 'at least 2 characters');
        await refused('Email', 'not-an-email', 'valid email');
        await refused('Username', 'ab', 'at least 3 characters');
        await tester.enterText(input('Current password'), 'current-pass');
        await refused('New password (optional)', 'short', 'at least 8');
        await tester.enterText(input('New password (optional)'), 'long-enough');
        await tester.enterText(input('Confirm new password'), 'different');
        await save(tester);
        expect(find.textContaining('do not match'), findsOneWidget);
        expect(server.profileSaves, isEmpty);
      });

      testWidgets('saves the fields as the widget sends them; the header and '
          'own comments change with no reload', (tester) async {
        final server = await open(tester);
        final lists = server.listBearers.length;
        await tester.enterText(input('Name'), '  Samira  ');
        await tester.enterText(input('Email'), ' Samira@Example.COM ');
        await tester.enterText(input('Username'), 'Sam-1_!');
        await tester.enterText(input('Current password'), 'current-pass');
        await tester.enterText(
          input('New password (optional)'),
          'new-password',
        );
        await tester.enterText(input('Confirm new password'), 'new-password');
        await save(tester);
        expect(server.profileSaves.single, {
          'name': 'Samira',
          'email': 'samira@example.com',
          'username': 'sam-1',
          'current_password': 'current-pass',
          'new_password': 'new-password',
          'new_password_confirmation': 'new-password',
        });
        expect(find.text('Your profile was updated.'), findsOneWidget);
        expect(
          tester.widget<TextField>(input('Current password')).controller!.text,
          isEmpty,
        );
        expect(
          find.byType(IconButton),
          findsNothing,
          reason: 'no close button',
        );
        final title = tester.widget<Text>(find.text('Edit profile'));
        expect(title.textAlign, TextAlign.center);
        await tester.drag(find.text('Edit profile'), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(find.text('Edit profile'), findsNothing);
        expect(header('Samira'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(CommentTile),
            matching: find.text('Samira'),
          ),
          findsOneWidget,
        );
        expect(server.listBearers.length, lists, reason: 'no reload');
      });

      testWidgets('a moderator stays one after a save', (tester) async {
        final server = await open(
          tester,
          self: {...selfUserJson(), 'is_moderator': true},
        );
        await save(tester);
        expect(server.profileSaves, hasLength(1));
        final state = tester.element(find.byType(AccountSheet));
        expect(
          CommentsScope.of(
            state,
          ).controller.client.currentUser.value?.isModerator,
          isTrue,
        );
      });

      testWidgets('server refusals show as messages and do not refresh', (
        tester,
      ) async {
        final server = await open(tester);
        await tester.enterText(input('Name'), 'Samira');
        await tester.enterText(input('Current password'), 'wrong-pass');
        server.profileError = (401, 'current_password_incorrect');
        await save(tester);
        expect(
          find.text('Your current password is incorrect.'),
          findsOneWidget,
        );
        expect(server.requests.where((r) => r.contains('/refresh')), isEmpty);

        server.profileError = (409, 'email_taken');
        await save(tester);
        expect(find.text('This email is already in use.'), findsOneWidget);

        server.profileError = (409, 'username_taken');
        await save(tester);
        expect(find.text('This username is already taken.'), findsWidgets);
      });

      testWidgets('the username is checked when the field is left', (
        tester,
      ) async {
        final server = await open(tester)
          ..takenUsernames = {'taken-name'};
        await tester.tap(input('Username'));
        await tester.enterText(input('Username'), 'Taken-Name');
        await tester.tap(input('Name'));
        await tester.pumpAndSettle();
        expect(
          server.requests.where((r) => r.contains('username=taken-name')),
          hasLength(1),
        );
        expect(find.text('This username is already taken.'), findsOneWidget);
        await save(tester);
        expect(server.profileSaves, isEmpty);

        await tester.tap(input('Username'));
        await tester.enterText(input('Username'), 'free-name');
        await tester.tap(input('Name'));
        await tester.pumpAndSettle();
        expect(find.text('Username is available.'), findsOneWidget);
      });

      testWidgets('picking an avatar uploads it at once; the header follows', (
        tester,
      ) async {
        debugAvatarPicker = () async => pngBytes;
        addTearDown(() => debugAvatarPicker = null);
        final server = await open(tester);
        await tester.tap(find.text('Change avatar'));
        await tester.pumpAndSettle();
        expect(server.avatarUploads.single, pngBytes);
        expect(server.profileSaves, isEmpty);
        final avatar = tester.widget<PersonAvatar>(
          find.descendant(
            of: find.byType(HeaderAccountButton),
            matching: find.byType(PersonAvatar),
          ),
        );
        expect(avatar.url, 'https://img.test/s.jpg');

        await tester.tap(find.text('Delete avatar'));
        await tester.pumpAndSettle();
        expect(find.text('Delete avatar'), findsNothing);
      });

      testWidgets('refuses a file the server would refuse, without sending', (
        tester,
      ) async {
        Uint8List next = Uint8List.fromList(const [1, 2, 3, 4]);
        debugAvatarPicker = () async => next;
        addTearDown(() => debugAvatarPicker = null);
        final server = await open(tester);
        await tester.tap(find.text('Change avatar'));
        await tester.pumpAndSettle();
        expect(find.text('Unsupported file type.'), findsOneWidget);

        // Over the site's max_image_bytes.
        next = Uint8List(1001)..setAll(0, pngBytes);
        await tester.tap(find.text('Change avatar'));
        await tester.pumpAndSettle();
        expect(find.textContaining('File too large'), findsOneWidget);
        expect(server.avatarUploads, isEmpty);
      });

      testWidgets('a failed upload says so and keeps the old picture', (
        tester,
      ) async {
        final server = FakeServer([c('a')], now: now);
        server.avatarError = (400, 'unsupported_file_type');
        debugAvatarPicker = () async => pngBytes;
        addTearDown(() => debugAvatarPicker = null);
        await pump(
          tester,
          const [],
          tokens: MemoryTokenStore.of('token'),
          server: server,
        );
        await tester.tap(header('Sam'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit profile'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Change avatar'));
        await tester.pumpAndSettle();
        expect(find.text('Unsupported file type.'), findsOneWidget);
        expect(find.byType(Image), findsNothing);
      });

      testWidgets('not offered on an SSO-only site; sign-out stays', (
        tester,
      ) async {
        await pump(
          tester,
          [c('a')],
          ssoOnly: true,
          tokens: MemoryTokenStore.of('token'),
        );
        await tester.tap(header('Sam'));
        await tester.pumpAndSettle();
        expect(find.text('Edit profile'), findsNothing);
        expect(find.text('Sign out'), findsOneWidget);
      });

      testWidgets(
        'a dialog on computers',
        (tester) async {
          await open(tester);
          expect(find.byType(Dialog), findsOneWidget);
          expect(find.byType(BottomSheet), findsNothing);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets('Arabic, right to left', (tester) async {
        final server = FakeServer([c('a')], now: now);
        tester.view.physicalSize = const Size(390, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: ComntoComments(
                client: server.client(tokens: MemoryTokenStore.of('token')),
                topic: 't',
                now: () => now,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(header('Sam'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('تعديل الملف الشخصي'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('كلمة المرور الحالية'), findsOneWidget);
        final email = tester.widget<TextField>(
          find.widgetWithText(TextField, 'البريد الإلكتروني'),
        );
        expect(email.textDirection, TextDirection.ltr);
      });
    });

    group('sharing a comment', () {
      Future<void> openMenu(WidgetTester tester) async {
        await tester.tap(find.bySemanticsLabel('More options').first);
        await tester.pumpAndSettle();
      }

      test('the link has the widget\'s format', () {
        expect(
          commentLink('https://site.test/p?x=1#old', 'c1'),
          'https://site.test/p?x=1#comment-c1',
        );
        expect(commentLink('not a url', 'c1'), isNull);
        expect(commentLink(null, 'c1'), isNull);
      });

      testWidgets('no address, no Share', (tester) async {
        await pump(tester, [c('a')]);
        await openMenu(tester);
        expect(find.text('Share'), findsNothing);
      });

      testWidgets('the address goes out with the first page', (tester) async {
        final server = await pump(tester, [
          c('a'),
        ], topicUrl: 'https://site.test/p');
        final lists = server.requests.where((r) => r.contains('/topics/'));
        expect(lists.first, contains('page_url=https'));
      });

      testWidgets('a phone gets the share sheet', (tester) async {
        final shared = <Map<Object?, Object?>>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/share'),
          (call) async {
            shared.add(call.arguments as Map<Object?, Object?>);
            return 'dev.fluttercommunity.plus/share/success';
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            const MethodChannel('dev.fluttercommunity.plus/share'),
            null,
          ),
        );
        await pump(tester, [c('a')], topicUrl: 'https://site.test/p');
        await openMenu(tester);
        await tester.tap(find.text('Share'));
        await tester.pumpAndSettle();
        expect(shared.single['uri'], 'https://site.test/p#comment-a');
        expect(find.text('Link copied'), findsNothing);
      });

      testWidgets(
        'a computer copies, and says so for a moment',
        (tester) async {
          final copied = <Object?>[];
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async {
              if (call.method == 'Clipboard.setData') {
                copied.add((call.arguments as Map)['text']);
              }
              return null;
            },
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null),
          );
          await pump(tester, [c('a')], topicUrl: 'https://site.test/p');
          await openMenu(tester);
          await tester.tap(find.widgetWithText(MenuItemButton, 'Share'));
          await tester.pumpAndSettle();
          expect(copied, ['https://site.test/p#comment-a']);
          expect(find.text('Link copied'), findsOneWidget);
          await tester.pump(const Duration(seconds: 3));
          expect(find.text('Link copied'), findsNothing);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    });

    group('comment menu', () {
      FakeComment person(
        String id,
        String body, {
        int up = 0,
        bool guest = false,
      }) => FakeComment(
        id,
        guest ? 'Visitor' : 'Remy',
        body,
        age: const Duration(hours: 1),
        up: up,
        guest: guest,
      );

      Future<void> openMenu(WidgetTester tester) async {
        await tester.tap(find.bySemanticsLabel('More options').first);
        await tester.pumpAndSettle();
      }

      List<String> rows(WidgetTester tester) => [
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byWidgetPredicate((w) => w is CommentsMenuSheet),
            matching: find.byType(Text),
          ),
        ))
          text.data!.replaceAll(RegExp('[\u2068\u2069]'), ''),
      ];

      Future<List<Object?>> watchClipboard(WidgetTester tester) async {
        final copied = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied.add((call.arguments as Map)['text']);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        return copied;
      }

      testWidgets('everything, in order', (tester) async {
        final server = FakeServer(
          [person('a', '<p>Hello</p>', up: 2)],
          now: now,
          profilesEnabled: true,
        );
        await pump(
          tester,
          const [],
          server: server,
          topicUrl: 'https://s.test/p',
        );
        await openMenu(tester);
        expect(rows(tester), [
          "Remy's profile",
          'Votes',
          'Copy text',
          'Share',
          'Report',
        ]);
      });

      testWidgets('without profiles, votes or an address: copy and report', (
        tester,
      ) async {
        await pump(tester, [person('a', '<p>Hello</p>')]);
        await openMenu(tester);
        expect(rows(tester), ['Copy text', 'Report']);
      });

      testWidgets('a guest\'s comment has no profile row', (tester) async {
        final server = FakeServer(
          [person('a', '<p>Hello</p>', guest: true)],
          now: now,
          profilesEnabled: true,
        );
        await pump(tester, const [], server: server);
        await openMenu(tester);
        expect(rows(tester), ['Copy text', 'Report']);
      });

      testWidgets('the profile row opens the profile', (tester) async {
        final server = FakeServer(
          [person('a', '<p>Hello</p>')],
          now: now,
          profilesEnabled: true,
        );
        await pump(tester, const [], server: server);
        await openMenu(tester);
        await tester.tap(find.textContaining('profile'));
        await tester.pumpAndSettle();
        expect(
          server.requests.where((r) => r.contains('/users/user-Remy/')),
          hasLength(1),
        );
      });

      testWidgets('copies text only, and spoilers stay hidden', (tester) async {
        final copied = await watchClipboard(tester);
        await pump(tester, [
          person(
            'a',
            '<p>Before <mark>the twist</mark> after</p>'
                '<p><a href="https://i.test/o.jpg"><img src="https://i.test/m.jpg"></a></p>'
                '<p>Last <a href="https://x.test">link</a></p>',
          ),
        ]);
        await openMenu(tester);
        await tester.tap(find.text('Copy text'));
        await tester.pumpAndSettle();
        expect(copied, ['Before [spoiler] after\nLast link']);
        expect(find.text('Text copied'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        expect(find.text('Text copied'), findsNothing);
      });

      testWidgets('nothing to copy from images or a spoiler alone', (
        tester,
      ) async {
        for (final body in const [
          '<p><img src="https://i.test/m.jpg"></p>',
          '<p><mark>the twist</mark></p>',
        ]) {
          await pump(tester, [person('a', body)]);
          await openMenu(tester);
          expect(find.text('Copy text'), findsNothing, reason: body);
          expect(find.text('Report'), findsOneWidget, reason: body);
          await tester.tapAt(const Offset(5, 5));
          await tester.pumpAndSettle();
        }
      });

      group('report on your own comment', () {
        FakeComment mine(String id, String body) => FakeComment(
          id,
          'Sam',
          body,
          age: const Duration(hours: 1),
          authorId: 'u1',
        );

        Future<void> showAs(WidgetTester tester, ComntoClient client) async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ComntoComments(
                  client: client,
                  topic: 't',
                  now: () => now,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        testWidgets('hidden on yours, kept on everyone else\'s', (
          tester,
        ) async {
          final server = FakeServer([
            mine('a', '<p>Mine</p>'),
            FakeComment(
              'b',
              'Other',
              '<p>Theirs</p>',
              age: const Duration(hours: 1),
            ),
          ], now: now);
          final client = server.client();
          await client.signInWithEmail(email: 'sam@example.com', password: 'x');
          await showAs(tester, client);

          await tester.tap(find.bySemanticsLabel('More options').first);
          await tester.pumpAndSettle();
          expect(find.text('Copy text'), findsOneWidget);
          expect(find.text('Report'), findsNothing);
          await tester.tapAt(const Offset(5, 5));
          await tester.pumpAndSettle();

          await tester.tap(find.bySemanticsLabel('More options').last);
          await tester.pumpAndSettle();
          expect(find.text('Report'), findsOneWidget);
        });

        testWidgets('hidden once a restored session knows its user', (
          tester,
        ) async {
          final server = FakeServer([mine('a', '<p>Mine</p>')], now: now);
          await showAs(
            tester,
            server.client(tokens: MemoryTokenStore.of('token')),
          );
          await tester.tap(find.bySemanticsLabel('More options').first);
          await tester.pumpAndSettle();
          expect(find.text('Report'), findsNothing);
        });

        testWidgets('a guest still sees it', (tester) async {
          final server = FakeServer([mine('a', '<p>Mine</p>')], now: now);
          await showAs(tester, server.client());
          await tester.tap(find.bySemanticsLabel('More options').first);
          await tester.pumpAndSettle();
          expect(find.text('Report'), findsOneWidget);
        });
      });

      testWidgets(
        'an app deep link can be shared and stays off the server',
        (tester) async {
          final copied = await watchClipboard(tester);
          final server = await pump(tester, [
            c('a'),
          ], topicUrl: 'myapp:/topics/7');
          final lists = server.requests.where((r) => r.contains('/topics/'));
          expect(lists.first, isNot(contains('page_url')));
          await openMenu(tester);
          await tester.tap(find.widgetWithText(MenuItemButton, 'Share'));
          await tester.pumpAndSettle();
          expect(copied, ['myapp:/topics/7#comment-a']);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    });

    group('user profile', () {
      Map<String, Object?> history(
        String id, {
        String? title,
        String? url,
        String identifier = 'topic-1',
        bool deleted = false,
      }) => {
        ...FakeComment(
          id,
          'Remy',
          '<p>Body $id</p>',
          age: const Duration(hours: 2),
          deleted: deleted,
        ).json(now),
        'replies_count': null,
        'topic': {'identifier': identifier, 'title': title, 'url': url},
        'url': url == null ? null : '$url#comment-$id',
      };

      /// Answers profile requests from [pages], by cursor.
      Future<http.Response> Function(http.Request) profile(
        Map<String?, List<Map<String, Object?>>> pages, {
        int count = 2,
      }) => (request) async {
        final cursor = request.url.queryParameters['cursor'];
        final page = pages[cursor]!;
        final next = pages.containsKey('${cursor ?? 0}x')
            ? '${cursor ?? 0}x'
            : null;
        return json(200, {
          'success': true,
          'data': {
            'user': {
              'uuid': 'user-Remy',
              'name': 'Remy Full Name',
              'username': 'remy',
              'is_moderator': false,
              'comments_count': count,
            },
            'comments': page,
          },
          'meta': {
            'next_cursor': next,
            'has_more': next != null,
            'total': count,
          },
        });
      };

      Finder sheetText(String text) => find.descendant(
        of: find.byType(ProfileSheet),
        matching: find.text(text),
      );

      testWidgets('tapping the name shows the details from the API', (
        tester,
      ) async {
        final fake =
            FakeServer(
                [
                  FakeComment(
                    'a',
                    'Remy',
                    '<p>Hi</p>',
                    age: const Duration(hours: 1),
                  ),
                ],
                now: now,
                profilesEnabled: true,
              )
              ..profiles = profile({
                null: [
                  history('h1', title: 'The topic', url: 'https://s.test/p'),
                  history('h2'),
                ],
              });
        await pump(tester, const [], server: fake);
        await tester.tap(find.text('Remy'));
        await tester.pumpAndSettle();
        expect(
          sheetText('Remy Full Name'),
          findsNWidgets(3),
          reason: 'top, rows',
        );
        expect(find.textContaining('remy'), findsWidgets);
        expect(find.textContaining('2 comments'), findsOneWidget);
        expect(sheetText('The topic'), findsOneWidget);
        expect(find.text('Body h1'), findsOneWidget);
        expect(find.text('Body h2'), findsOneWidget);
        expect(
          fake.requests.where((r) => r.contains('/users/user-Remy/comments')),
          hasLength(1),
        );
      });

      testWidgets('the avatar opens it too', (tester) async {
        final fake = FakeServer(
          [
            FakeComment(
              'a',
              'Remy',
              '<p>Hi</p>',
              age: const Duration(hours: 1),
            ),
          ],
          now: now,
          profilesEnabled: true,
        )..profiles = profile({null: []}, count: 0);
        await pump(tester, const [], server: fake);
        await tester.tap(find.byType(CommentAvatar));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSheet), findsOneWidget);
        expect(find.text('No comments yet.'), findsOneWidget);
      });

      testWidgets('closed where the site has no profiles, as in the widget', (
        tester,
      ) async {
        final fake = FakeServer([
          FakeComment('a', 'Remy', '<p>Hi</p>', age: const Duration(hours: 1)),
        ], now: now);
        await pump(tester, const [], server: fake);
        await tester.tap(find.text('Remy'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSheet), findsNothing);
      });

      testWidgets('guests and deleted comments have no profile', (
        tester,
      ) async {
        final fake = FakeServer(
          [
            FakeComment(
              'a',
              'A guest',
              '<p>Hi</p>',
              age: const Duration(hours: 1),
              guest: true,
            ),
            FakeComment(
              'b',
              'Gone',
              '<p>x</p>',
              age: const Duration(hours: 1),
              deleted: true,
            ),
          ],
          now: now,
          profilesEnabled: true,
        );
        await pump(tester, const [], server: fake);
        await tester.tap(find.text('A guest'));
        await tester.tap(find.text('This comment is deleted'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSheet), findsNothing);
      });

      testWidgets('"View comment" gives the host the topic and the comment', (
        tester,
      ) async {
        final opened = <(CommentTopicInfo, String)>[];
        final fake =
            FakeServer(
                [
                  FakeComment(
                    'a',
                    'Remy',
                    '<p>Hi</p>',
                    age: const Duration(hours: 1),
                  ),
                ],
                now: now,
                profilesEnabled: true,
              )
              ..profiles = profile({
                null: [
                  history('h1', title: 'The topic', url: 'https://s.test/p'),
                ],
              }, count: 1);
        await pump(
          tester,
          const [],
          server: fake,
          onOpenComment: (topic, id) => opened.add((topic, id)),
        );
        await tester.tap(find.text('Remy'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open comment'));
        await tester.pumpAndSettle();
        final (topic, id) = opened.single;
        expect(id, 'h1');
        expect(topic.identifier, 'topic-1');
        expect(topic.title, 'The topic');
        expect(topic.url, 'https://s.test/p');
        expect(topic.commentUrl, 'https://s.test/p#comment-h1');
        expect(find.byType(ProfileSheet), findsNothing);
      });

      testWidgets('without the callback there is no "View comment"', (
        tester,
      ) async {
        final fake =
            FakeServer(
                [
                  FakeComment(
                    'a',
                    'Remy',
                    '<p>Hi</p>',
                    age: const Duration(hours: 1),
                  ),
                ],
                now: now,
                profilesEnabled: true,
              )
              ..profiles = profile({
                null: [history('h1', title: 'The topic')],
              }, count: 1);
        await pump(tester, const [], server: fake);
        await tester.tap(find.text('Remy'));
        await tester.pumpAndSettle();
        expect(find.text('Body h1'), findsOneWidget);
        expect(find.text('Open comment'), findsNothing);
      });

      testWidgets('a deleted comment says so and cannot be opened', (
        tester,
      ) async {
        final fake =
            FakeServer(
                [
                  FakeComment(
                    'a',
                    'Remy',
                    '<p>Hi</p>',
                    age: const Duration(hours: 1),
                  ),
                ],
                now: now,
                profilesEnabled: true,
              )
              ..profiles = profile({
                null: [history('h1', title: 'The topic', deleted: true)],
              }, count: 1);
        await pump(
          tester,
          const [],
          server: fake,
          onOpenComment: (_, _) => fail('nothing to open'),
        );
        await tester.tap(find.text('Remy'));
        await tester.pumpAndSettle();
        expect(
          find.text('This comment is no longer available.'),
          findsOneWidget,
        );
        expect(find.text('Open comment'), findsNothing);
      });

      testWidgets('the history pages as it scrolls', (tester) async {
        final fake =
            FakeServer(
                [
                  FakeComment(
                    'a',
                    'Remy',
                    '<p>Hi</p>',
                    age: const Duration(hours: 1),
                  ),
                ],
                now: now,
                profilesEnabled: true,
              )
              ..profiles = profile({
                null: [for (var i = 0; i < 5; i++) history('p$i')],
                '0x': [history('q0')],
              }, count: 6);
        await pump(tester, const [], server: fake);
        await tester.tap(find.text('Remy'));
        await tester.pumpAndSettle();
        await tester.dragUntilVisible(
          find.text('Body q0'),
          find.descendant(
            of: find.byType(ProfileSheet),
            matching: find.byType(Scrollable),
          ),
          const Offset(0, -200),
        );
        expect(find.text('Body q0'), findsOneWidget);
        expect(
          fake.requests.where((r) => r.contains('cursor=0x')),
          hasLength(1),
        );
      });

      testWidgets('a failure offers a retry', (tester) async {
        var fails = true;
        final answer = profile({null: []}, count: 0);
        final fake =
            FakeServer(
                [
                  FakeComment(
                    'a',
                    'Remy',
                    '<p>Hi</p>',
                    age: const Duration(hours: 1),
                  ),
                ],
                now: now,
                profilesEnabled: true,
              )
              ..profiles = (request) async {
                if (fails) return error(500, 'x', code: 'internal_error');
                return answer(request);
              };
        await pump(tester, const [], server: fake);
        await tester.tap(find.text('Remy'));
        await tester.pumpAndSettle();
        expect(find.text("Couldn't load this profile"), findsOneWidget);
        expect(sheetText('Remy'), findsOneWidget, reason: 'known already');
        fails = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('No comments yet.'), findsOneWidget);
      });

      testWidgets('own profile from the menu follows an edit at once', (
        tester,
      ) async {
        final fake = FakeServer([c('a')], now: now, profilesEnabled: true)
          ..profiles = profile({null: []}, count: 0);
        await pump(
          tester,
          const [],
          tokens: MemoryTokenStore.of('token'),
          server: fake,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(HeaderAccountButton),
            matching: find.text('Sam'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('View profile'));
        await tester.pumpAndSettle();
        expect(sheetText('Sam'), findsOneWidget);
        final state = tester.element(find.byType(ProfileSheet));
        await tester.runAsync(
          () => CommentsScope.of(state).controller.client.updateProfile(
            name: 'Samira',
            email: 'a@b.c',
            username: 'samira',
            currentPassword: 'current-pass',
          ),
        );
        await tester.pumpAndSettle();
        expect(sheetText('Samira'), findsOneWidget);
      });

      testWidgets('SSO: the header opens their profile, no menu', (
        tester,
      ) async {
        final fake = FakeServer([c('a')], now: now, profilesEnabled: true)
          ..profiles = profile({null: []}, count: 0);
        await pump(
          tester,
          const [],
          server: fake,
          ssoToken: () async => 'host',
        );
        await tester.tap(
          find.descendant(
            of: find.byType(HeaderAccountButton),
            matching: find.text('Sam'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSheet), findsOneWidget);
        expect(find.text('Sign out'), findsNothing);
      });

      /// A host screen with no comments on it, and a button that runs [open].
      Future<List<bool>> hostScreen(
        WidgetTester tester,
        ComntoClient client,
        Future<bool> Function(BuildContext context, ComntoClient client) open, {
        bool settle = true,
      }) async {
        final results = <bool>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async =>
                      results.add(await open(context, client)),
                  child: const Text('Host button'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Host button'));
        // A loading placeholder pulses, so it never settles.
        settle
            ? await tester.pumpAndSettle()
            : await tester.pump(const Duration(milliseconds: 500));
        return results;
      }

      testWidgets('the host opens the own profile, whatever the site says', (
        tester,
      ) async {
        final fake = FakeServer(const [], now: now)
          ..profiles = profile({null: []}, count: 0);
        final results = await hostScreen(
          tester,
          fake.client(tokens: MemoryTokenStore.of('token')),
          (context, client) => showComntoProfile(context, client: client),
        );
        expect(sheetText('Sam'), findsOneWidget);
        expect(
          fake.requests.where((r) => r.contains('/topics/')),
          isEmpty,
          reason: 'no topic is loaded',
        );
        Navigator.of(tester.element(find.byType(ProfileSheet))).pop();
        await tester.pumpAndSettle();
        expect(results, [true]);
      });

      testWidgets('nothing opens for a guest', (tester) async {
        final fake = FakeServer(const [], now: now);
        final results = await hostScreen(
          tester,
          fake.client(),
          (context, client) => showComntoAccountMenu(context, client: client),
        );
        expect(find.byType(BottomSheet), findsNothing);
        expect(results, [false]);
      });

      testWidgets('the host opens the account menu', (tester) async {
        final fake = FakeServer(const [], now: now)
          ..profiles = profile({null: []}, count: 0);
        final client = fake.client(tokens: MemoryTokenStore.of('token'));
        await hostScreen(
          tester,
          client,
          (context, client) => showComntoAccountMenu(context, client: client),
        );
        expect(find.text('View profile'), findsOneWidget, reason: 'host asked');
        expect(find.text('Edit profile'), findsOneWidget);
        await tester.tap(find.text('View profile'));
        await tester.pumpAndSettle();
        expect(sheetText('Sam'), findsOneWidget);
        Navigator.of(tester.element(find.byType(ProfileSheet))).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Host button'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(client.currentUser.value, isNull);
      });

      testWidgets("SSO: the host's account menu is the profile", (
        tester,
      ) async {
        final fake = FakeServer(const [], now: now)
          ..profiles = profile({null: []}, count: 0);
        final client = fake.client(ssoToken: () async => 'host');
        await tester.runAsync(client.signInWithSso);
        await hostScreen(
          tester,
          client,
          (context, client) => showComntoAccountMenu(context, client: client),
          settle: false,
        );
        expect(find.byType(ProfileSheet), findsOneWidget);
        expect(find.text('Sign out'), findsNothing);
      });

      testWidgets(
        'a dialog on computers',
        (tester) async {
          final fake = FakeServer(
            [
              FakeComment(
                'a',
                'Remy',
                '<p>Hi</p>',
                age: const Duration(hours: 1),
              ),
            ],
            now: now,
            profilesEnabled: true,
          )..profiles = profile({null: []}, count: 0);
          await pump(tester, const [], server: fake);
          await tester.tap(find.text('Remy'));
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsOneWidget);
          expect(find.byType(BottomSheet), findsNothing);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      RenderParagraph bodyParagraph(WidgetTester tester, String needle) =>
          tester.renderObject<RenderParagraph>(
            find.textContaining(needle, findRichText: true),
          );

      TextSpan mentionSpan(RenderParagraph p, String needle) {
        TextSpan? found;
        p.text.visitChildren((span) {
          if (span is TextSpan && (span.text?.contains(needle) ?? false)) {
            found = span;
            return false;
          }
          return true;
        });
        return found!;
      }

      Future<void> tapInParagraph(
        WidgetTester tester,
        RenderParagraph p,
        String needle, {
        bool settle = true,
      }) async {
        final text = p.text.toPlainText(
          includeSemanticsLabels: false,
          includePlaceholders: false,
        );
        final i = text.indexOf(needle);
        expect(i, isNonNegative, reason: 'no "$needle" in "$text"');
        final box = p
            .getBoxesForSelection(
              TextSelection(baseOffset: i, extentOffset: i + needle.length),
            )
            .first;
        await tester.tapAt(p.localToGlobal(box.toRect().center));
        // A loading placeholder pulses, so it never settles.
        settle
            ? await tester.pumpAndSettle()
            : await tester.pump(const Duration(milliseconds: 500));
      }

      testWidgets('tapping a mention in a comment body opens their profile', (
        tester,
      ) async {
        final fake =
            FakeServer(
                [
                  FakeComment(
                    'a',
                    'Kai',
                    '<p>Thanks <span data-type="mention" data-id="user-Remy" '
                        'data-label="Remy">@Remy</span> for the answer!</p>',
                    age: const Duration(hours: 1),
                  ),
                ],
                now: now,
                profilesEnabled: true,
              )
              ..profiles = profile({
                null: [
                  history('h1', title: 'The topic', url: 'https://s.test/p'),
                  history('h2'),
                ],
              });
        await pump(tester, const [], server: fake);
        final p = bodyParagraph(tester, '@Remy');
        final span = mentionSpan(p, '@Remy');
        expect(span.style?.color, ThemeData().colorScheme.primary);
        expect(span.style?.fontWeight, FontWeight.w600);
        expect(span.recognizer, isNotNull);
        expect(span.mouseCursor, SystemMouseCursors.click);

        await tapInParagraph(tester, p, '@Remy');
        expect(find.byType(ProfileSheet), findsOneWidget);
        expect(sheetText('Remy Full Name'), findsNWidgets(3));
        expect(find.textContaining('remy'), findsWidgets);
        expect(find.textContaining('2 comments'), findsOneWidget);
        expect(sheetText('The topic'), findsOneWidget);
        expect(find.text('Body h1'), findsOneWidget);
        expect(
          fake.requests.where((r) => r.contains('/users/user-Remy/comments')),
          hasLength(1),
        );
      });

      testWidgets(
        'mentions stay styled but are not tappable when profiles_enabled is off',
        (tester) async {
          final fake = FakeServer([
            FakeComment(
              'a',
              'Kai',
              '<p>Hello <span data-type="mention" data-id="user-Remy" '
                  'data-label="Remy">@Remy</span></p>',
              age: const Duration(hours: 1),
            ),
          ], now: now);
          await pump(tester, const [], server: fake);
          final p = bodyParagraph(tester, '@Remy');
          final span = mentionSpan(p, '@Remy');
          expect(span.style?.color, ThemeData().colorScheme.primary);
          expect(span.style?.fontWeight, FontWeight.w600);
          expect(span.recognizer, isNull);
          expect(span.mouseCursor, MouseCursor.defer);

          await tapInParagraph(tester, p, '@Remy');
          expect(find.byType(ProfileSheet), findsNothing);
          expect(fake.requests.where((r) => r.contains('/users/')), isEmpty);
        },
      );

      testWidgets('a mention opens the sheet before the server answers', (
        tester,
      ) async {
        final answer = Completer<http.Response>();
        final fake = FakeServer(
          [
            FakeComment(
              'a',
              'Kai',
              '<p>Hi <span data-type="mention" data-id="user-Remy" '
                  'data-label="Remy">@Remy</span></p>',
              age: const Duration(hours: 1),
            ),
          ],
          now: now,
          profilesEnabled: true,
        )..profiles = (_) => answer.future;
        await pump(tester, const [], server: fake);
        await tapInParagraph(
          tester,
          bodyParagraph(tester, '@Remy'),
          '@Remy',
          settle: false,
        );
        expect(find.byType(ProfileSheet), findsOneWidget);
        expect(sheetText('Remy'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ProfileSheet),
            matching: find.byType(SkeletonBlock),
          ),
          findsWidgets,
        );
        answer.complete(
          await profile({null: []}, count: 0)(
            http.Request('GET', Uri.parse('https://x.test/')),
          ),
        );
        await tester.pumpAndSettle();
        expect(sheetText('Remy Full Name'), findsOneWidget);
      });

      testWidgets('a deleted or unknown mentioned user gets the sheet with a '
          '"no longer available" state; guests are not tappable', (
        tester,
      ) async {
        final fake = FakeServer(
          [
            FakeComment(
              'a',
              'Kai',
              '<p><span data-type="mention" data-label="Visitor">@Visitor</span> '
                  '<span data-type="mention" data-id="user-Gone" '
                  'data-label="Gone">@Gone</span></p>',
              age: const Duration(hours: 1),
            ),
          ],
          now: now,
          profilesEnabled: true,
        );
        await pump(tester, const [], server: fake);
        final p = bodyParagraph(tester, '@Visitor');

        final guestSpan = mentionSpan(p, '@Visitor');
        expect(guestSpan.style?.color, ThemeData().colorScheme.primary);
        expect(guestSpan.style?.fontWeight, FontWeight.w600);
        expect(guestSpan.recognizer, isNull);
        await tapInParagraph(tester, p, '@Visitor');
        expect(find.byType(ProfileSheet), findsNothing);
        expect(fake.requests.where((r) => r.contains('/users/')), isEmpty);

        await tapInParagraph(tester, p, '@Gone');
        expect(find.byType(ProfileSheet), findsOneWidget);
        expect(sheetText('Gone'), findsOneWidget);
        expect(sheetText('This user is no longer available.'), findsOneWidget);
        expect(find.text("Couldn't load this profile"), findsNothing);
        expect(find.text('Retry'), findsNothing);
        expect(
          fake.requests.where((r) => r.contains('/users/user-Gone/')),
          hasLength(1),
        );
        // Closed as any sheet: a tap outside.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileSheet), findsNothing);
      });
    });

    group('voters', () {
      Map<String, Object?> voter(String name, {String? username}) => {
        'uuid': 'id-$name',
        'name': name,
        'username': username,
        'is_moderator': false,
      };

      /// Answers voter requests from [pages], by vote value, then by cursor.
      Future<http.Response> Function(http.Request) serve(
        Map<String, List<Map<String, Object?>>> pages,
      ) => (request) async {
        final q = request.url.queryParameters;
        final list = pages[q['value']] ?? const [];
        return json(200, list[int.parse(q['cursor'] ?? '0')]);
      };

      Map<String, Object?> page(
        List<Map<String, Object?>> voters, {
        int? next,
      }) => {
        'success': true,
        'data': voters,
        'meta': {'next_cursor': next?.toString(), 'has_more': next != null},
      };

      Finder voteTab(String count) =>
          find.descendant(of: find.byType(TabBar), matching: find.text(count));

      Future<void> openFromMenu(WidgetTester tester) async {
        await tester.tap(find.bySemanticsLabel('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Votes'));
        await tester.pumpAndSettle();
      }

      testWidgets('tabs show counts and each loads once, when opened', (
        tester,
      ) async {
        final comment = c('a', up: 2)..down = 1;
        final server = await pump(tester, [comment]);
        server.override = serve({
          '1': [
            page([voter('Night Star', username: 'star'), voter('Pixel')]),
          ],
          '-1': [
            page([voter('Byte Owl')]),
          ],
        });
        await openFromMenu(tester);
        expect(voteTab('2'), findsOneWidget);
        expect(voteTab('1'), findsOneWidget);
        expect(find.text('Night Star'), findsOneWidget);
        expect(find.textContaining('@star'), findsOneWidget);
        expect(find.text('Byte Owl'), findsNothing);
        final voters = server.requests.where((r) => r.contains('/vote'));
        expect(voters.single, contains('/comments/a/vote'));
        expect(voters.single, contains('value=1'));

        await tester.tap(voteTab('1'));
        await tester.pumpAndSettle();
        expect(find.text('Byte Owl'), findsOneWidget);
        expect(voters, hasLength(2));
        expect(voters.last, contains('value=-1'));

        await tester.tap(voteTab('2'));
        await tester.pumpAndSettle();
        expect(find.text('Night Star'), findsOneWidget);
        expect(voters, hasLength(2), reason: 'kept, not fetched again');
      });

      testWidgets('85% of the screen high, however few the votes', (
        tester,
      ) async {
        final server = await pump(tester, [c('a', up: 1)]);
        server.override = serve({
          '1': [
            page([voter('Pixel')]),
          ],
        });
        await openFromMenu(tester);
        final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(
          tester.getSize(find.byType(BottomSheet)).height,
          closeTo(screen.height * 0.85, 1),
        );
      });

      testWidgets('opens on the only tab with votes; none are asked for an '
          'empty tab', (tester) async {
        final comment = c('a')..down = 1;
        final server = await pump(tester, [comment]);
        server.override = serve({
          '-1': [
            page([voter('Byte Owl')]),
          ],
        });
        await openFromMenu(tester);
        expect(find.text('Byte Owl'), findsOneWidget);
        await tester.tap(voteTab('0'));
        await tester.pumpAndSettle();
        expect(find.text('No reactions yet'), findsOneWidget);
        final voters = server.requests.where((r) => r.contains('/vote'));
        expect(voters.single, contains('value=-1'));
      });

      testWidgets('the menu offers it only when the comment has a vote', (
        tester,
      ) async {
        await pump(tester, [c('a')]);
        await tester.tap(find.bySemanticsLabel('More options'));
        await tester.pumpAndSettle();
        expect(find.text('Report'), findsOneWidget);
        expect(find.text('Votes'), findsNothing);
      });

      testWidgets('long press opens it, a tap still votes', (tester) async {
        final server = await pump(tester, [
          c('a', up: 1),
        ], tokens: MemoryTokenStore.of('token'));
        final like = find.bySemanticsLabel(RegExp('^Like, '));
        await tester.tap(like);
        await tester.pumpAndSettle();
        expect(server.requests.last, startsWith('POST'));
        expect(voteTab('2'), findsNothing);

        server.override = serve({
          '1': [
            page([voter('Pixel')]),
          ],
        });
        await tester.longPress(like);
        await tester.pumpAndSettle();
        expect(voteTab('2'), findsOneWidget);
        expect(find.text('Pixel'), findsOneWidget);
      });

      testWidgets('long press does nothing without votes', (tester) async {
        await pump(tester, [c('a')]);
        await tester.longPress(find.bySemanticsLabel(RegExp('^Like, ')));
        await tester.pumpAndSettle();
        expect(voteTab('0'), findsNothing);
      });

      testWidgets('pages as it scrolls, past pages with only guests', (
        tester,
      ) async {
        final server = await pump(tester, [c('a', up: 60)]);
        server.override = serve({
          '1': [
            // Guests have no account row, so a page can come back empty.
            page(const [], next: 1),
            page([for (var i = 0; i < 30; i++) voter('A$i')], next: 2),
            page([voter('Last')]),
          ],
        });
        await openFromMenu(tester);
        expect(find.text('A0'), findsOneWidget);
        await tester.dragUntilVisible(
          find.text('Last'),
          find.byType(TabBarView),
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
        expect(find.text('Last'), findsOneWidget);
        expect(server.requests.where((r) => r.contains('/vote')), hasLength(3));
      });

      testWidgets('guests only: votes counted but nobody to list', (
        tester,
      ) async {
        final server = await pump(tester, [c('a', up: 3)]);
        server.override = serve({
          '1': [page(const [])],
        });
        await openFromMenu(tester);
        expect(voteTab('3'), findsOneWidget);
        expect(find.text('No reactions yet'), findsOneWidget);
      });

      testWidgets('retries after an error', (tester) async {
        final server = await pump(tester, [c('a', up: 1)]);
        server.override = (_) async => throw http.ClientException('offline');
        await openFromMenu(tester);
        expect(find.text("Couldn't load the votes"), findsOneWidget);
        server.override = serve({
          '1': [
            page([voter('Pixel')]),
          ],
        });
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Pixel'), findsOneWidget);
      });

      testWidgets('a failed later page keeps the list and offers a retry', (
        tester,
      ) async {
        final server = await pump(tester, [c('a', up: 2)]);
        server.override = serve({
          '1': [
            page([voter('First')], next: 1),
            page([voter('Second')]),
          ],
        });
        final answer = server.override!;
        var failing = true;
        server.override = (request) async {
          if (request.url.queryParameters['cursor'] != null && failing) {
            throw http.ClientException('offline');
          }
          return answer(request);
        };
        await openFromMenu(tester);
        expect(find.text('First'), findsOneWidget);
        expect(find.text("Couldn't load more."), findsOneWidget);
        failing = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Second'), findsOneWidget);
      });

      testWidgets(
        'a dialog on computers',
        (tester) async {
          final server = await pump(tester, [c('a', up: 1)]);
          server.override = serve({
            '1': [
              page([voter('Pixel')]),
            ],
          });
          await openFromMenu(tester);
          expect(find.byType(Dialog), findsOneWidget);
          expect(find.byType(BottomSheet), findsNothing);
          expect(find.text('Pixel'), findsOneWidget);
          await tester.tap(find.byTooltip('Close'));
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsNothing);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets('a sheet with no title or close button; the list closes it', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final comment = c('a', up: 40);
        final server = await pump(tester, [comment]);
        server.override = serve({
          '1': [
            page([for (var i = 0; i < 40; i++) voter('Person $i')]),
          ],
        });
        await openFromMenu(tester);
        expect(find.bySemanticsLabel('Votes'), findsOneWidget);
        expect(find.text('Votes'), findsNothing);
        expect(find.byType(IconButton), findsNothing);

        // Scrolls first; a drag down closes the sheet only from the top.
        await tester.drag(find.text('Person 3'), const Offset(0, -200));
        await tester.pumpAndSettle();
        await tester.drag(find.text('Person 6'), const Offset(0, 100));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        await tester.drag(find.text('Person 3'), const Offset(0, 300));
        await tester.pumpAndSettle();
        expect(
          find.byType(BottomSheet),
          findsOneWidget,
          reason: 'back at the top',
        );
        await tester.drag(find.text('Person 3'), const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        semantics.dispose();
      });

      testWidgets(
        'tabs are an icon and a count; the word is for screen readers',
        (tester) async {
          final semantics = tester.ensureSemantics();
          final comment = c('a', up: 2)..down = 1;
          final server = await pump(tester, [comment]);
          server.override = serve({
            '1': [
              page([voter('Pixel')]),
            ],
            '-1': [
              page([voter('Owl')]),
            ],
          });
          await openFromMenu(tester);
          expect(find.textContaining('Upvotes'), findsNothing);
          expect(find.textContaining('Downvotes'), findsNothing);
          expect(find.bySemanticsLabel(RegExp('Upvotes 2')), findsOneWidget);
          expect(find.bySemanticsLabel(RegExp('Downvotes 1')), findsOneWidget);
          const icons = CommentsIcons();
          final tabs = find.byType(TabBar);
          for (final (icon, count) in [
            (icons.like, '2'),
            (icons.dislike, '1'),
          ]) {
            final view = find.descendant(
              of: tabs,
              matching: find.byWidgetPredicate(
                (w) => w is CommentsIconView && w.icon == icon,
              ),
            );
            expect(view, findsOneWidget);
            expect(
              find.descendant(of: tabs, matching: find.text(count)),
              findsOneWidget,
            );
          }
          semantics.dispose();
        },
      );

      group('a voter\'s profile', () {
        Map<String, Object?> member(String name) => {
          ...voter(name),
          'uuid': 'user-$name',
        };

        http.Response profileAnswer() => json(200, {
          'success': true,
          'data': {
            'user': {
              'uuid': 'user-Person 2',
              'name': 'Person 2',
              'username': 'p2',
              'is_moderator': false,
              'comments_count': 1,
            },
            'comments': [
              {
                ...FakeComment(
                  'x',
                  'Person 2',
                  '<p>History</p>',
                  age: const Duration(hours: 2),
                ).json(now),
                'replies_count': null,
                'topic': {'identifier': 't2', 'title': 'Topic', 'url': null},
                'url': null,
              },
            ],
          },
          'meta': {'next_cursor': null, 'has_more': false},
        });

        Future<FakeServer> open(
          WidgetTester tester, {
          bool profiles = true,
          CommentsOpenCommentCallback? onOpenComment,
        }) async {
          final server = FakeServer(
            [c('a', up: 30)],
            now: now,
            profilesEnabled: profiles,
          );
          await pump(
            tester,
            const [],
            server: server,
            onOpenComment: onOpenComment,
          );
          server.override = (request) async =>
              request.url.path.contains('/users/')
              ? profileAnswer()
              : json(
                  200,
                  page([for (var i = 0; i < 30; i++) member('Person $i')]),
                );
          await openFromMenu(tester);
          return server;
        }

        testWidgets('opens on top; closing returns to the same scroll place', (
          tester,
        ) async {
          await open(tester);
          await tester.drag(find.text('Person 5'), const Offset(0, -150));
          await tester.pumpAndSettle();
          final before = tester.getTopLeft(find.text('Person 8'));

          // The empty end of the row is not the name.
          await tester.tapAt(
            Offset(370, tester.getCenter(find.text('Person 8')).dy),
          );
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);

          await tester.tap(find.text('Person 8'));
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsNWidgets(2));
          expect(find.text('Recent comments'), findsOneWidget);

          await tester.dragFrom(const Offset(195, 200), const Offset(0, 700));
          await tester.pumpAndSettle();
          expect(find.text('Recent comments'), findsNothing);
          expect(find.byType(BottomSheet), findsOneWidget);
          expect(tester.getTopLeft(find.text('Person 8')), before);
        });

        testWidgets('not tappable where the site has no profiles', (
          tester,
        ) async {
          await open(tester, profiles: false);
          await tester.tap(find.text('Person 2'));
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          expect(find.byType(InkWell).hitTestable(), isNot(findsNothing));
          expect(find.text('Recent comments'), findsNothing);
        });

        testWidgets('"View comment" closes both sheets', (tester) async {
          CommentTopicInfo? opened;
          await open(tester, onOpenComment: (topic, _) => opened = topic);
          await tester.tap(find.text('Person 2'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Open comment'));
          await tester.pumpAndSettle();
          expect(opened?.identifier, 't2');
          expect(find.byType(BottomSheet), findsNothing);
        });
      });
    });

    testWidgets('a host can replace any icon', (tester) async {
      await pump(
        tester,
        [c('a', up: 3, vote: 1)],
        style: const CommentsStyle.light(
          icons: CommentsIcons(liked: CommentsIcon.data(Icons.favorite)),
        ),
      );
      expect(find.byIcon(Icons.favorite), findsOneWidget);
    });

    testWidgets('retries after an error', (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final server = FakeServer([c('a')], now: now)
        ..override = (_) async => throw http.ClientException('offline');
      final client = server.client();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComntoComments(client: client, topic: 't', now: () => now),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Failed to load comments.'), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsOneWidget);

      server.override = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Body a'), findsOneWidget);
    });
  });
}
