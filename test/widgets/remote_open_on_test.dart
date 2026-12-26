// The list opened on a comment (initialCommentId) with a TV remote.
import 'dart:async';

import 'package:comnto/comnto.dart';
import 'package:comnto/src/state/comments_controller.dart';
import 'package:comnto/src/widgets/comment_tile.dart';
import 'package:comnto/src/widgets/comments_scope.dart';
import 'package:comnto/src/widgets/remote_comments.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/fixtures.dart';
import 'fake_server.dart';

final now = DateTime.utc(2026, 11, 6, 12);

String id(String n) => '00000000-0000-4000-8000-${n.padLeft(12, '0')}';
final a = id('a'), b = id('b'), c = id('c'), d = id('d'), e = id('e');

FakeComment comment(String id, {List<FakeComment> replies = const []}) =>
    FakeComment(
      id,
      'Name $id',
      '<p>Body $id</p>',
      age: const Duration(hours: 1),
      replies: replies,
    );

/// Twelve comments, then [a] with a reply chain five levels deep down to [e],
/// each level with a sibling.
List<FakeComment> topic() => [
  for (var i = 0; i < 12; i++) comment('c$i'),
  comment(
    a,
    replies: [
      comment('a1'),
      comment(
        b,
        replies: [
          comment(
            c,
            replies: [
              comment(d, replies: [comment(e), comment('d2')]),
              comment('c2'),
            ],
          ),
          comment('b2'),
        ],
      ),
    ],
  ),
];

void main() {
  late FocusNode host;

  Future<FakeServer> show(
    WidgetTester tester,
    String openOn, {
    bool remote = true,
    Future<void>? hold,
  }) async {
    tester.view.physicalSize = const Size(960, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer(topic(), now: now)..holdLists = hold;
    final client = server.client(tokens: MemoryTokenStore.of('token'));
    host = FocusNode(debugLabel: 'host');
    addTearDown(host.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            navigationMode: remote
                ? NavigationMode.directional
                : NavigationMode.traditional,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: TextButton(
                  focusNode: host,
                  autofocus: true,
                  onPressed: () {},
                  child: const Text('host'),
                ),
              ),
              SliverComntoComments(
                client: client,
                topic: 't',
                initialCommentId: openOn,
                now: () => now,
              ),
            ],
          ),
        ),
      ),
    );
    if (hold == null) await tester.pumpAndSettle();
    return server;
  }

  RemoteNav nav(WidgetTester tester) => CommentsScope.of(
    tester.element(find.byType(RemoteCommentCard).first),
  ).remote!;

  CommentsController controller(WidgetTester tester) => CommentsScope.of(
    tester.element(find.byType(RemoteCommentCard).first),
  ).controller;

  void expectFocusOn(WidgetTester tester, String id) {
    final node = controller(tester).findLoaded(id)!;
    expect(
      FocusManager.instance.primaryFocus,
      nav(tester).cardFocus(node),
      reason: 'focus on $id',
    );
    final card = find.ancestor(
      of: find.text('Name $id'),
      matching: find.byType(RemoteCommentCard),
    );
    final rect = tester.getRect(card.first);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(1200));
  }

  List<String> stack(WidgetTester tester) =>
      nav(tester).stack.map((n) => n.id).toList();

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('a top-level comment is listed first and focused', (
    tester,
  ) async {
    await show(tester, a);
    expect(stack(tester), isEmpty);
    expectFocusOn(tester, a);
  });

  testWidgets(
    'a direct reply opens in its comment, focused; Back to the list',
    (tester) async {
      await show(tester, b);
      expect(stack(tester), [a]);
      expectFocusOn(tester, b);
      await back(tester);
      expect(stack(tester), isEmpty);
      expectFocusOn(tester, a);
    },
  );

  testWidgets('a reply five levels down: Back steps up one level at a time', (
    tester,
  ) async {
    await show(tester, e);
    expect(stack(tester), [a, b, c, d]);
    expectFocusOn(tester, e);
    // The reply first, then its siblings, loaded as its view opens.
    expect(
      tester.getTopLeft(find.text('Name $e')).dy,
      lessThan(tester.getTopLeft(find.text('Name d2')).dy),
    );
    for (final (open, focused, sibling) in [
      ([a, b, c], d, 'c2'),
      ([a, b], c, 'b2'),
      ([a], b, 'a1'),
      (<String>[], a, null),
    ]) {
      await back(tester);
      expect(stack(tester), open);
      expectFocusOn(tester, focused);
      if (sibling != null) {
        expect(
          tester.getTopLeft(find.text('Name $focused')).dy,
          lessThan(tester.getTopLeft(find.text('Name $sibling')).dy),
        );
      }
    }
  });

  testWidgets('the opened view has a title, and replies are not indented', (
    tester,
  ) async {
    await show(tester, e);
    // [d] is open, a reply to [c].
    expect(find.text('Reply to Name $c'), findsOneWidget);
    final avatars = find.byType(CommentAvatar);
    final opened = tester.getTopLeft(avatars.at(0)).dx;
    final reply = tester.getTopLeft(avatars.at(1)).dx;
    expect(reply, opened);
    // The body starts under the avatar, not beside it.
    expect(
      tester.getTopLeft(find.text('Body $e')).dx,
      lessThanOrEqualTo(reply + 1),
    );
    for (var i = 0; i < 3; i++) {
      await back(tester);
    }
    expect(stack(tester), [a]);
    expect(find.text('Replies'), findsOneWidget);
  });

  testWidgets('arrows while the page loads leave the focus with the host', (
    tester,
  ) async {
    final gate = Completer<void>();
    await show(tester, e, hold: gate.future);
    await tester.pump(const Duration(milliseconds: 100));
    expect(FocusManager.instance.primaryFocus, host);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final whileLoading = FocusManager.instance.primaryFocus;
    expect(
      whileLoading == host || whileLoading?.debugLabel != 'comment card',
      isTrue,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(stack(tester), [a, b, c, d]);
    expectFocusOn(tester, e);
  });

  testWidgets('a comment that is not there: the list as usual', (tester) async {
    await show(tester, id('ff'));
    expect(stack(tester), isEmpty);
    expect(FocusManager.instance.primaryFocus, host);
    expect(
      tester.getTopLeft(find.text('Name c0')).dy,
      lessThan(tester.getTopLeft(find.text('Name c1')).dy),
    );
  });

  testWidgets('without a remote nothing opens and the focus stays put', (
    tester,
  ) async {
    await show(tester, e, remote: false);
    expect(find.byType(RemoteCommentCard), findsNothing);
    expect(FocusManager.instance.primaryFocus, host);
  });
}
