// The composer inside the comment list: collapsed row, posting, replies, the
// sign-in states, errors and the pinned position.
import 'package:comnto/src/auth/callbacks.dart';
import 'package:comnto/src/data/client.dart';
import 'package:comnto/src/data/errors.dart';
import 'package:comnto/src/data/models.dart';
import 'package:comnto/src/editor/composer.dart';
import 'package:comnto/src/editor/mention_picker.dart';
import 'package:comnto/src/editor/toolbar.dart';
import 'package:comnto/src/rendering/comment_body.dart'
    show CommentTextDirection;
import 'package:comnto/src/state/comments_controller.dart';
import 'package:comnto/src/state/composer_controller.dart';
import 'package:comnto/src/theming/icons.dart';
import 'package:comnto/src/widgets/comment_tile.dart' show PersonAvatar;
import 'package:comnto/src/widgets/comments_style.dart';
import 'package:comnto/src/widgets/comments_view.dart';
import 'package:comnto/src/widgets/list_composer.dart';
import 'package:comnto/src/widgets/list_parts.dart'
    show CommentsHeader, CommentsMessage;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show Attribute, QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import '../data/fixtures.dart';
import 'fake_server.dart';

final now = DateTime.utc(2026, 11, 6, 12);

FakeComment c(String id, {List<FakeComment>? replies, int? repliesCount}) =>
    FakeComment(
      id,
      'Name $id',
      '<p>Body $id</p>',
      age: const Duration(hours: 1),
      replies: replies,
      repliesCount: repliesCount,
    );

void main() {
  group('editor tools', () {
    Future<void> show(
      WidgetTester tester, {
      List<String> site = const [],
      Set<EditorTool> host = const {},
    }) async {
      tester.view.physicalSize = const Size(600, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final server = FakeServer([c('a')], now: now, disabledTools: site);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ComntoComments(
              client: server.client(tokens: MemoryTokenStore.of('token')),
              topic: 't',
              disabledEditorTools: host,
              now: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('composer-collapsed')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('composer-formatting-toggle')),
      );
      await tester.pumpAndSettle();
    }

    Finder tool(ComposerTool t) => find.byKey(ValueKey(t));

    testWidgets('the site and the host both hide; neither brings one back', (
      tester,
    ) async {
      await show(
        tester,
        site: const ['bold', 'spoiler'],
        host: const {EditorTool.italic},
      );
      expect(tool(ComposerTool.bold), findsNothing);
      expect(tool(ComposerTool.spoiler), findsNothing);
      expect(tool(ComposerTool.italic), findsNothing);
      expect(tool(ComposerTool.underline), findsOneWidget);
    });

    testWidgets('an empty host set leaves the dashboard\'s choice alone', (
      tester,
    ) async {
      await show(tester, site: const ['bold']);
      expect(tool(ComposerTool.bold), findsNothing);
      expect(tool(ComposerTool.italic), findsOneWidget);
    });

    testWidgets('a host-disabled tool cannot be applied another way', (
      tester,
    ) async {
      await show(tester, host: const {EditorTool.bold});
      final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      final controller = editor.controller;
      controller.replaceText(
        0,
        0,
        'text',
        const TextSelection(baseOffset: 0, extentOffset: 4),
      );
      controller.formatSelection(Attribute.bold);
      expect(controller.document.toDelta().first.attributes, isNull);
    });

    testWidgets('the host can hide images too', (tester) async {
      final server = FakeServer([c('a')], now: now);
      final client = server.client(tokens: MemoryTokenStore.of('token'));
      final controller = CommentsController(client: client, topic: 't');
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.topDraft.imagesOffered, isTrue);
      controller.topDraft.allowImages = false;
      expect(controller.topDraft.imagesOffered, isFalse);
    });
  });

  test(
    'a tool turned off with a draft under way loses its marks, not its text',
    () {
      final server = FakeServer([c('a')], now: now);
      final draft = ComposerController(client: server.client(), topic: 't');
      addTearDown(draft.dispose);
      draft.editor.replaceText(
        0,
        0,
        'Hello',
        const TextSelection(baseOffset: 0, extentOffset: 5),
      );
      draft.editor.formatSelection(Attribute.bold);
      draft.editor.formatSelection(Attribute.italic);
      expect(draft.body.html, '<p><strong><em>Hello</em></strong></p>');

      draft.hostDisabledTools = const {EditorTool.bold};
      expect(draft.body.html, '<p><em>Hello</em></p>');
    },
  );

  Future<(FakeServer, ComntoClient, CommentsController)> pump(
    WidgetTester tester,
    List<FakeComment> roots, {
    bool signedIn = true,
    bool guestComments = false,
    bool ssoOnly = false,
    CommentsComposerPosition position = CommentsComposerPosition.above,
    PinnedComposerOpens opens = PinnedComposerOpens.inPlace,
    CommentsSignInRequestedCallback? onSignInRequested,
    CommentsStyle? style,
    CommentTextDirection direction = CommentTextDirection.auto,
    double height = 800,
    double width = 390,
    String defaultSorting = 'popular',
    int? maxMentions,
    List<Map<String, Object?>> topicUsers = const [],
    int? topicUsersError,
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server =
        FakeServer(
            roots,
            now: now,
            guestComments: guestComments,
            ssoOnly: ssoOnly,
            defaultSorting: defaultSorting,
            maxMentions: maxMentions,
          )
          ..topicUsers = topicUsers
          ..topicUsersError = topicUsersError;
    final client = server.client(
      tokens: signedIn ? MemoryTokenStore.of('token') : null,
    );
    final controller = CommentsController(client: client, topic: 't');
    addTearDown(controller.dispose);
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        // Above the navigator, so sheets take the direction too.
        builder: (context, child) =>
            Directionality(textDirection: textDirection, child: child!),
        home: Scaffold(
          body: ComntoComments(
            client: client,
            topic: 't',
            controller: controller,
            composerPosition: position,
            pinnedComposerOpens: opens,
            onSignInRequested: onSignInRequested,
            style: style,
            direction: direction,
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (server, client, controller);
  }

  Finder collapsed() => find.byKey(const ValueKey('composer-collapsed'));
  Finder send() => find.byKey(const ValueKey('composer-send'));

  void write(CommentsController controller, String text, {CommentNode? node}) {
    final draft = node == null
        ? controller.topDraft
        : controller.replyDraft(node);
    final at = draft.editor.document.length - 1;
    draft.editor.replaceText(
      at,
      0,
      text,
      TextSelection.collapsed(offset: at + text.length),
    );
  }

  Future<void> tapSend(WidgetTester tester) async {
    await tester.pump();
    await tester.tap(send());
    await tester.pumpAndSettle();
  }

  group('above the list', () {
    testWidgets(
      'with a mouse: collapsed until tapped; a click outside collapses it, '
      'showing the draft\'s last line',
      (tester) async {
        final (_, _, controller) = await pump(tester, [c('a')]);
        expect(collapsed(), findsOneWidget);
        expect(find.byType(QuillEditor), findsNothing);
        // Above the first comment.
        expect(
          tester.getTopLeft(collapsed()).dy,
          lessThan(tester.getTopLeft(find.text('Name a')).dy),
        );

        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsOneWidget);
        // No "Commenting as", no Cancel.
        expect(find.textContaining('Commenting as'), findsNothing);
        expect(find.text('Cancel'), findsNothing);

        write(controller, 'A draft\nits last line');
        await tester.pump();
        await tester.tapAt(tester.getCenter(find.text('Name a')));
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsNothing);
        expect(find.text('its last line'), findsOneWidget);
        expect(controller.topDraft.body.isEmpty, isFalse);

        await tester.tap(find.text('its last line'));
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsOneWidget);
        expect(
          controller.topDraft.body.html,
          '<p>A draft</p><p>its last line</p>',
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    for (final dir in TextDirection.values) {
      testWidgets(
        'layout (${dir.name}): one 44 line, avatar on it, tools from its edge',
        (tester) async {
          final (_, _, controller) = await pump(tester, [
            c('a'),
          ], textDirection: dir);
          await tester.tap(collapsed());
          await tester.pumpAndSettle();
          final composer = find.byType(CommentComposer);
          final field = tester.getRect(find.byType(QuillEditor));
          expect(field.height, 44);

          // The avatar, 32, centred on the first line.
          final avatar = tester.getRect(
            find.descendant(of: composer, matching: find.byType(PersonAvatar)),
          );
          expect(avatar.width, 32);
          expect(avatar.center.dy, field.top + 22);

          // The first tool's icon starts where the field does; its button
          // starts 8 below the field.
          final imageButton = find.byKey(const ValueKey(ComposerTool.image));
          final icon = tester.getRect(
            find.descendant(
              of: imageButton,
              matching: find.byType(CommentsIconView),
            ),
          );
          expect(icon.width, 22);
          if (dir == TextDirection.ltr) {
            expect(icon.left, field.left);
          } else {
            expect(icon.right, field.right);
          }
          expect(tester.getRect(imageButton).top, field.bottom + 8);
          expect(tester.getSize(imageButton), const Size.square(44));

          final pill = tester.widget<IconButton>(send());
          expect(pill.style!.fixedSize!.resolve({}), const Size.square(36));
          expect(pill.iconSize, 18);

          // It grows with its lines (in the reading direction: see the
          // line height test for mixed ones).
          write(
            controller,
            dir == TextDirection.ltr ? 'one\ntwo\nthree' : 'واحد\nاثنان\nثلاثة',
          );
          await tester.pumpAndSettle();
          expect(tester.getRect(find.byType(QuillEditor)).height, 44 + 2 * 22);
        },
        variant: const TargetPlatformVariant({
          TargetPlatform.macOS,
          TargetPlatform.android,
        }),
      );
    }

    testWidgets('Send is a muted pill until there is something to send', (
      tester,
    ) async {
      final (_, _, controller) = await pump(tester, [c('a')]);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      final style = const CommentsStyle.light().composerStyle();
      Color? fill() => tester
          .widget<Material>(
            find.descendant(of: send(), matching: find.byType(Material)),
          )
          .color;

      // Empty: it looks and reads as disabled, but a tap still explains.
      expect(tester.widget<IconButton>(send()).onPressed, isNotNull);
      expect(fill(), style.sendDisabledColor);
      expect(
        tester.getSemantics(send()),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(send()));
      addTearDown(mouse.removePointer);
      await tester.pump();
      SystemMouseCursor cursor() =>
          RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1)!
              as SystemMouseCursor;
      expect(cursor(), SystemMouseCursors.forbidden);
      // A 36 pill in a 44 tap target.
      expect(tester.getSize(send()), const Size.square(36));
      final target = find
          .ancestor(of: send(), matching: find.byType(GestureDetector))
          .first;
      expect(tester.getSize(target), const Size.square(44));

      write(controller, 'Hi');
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(send()).onPressed, isNotNull);
      // The mouse is still over it.
      expect(fill(), style.sendHoverColor);
      expect(
        tester.getSemantics(send()),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: true),
      );
      // Flutter's own: a hand on the web, the arrow on native desktops.
      expect(cursor(), isNot(SystemMouseCursors.forbidden));
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(fill(), style.sendColor);
      // A tap beside the pill, inside the target, posts.
      await tester.tapAt(tester.getRect(target).topLeft + const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(controller.total, 2);
    });

    testWidgets('a post joins the list without a reload, and the count moves', (
      tester,
    ) async {
      final (server, _, controller) = await pump(tester, [c('a')]);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, 'Fresh');
      final lists = server.listBearers.length;

      await tapSend(tester);

      expect(server.posts.single['body'], '<p>Fresh</p>');
      expect(server.posts.single.containsKey('parent_uuid'), isFalse);
      expect(controller.roots.first.id, 'new1');
      expect(controller.total, 2);
      expect(find.text('Fresh'), findsOneWidget);
      expect(server.listBearers.length, lists);
      expect(collapsed(), findsOneWidget);
      expect(controller.topDraft.body.isEmpty, isTrue);
    });

    testWidgets('reading oldest first, a post goes last', (tester) async {
      final (_, _, controller) = await pump(tester, [
        c('a'),
        c('b'),
      ], defaultSorting: 'oldest');
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, 'Fresh');
      await tapSend(tester);
      expect(controller.roots.map((n) => n.id), ['a', 'b', 'new1']);
    });

    testWidgets(
      'reading oldest first with pages still to come, a post goes first and '
      'shows once when its page loads',
      (tester) async {
        final (server, _, controller) = await pump(tester, [
          for (var i = 0; i < 22; i++) c('r$i'),
        ], defaultSorting: 'oldest');
        expect(controller.hasMore, isTrue);
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        write(controller, 'Fresh');
        await tapSend(tester);
        expect(controller.roots.first.id, 'new1');

        // Oldest first, the server has it last.
        server.roots.add(server.roots.removeAt(0));
        await controller.loadMore();
        final ids = controller.roots.map((n) => n.id).toList();
        expect(ids.where((id) => id == 'new1'), hasLength(1));
        expect(ids.last, 'r21');
      },
    );

    testWidgets('a post held for moderation shows as pending', (tester) async {
      final (server, _, controller) = await pump(tester, [c('a')]);
      server.createdStatus = 'pending';
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, 'Fresh');
      await tapSend(tester);
      expect(find.text('Pending moderation'), findsOneWidget);
      // The header counts approved comments only.
      expect(controller.total, 1);
    });

    testWidgets('the draft outlives a change of order', (tester) async {
      final (_, _, controller) = await pump(tester, [c('a')]);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, 'Keep me');
      await controller.setSort(CommentSort.latest);
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsOneWidget);
      expect(controller.topDraft.body.html, '<p>Keep me</p>');
    });
  });

  group('errors', () {
    testWidgets('a refused post keeps the draft and says why, by its code', (
      tester,
    ) async {
      final (server, _, controller) = await pump(tester, [c('a')]);
      server.postError = (429, 'comment_throttled');
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, 'Too soon');
      await tapSend(tester);
      expect(controller.topDraft.error?.code, ComntoErrorCode.rateLimited);
      expect(
        find.textContaining(RegExp('moment|Try again|wait')),
        findsOneWidget,
      );
      expect(controller.topDraft.body.html, '<p>Too soon</p>');
      expect(controller.roots.map((n) => n.id), ['a']);
    });

    testWidgets(
      'a closed topic replaces the composer and removes Reply',
      (tester) async {
        final (server, _, controller) = await pump(tester, [c('a')]);
        server.postError = (403, 'topic_closed');
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        write(controller, 'Late');
        await tapSend(tester);
        expect(controller.topicClosed, isTrue);
        expect(find.byType(QuillEditor), findsNothing);
        expect(collapsed(), findsNothing);
        expect(find.text('Reply'), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });

  group('replies', () {
    testWidgets(
      'with a mouse: open under the comment, go where the server puts them',
      (tester) async {
        final (server, _, controller) = await pump(tester, [
          c('a', replies: [c('b')]),
        ]);
        await tester.tap(find.text('View 1 reply'));
        await tester.pumpAndSettle();
        final a = controller.roots.single;
        final b = a.replies.single;
        // The server attaches a reply to b under a, as at the deepest level.
        server.reparent['b'] = 'a';

        await tester.tap(find.text('Reply').last);
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsOneWidget);
        expect(find.text('Write a reply…'), findsOneWidget);
        // Below the comment answered.
        expect(
          tester.getTopLeft(find.byType(QuillEditor)).dy,
          greaterThan(tester.getTopLeft(find.text('Name b')).dy),
        );

        write(controller, 'An answer', node: b);
        await tapSend(tester);

        expect(server.posts.single['parent_uuid'], 'b');
        expect(a.replies.map((n) => n.id), ['new1', 'b']);
        expect(a.repliesCount, 2);
        expect(b.replies, isEmpty);
        expect(find.byType(QuillEditor), findsNothing);
        expect(controller.replyTarget.value, isNull);
        expect(find.text('An answer'), findsOneWidget);
        // A reply moves the header's count only when the topic's counters say
        // replies are counted; these don't.
        expect(controller.total, 1);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('on a closed thread it opens, and offers the rest', (
      tester,
    ) async {
      final (server, _, controller) = await pump(tester, [
        c('a', replies: [c('b'), c('d')]),
      ]);
      final a = controller.roots.single;
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      write(controller, 'First', node: a);
      await tapSend(tester);

      expect(a.expanded, isTrue);
      expect(a.replies.map((n) => n.id), ['new1']);
      expect(a.repliesCount, 3);
      expect(find.text('View 2 more replies'), findsOneWidget);

      await tester.tap(find.text('View 2 more replies'));
      await tester.pumpAndSettle();
      // The fetched page holds the new one too; it shows once.
      expect(a.replies.map((n) => n.id), ['new1', 'b', 'd']);
      expect(server.posts, hasLength(1));
    });

    testWidgets(
      'with a mouse: a click outside collapses it, or closes it if empty; '
      'another Reply keeps the draft for later',
      (tester) async {
        final (_, _, controller) = await pump(tester, [c('a'), c('b')]);
        final a = controller.roots.first;
        await tester.tap(find.text('Reply').first);
        await tester.pumpAndSettle();
        write(controller, 'For a', node: a);

        await tester.tap(find.text('Reply').last);
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsOneWidget);
        expect(controller.replyTarget.value?.id, 'b');

        await tester.tap(find.text('Reply').first);
        await tester.pumpAndSettle();
        expect(controller.replyDraft(a).body.html, '<p>For a</p>');

        // Left with a draft: one row with its last line, under the comment.
        await tester.tapAt(tester.getCenter(find.text('Name b')));
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsNothing);
        expect(controller.replyTarget.value, a);
        expect(find.text('For a'), findsOneWidget);
        // Reply again opens it.
        await tester.tap(find.text('Reply').first);
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsOneWidget);
        expect(controller.replyDraft(a).body.html, '<p>For a</p>');

        // Left empty, it goes.
        final b = controller.roots.last;
        await tester.tap(find.text('Reply').last);
        await tester.pumpAndSettle();
        expect(controller.replyTarget.value, b);
        await tester.tapAt(tester.getCenter(find.text('Name a')));
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsNothing);
        expect(controller.replyTarget.value, isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });

  group('in a sheet (touch and narrow screens)', () {
    Finder sheet() => find.byType(ComposerSheet);

    testWidgets(
      'one sheet; closing keeps the draft and the list where it was',
      (tester) async {
        final (_, _, controller) = await pump(tester, [
          for (var n = 0; n < 12; n++) c('c$n'),
        ], height: 500);
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        expect(sheet(), findsOneWidget);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byType(QuillEditor), findsOneWidget);
        expect(find.text('Cancel'), findsNothing);
        // Not open in the list as well.
        expect(controller.topComposerOpen.value, isFalse);
        write(controller, 'Half a thought');
        await tester.pump();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(sheet(), findsNothing);

        // A Reply from the middle of the list leaves it where it was.
        await tester.drag(find.text('Name c1'), const Offset(0, -300));
        await tester.pumpAndSettle();
        final scroll = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        final before = scroll.pixels;
        expect(before, greaterThan(0));
        await tester.tap(find.text('Reply').at(2));
        await tester.pumpAndSettle();
        expect(sheet(), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(sheet(), findsNothing);
        expect(scroll.pixels, before);

        await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
        await tester.pumpAndSettle();
        // Closed, it shows the draft.
        expect(collapsed(), findsNothing);
        await tester.tap(find.text('Half a thought'));
        await tester.pumpAndSettle();
        expect(controller.topDraft.body.html, '<p>Half a thought</p>');
        expect(
          tester.widget<QuillEditor>(find.byType(QuillEditor)).controller,
          same(controller.topDraft.editor),
        );
      },
    );

    testWidgets('Reply says whom it answers; the ✕ makes it a comment', (
      tester,
    ) async {
      final (server, _, controller) = await pump(tester, [c('a'), c('b')]);
      final a = controller.roots.first;
      await tester.tap(find.text('Reply').first);
      await tester.pumpAndSettle();
      expect(sheet(), findsOneWidget);
      expect(
        find.descendant(
          of: sheet(),
          matching: find.text('Replying to \u2068Name a\u2069'),
        ),
        findsOneWidget,
      );
      // Under the comment, nothing opened.
      expect(controller.replyTarget.value, isNull);
      write(controller, 'For a', node: a);
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('composer-reply-clear')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Replying to'), findsNothing);
      expect(
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller,
        same(controller.topDraft.editor),
      );
      write(controller, 'For everyone');
      await tapSend(tester);
      expect(server.posts.single.containsKey('parent_uuid'), isFalse);
      expect(sheet(), findsNothing);
      // The reply's draft waits for the next Reply on a.
      expect(controller.replyDraft(a).body.html, '<p>For a</p>');
    });

    testWidgets('a reply posted from the sheet joins its thread', (
      tester,
    ) async {
      final (server, _, controller) = await pump(tester, [c('a')]);
      final a = controller.roots.single;
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      write(controller, 'An answer', node: a);
      await tapSend(tester);
      expect(server.posts.single['parent_uuid'], 'a');
      expect(sheet(), findsNothing);
      expect(a.replies.map((n) => n.id), ['new1']);
      expect(find.text('An answer'), findsOneWidget);
    });
  });

  group('one composer at a time, with a mouse', () {
    testWidgets(
      'a reply closes the one above, and back; drafts stay',
      (tester) async {
        final (_, _, controller) = await pump(tester, [c('a')]);
        final a = controller.roots.single;
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        write(controller, 'Top draft');
        await tester.tap(find.text('Reply'));
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsOneWidget);
        expect(controller.topComposerOpen.value, isFalse);
        expect(controller.replyTarget.value, a);
        write(controller, 'Reply draft', node: a);

        // The one above shows its draft.
        await tester.tap(find.text('Top draft'));
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsOneWidget);
        expect(controller.replyTarget.value, isNull);
        expect(controller.topDraft.body.html, '<p>Top draft</p>');
        expect(controller.replyDraft(a).body.html, '<p>Reply draft</p>');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });

  group('mentions', () {
    const users = [
      {
        'uuid': 'u-remy',
        'name': 'Remy',
        'username': 'remy_k',
        'avatar_small_url': 'https://img.example/remy.png',
      },
      {'uuid': 'u-rene', 'name': 'Rene'},
      {'uuid': 'u-sam', 'name': 'Sam', 'username': 'big_sam'},
    ];
    Finder mentionList() => find.byKey(const ValueKey('mention-list'));
    Finder row(String id) => find.byKey(ValueKey('mention-$id'));
    int usersRequests(FakeServer server) =>
        server.requests.where((r) => r.contains('/topics/t/users')).length;
    String span(String label, [String? id]) =>
        '<span data-type="mention"${id == null ? '' : ' data-id="$id"'} '
        'data-label="$label">@$label</span>';

    testWidgets(
      'typing @ lists the topic\'s users above the field; a pick is sent '
      'as the web editor sends it',
      (tester) async {
        final (server, _, controller) = await pump(
          tester,
          [c('a')],
          maxMentions: 5,
          topicUsers: users,
        );
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        // Loaded when the composer takes focus, before any `@`.
        expect(usersRequests(server), 1);
        // The user's own: after the list's avatars, which sit above its row.
        final avatar = find
            .descendant(
              of: find.byType(ComposerSheet),
              matching: find.byType(PersonAvatar),
            )
            .last;
        double avatarToEditor() =>
            tester.getCenter(avatar).dy -
            tester.getTopLeft(find.byType(QuillEditor)).dy;
        final besideEditor = avatarToEditor();

        write(controller, 'Hi @re');
        await tester.pumpAndSettle();
        expect(mentionList(), findsOneWidget);
        expect(row('u-remy'), findsOneWidget);
        expect(row('u-rene'), findsOneWidget);
        expect(row('u-sam'), findsNothing);
        // In the sheet, above the whole row: the avatar stays beside the
        // editor.
        expect(
          tester.getBottomLeft(mentionList()).dy,
          lessThanOrEqualTo(tester.getTopLeft(avatar).dy),
        );
        expect(avatarToEditor(), besideEditor);
        // Each row: the user's small avatar (32), else the person icon, then
        // the name over the @username; 56 high.
        PersonAvatar avatarIn(String id) => tester.widget<PersonAvatar>(
          find.descendant(of: row(id), matching: find.byType(PersonAvatar)),
        );
        expect(avatarIn('u-remy').url, 'https://img.example/remy.png');
        expect(avatarIn('u-remy').size, 32);
        expect(avatarIn('u-rene').url, isNull);
        expect(tester.getSize(row('u-remy')).height, 56);
        Text usernameIn(String id) => tester.widget<Text>(
          find.descendant(
            of: row(id),
            matching: find.byKey(const ValueKey('mention-username')),
          ),
        );
        // Isolated left to right.
        expect(usernameIn('u-remy').data, '\u2066@remy_k\u2069');
        expect(usernameIn('u-remy').style!.fontSize, 13);
        expect(
          find.descendant(
            of: row('u-rene'),
            matching: find.byKey(const ValueKey('mention-username')),
          ),
          findsNothing,
        );

        // The authors on screen are offered too.
        write(controller, ' @na');
        await tester.pumpAndSettle();
        expect(row('user-Name a'), findsOneWidget);
        await tester.tap(row('user-Name a'));
        await tester.pumpAndSettle();
        expect(mentionList(), findsNothing);
        write(controller, 'thanks');
        await tapSend(tester);
        expect(
          server.posts.single['body'],
          '<p>Hi @re ${span('Name a', 'user-Name a')} thanks</p>',
        );
        expect(usersRequests(server), 1);
      },
    );

    testWidgets('a username matches too, from its start, in any case', (
      tester,
    ) async {
      final (_, _, controller) = await pump(
        tester,
        [c('a')],
        maxMentions: 5,
        topicUsers: users,
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, '@BIG');
      await tester.pumpAndSettle();
      expect(row('u-sam'), findsOneWidget);
      expect(row('u-remy'), findsNothing);
      // Not from the middle.
      write(controller, ' @sam_');
      await tester.pumpAndSettle();
      expect(mentionList(), findsNothing);
    });

    List<Map<String, Object?>> many(int n) => [
      for (var i = 0; i < n; i++)
        {
          'uuid': 'u$i',
          'name': 'User $i',
          'avatar_small_url': 'https://img.example/u$i.png',
        },
    ];

    // Built at all, in view or not (a finder skips offstage widgets, which
    // is what rows built ahead of the viewport are).
    Set<String> avatarUrls(WidgetTester tester) => {
      for (final image in tester.widgetList<Image>(
        find.descendant(
          of: mentionList(),
          matching: find.byType(Image, skipOffstage: false),
          skipOffstage: false,
        ),
      ))
        (image.image as NetworkImage).url,
    };

    testWidgets('every match, four and a half rows at a time, only the rows '
        'in view built, so only their avatars load', (tester) async {
      final (_, _, controller) = await pump(
        tester,
        [c('a')],
        maxMentions: 5,
        topicUsers: many(30),
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, '@');
      await tester.pumpAndSettle();

      expect(tester.getSize(mentionList()).height, 4.5 * 56);
      // Above the field, not over it.
      expect(
        tester.getBottomLeft(mentionList()).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(QuillEditor)).dy),
      );
      // Five rows in view (the fifth by half); nothing past them is built.
      Finder built(String id) =>
          find.byKey(ValueKey('mention-$id'), skipOffstage: false);
      expect(built('u4'), findsOneWidget);
      expect(built('u5'), findsNothing);
      expect(avatarUrls(tester), {
        for (var i = 0; i < 5; i++) 'https://img.example/u$i.png',
      });

      // The rest is there, built when scrolled to.
      await tester.drag(mentionList(), const Offset(0, -56.0 * 25));
      await tester.pumpAndSettle();
      expect(row('u29'), findsOneWidget);
      expect(built('u0'), findsNothing);
      expect(avatarUrls(tester), isNot(contains('https://img.example/u0.png')));
      expect(avatarUrls(tester), contains('https://img.example/u29.png'));
    });

    testWidgets('only members are offered: guests on screen never are', (
      tester,
    ) async {
      final (_, _, controller) = await pump(tester, [
        c('a'),
        FakeComment(
          'g',
          'Visitor',
          '<p>Hi</p>',
          age: Duration.zero,
          guest: true,
        ),
        FakeComment(
          'v',
          'Vera',
          '<p>Hello</p>',
          age: Duration.zero,
          authorId: 'u-vera',
        ),
      ], maxMentions: 5);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, '@');
      await tester.pumpAndSettle();
      expect(row('user-Name a'), findsOneWidget);
      expect(row('u-vera'), findsOneWidget);
      expect(
        find.descendant(of: mentionList(), matching: find.byType(InkWell)),
        findsNWidgets(2),
      );
      write(controller, 'Vi');
      await tester.pumpAndSettle();
      expect(mentionList(), findsNothing);
    });

    testWidgets(
      'with a mouse: a dropdown at the caret, keys pick',
      (tester) async {
        final (server, _, controller) = await pump(
          tester,
          [c('a')],
          maxMentions: 5,
          topicUsers: users,
        );
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        write(controller, '@');
        await tester.pumpAndSettle();
        expect(find.byType(MentionDropdown), findsOneWidget);
        // Under the line typed, not above the field.
        expect(
          tester.getTopLeft(find.byType(MentionDropdown)).dy,
          greaterThan(tester.getTopLeft(find.byType(QuillEditor)).dy),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.byType(MentionDropdown), findsNothing);
        expect(
          controller.topDraft.body.html,
          '<p>${span('Rene', 'u-rene')} </p>',
        );

        write(controller, '@s');
        await tester.pumpAndSettle();
        expect(row('u-sam'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(MentionDropdown), findsNothing);
        // Escape closed the list only.
        expect(find.byType(QuillEditor), findsOneWidget);
        expect(server.posts, isEmpty);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('the dropdown shows six rows; Up and Down keep the '
        'highlighted one in view', (tester) async {
      final (_, _, controller) = await pump(
        tester,
        [c('a')],
        maxMentions: 5,
        topicUsers: many(20),
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, '@');
      await tester.pumpAndSettle();
      expect(tester.getSize(mentionList()).height, 6 * 56);
      expect(row('u6'), findsNothing);

      void expectInView(String id) {
        final list = tester.getRect(mentionList());
        final r = tester.getRect(row(id));
        expect(r.top, greaterThanOrEqualTo(list.top));
        expect(r.bottom, lessThanOrEqualTo(list.bottom));
      }

      for (var i = 0; i < 9; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expectInView('u9');
      expect(row('u0'), findsNothing);
      // Up past the top wraps to the last, and back to the first.
      for (var i = 0; i < 10; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
      }
      expectInView('u19');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expectInView('u0');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(controller.topDraft.body.html, '<p>${span('User 0', 'u0')} </p>');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    // A press outside the editor makes quill drop its focus (a mouse on
    // every platform; any pointer on a computer), which used to close the
    // list before the click landed.
    for (final (platform, kind) in [
      (TargetPlatform.macOS, PointerDeviceKind.mouse),
      (TargetPlatform.macOS, PointerDeviceKind.touch),
      (TargetPlatform.android, PointerDeviceKind.touch),
      (TargetPlatform.android, PointerDeviceKind.mouse),
    ]) {
      testWidgets(
        'a ${kind.name} on a row inserts it, keeping the editor focused '
        '(${platform.name})',
        (tester) async {
          final (_, _, controller) = await pump(
            tester,
            [c('a')],
            maxMentions: 5,
            topicUsers: users,
          );
          await tester.tap(collapsed());
          await tester.pumpAndSettle();
          write(controller, 'Hi @re');
          await tester.pumpAndSettle();
          expect(row('u-rene'), findsOneWidget);

          // A frame between press and release, as in a browser.
          final press = await tester.startGesture(
            tester.getCenter(row('u-rene')),
            kind: kind,
          );
          await tester.pump();
          await press.up();
          await tester.pumpAndSettle();
          expect(
            controller.topDraft.body.html,
            '<p>Hi ${span('Rene', 'u-rene')} </p>',
          );
          expect(row('u-rene'), findsNothing);
          // Still in the editor: typing goes on after the mention.
          var inEditor = false;
          FocusManager.instance.primaryFocus?.context?.visitAncestorElements((
            e,
          ) {
            inEditor = e.widget is QuillEditor;
            return !inEditor;
          });
          expect(inEditor, isTrue);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    testWidgets('Reply starts with a mention of the author; a guest by name', (
      tester,
    ) async {
      final (server, _, controller) = await pump(tester, [
        c('a'),
        FakeComment(
          'g',
          'Visitor',
          '<p>Hi</p>',
          age: Duration.zero,
          guest: true,
        ),
      ], maxMentions: 5);
      final a = controller.roots.first;
      final g = controller.roots.last;
      await tester.tap(find.text('Reply').first);
      await tester.pumpAndSettle();
      expect(
        controller.replyDraft(a).body.html,
        '<p>${span('Name a', 'user-Name a')} </p>',
      );
      // Untouched, it is still nothing worth keeping.
      expect(controller.replyDraft(a).isBlank, isTrue);
      write(controller, 'Agreed', node: a);
      await tapSend(tester);
      expect(
        server.posts.single['body'],
        '<p>${span('Name a', 'user-Name a')} Agreed</p>',
      );

      await tester.tap(find.text('Reply').last);
      await tester.pumpAndSettle();
      expect(controller.replyDraft(g).body.html, '<p>${span('Visitor')} </p>');
    });

    testWidgets(
      'a reply holding only its mention looks disabled; a tap sends nothing '
      'and asks for a comment until something is written',
      (tester) async {
        const message = 'Please enter a comment.';
        final style = const CommentsStyle.light().composerStyle();
        final (server, _, controller) = await pump(tester, [
          c('a'),
        ], maxMentions: 5);
        final a = controller.roots.single;
        await tester.tap(find.text('Reply'));
        await tester.pumpAndSettle();
        Color? fill() => tester
            .widget<Material>(
              find.descendant(of: send(), matching: find.byType(Material)),
            )
            .color;

        expect(controller.replyDraft(a).body.html, contains('data-type'));
        expect(fill(), style.sendDisabledColor);
        expect(
          tester.getSemantics(send()),
          isSemantics(isEnabled: false, hasTapAction: true),
        );

        await tapSend(tester);
        expect(server.posts, isEmpty);
        expect(find.text(message), findsOneWidget);
        expect(
          tester.getSemantics(find.text(message)),
          isSemantics(isLiveRegion: true),
        );

        // Spaces are not a comment yet.
        write(controller, '   ', node: a);
        await tester.pump();
        expect(find.text(message), findsOneWidget);
        expect(fill(), style.sendDisabledColor);

        write(controller, 'Agreed', node: a);
        await tester.pump();
        expect(find.text(message), findsNothing);
        expect(fill(), style.sendColor);
        await tapSend(tester);
        expect(server.posts, hasLength(1));
        expect(server.posts.single['body'], contains('Agreed'));
      },
    );

    testWidgets('a site with mentions off has no picker and no prefill', (
      tester,
    ) async {
      final (server, _, controller) = await pump(
        tester,
        [c('a')],
        maxMentions: 0,
        topicUsers: users,
      );
      final a = controller.roots.single;
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      expect(controller.replyDraft(a).body.isEmpty, isTrue);
      write(controller, '@re', node: a);
      await tester.pumpAndSettle();
      expect(mentionList(), findsNothing);
      expect(find.byKey(const ValueKey(ComposerTool.mention)), findsNothing);
      expect(usersRequests(server), 0);
    });

    testWidgets('the @ button types @ (after a space if needed) and opens the '
        'picker as a typed @ does', (tester) async {
      final (server, _, controller) = await pump(
        tester,
        [c('a')],
        maxMentions: 5,
        topicUsers: users,
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      final at = find.byKey(const ValueKey(ComposerTool.mention));

      // At the start of a line: no space.
      await tester.tap(at);
      await tester.pumpAndSettle();
      expect(controller.topDraft.editor.document.toPlainText(), '@\n');
      expect(mentionList(), findsOneWidget);
      expect(row('u-sam'), findsOneWidget);

      controller.topDraft.editor.clear();
      write(controller, 'Hi');
      await tester.pumpAndSettle();
      await tester.tap(at);
      await tester.pumpAndSettle();
      expect(controller.topDraft.editor.document.toPlainText(), 'Hi @\n');
      expect(mentionList(), findsOneWidget);
      await tester.tap(row('u-remy'));
      await tester.pumpAndSettle();
      await tapSend(tester);
      expect(
        server.posts.single['body'],
        '<p>Hi ${span('Remy', 'u-remy')} </p>',
      );
    });

    testWidgets('a failed load is tried once more at @, and only once', (
      tester,
    ) async {
      final (server, _, controller) = await pump(
        tester,
        [c('a')],
        maxMentions: 5,
        topicUsers: users,
        topicUsersError: 500,
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      expect(usersRequests(server), 1);
      write(controller, '@');
      await tester.pumpAndSettle();
      expect(usersRequests(server), 2);
      // The authors on screen are still offered.
      expect(row('user-Name a'), findsOneWidget);
      write(controller, ' @');
      await tester.pumpAndSettle();
      expect(usersRequests(server), 2);
    });
  });

  group('who is posting', () {
    testWidgets('a guest on a site without guest comments signs in first', (
      tester,
    ) async {
      await pump(tester, [c('a')], signedIn: false);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      expect(find.text('Please sign in to comment.'), findsOneWidget);
      expect(find.byType(QuillEditor), findsNothing);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsNothing);
      expect(collapsed(), findsOneWidget);
    });

    testWidgets('signing in there opens it, and the list keeps the comments', (
      tester,
    ) async {
      final (server, _, controller) = await pump(tester, [
        c('a'),
      ], signedIn: false);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Email'),
        'sam@example.com',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Password'), 'pw');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsOneWidget);
      write(controller, 'Hello');
      await tapSend(tester);
      expect(server.posts.single['body'], '<p>Hello</p>');
      expect(find.text('Hello'), findsOneWidget);
    });

    testWidgets('a guest on a site with guest comments names themselves', (
      tester,
    ) async {
      final (server, _, controller) = await pump(
        tester,
        [c('a')],
        signedIn: false,
        guestComments: true,
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      expect(find.textContaining('Commenting as'), findsNothing);
      expect(find.text('Name (required)'), findsNothing);
      write(controller, 'From a guest');
      await tapSend(tester);
      // The guest sheet, over the composer sheet.
      await tester.enterText(find.byKey(const ValueKey('guest-name')), 'Kim');
      await tester.tap(find.byKey(const ValueKey('guest-confirm')));
      await tester.pumpAndSettle();
      expect(server.posts.single['author_name'], 'Kim');
      expect(find.text('From a guest'), findsOneWidget);
    });

    testWidgets('an SSO-only site asks the host, naming the action', (
      tester,
    ) async {
      final asked = <CommentsAuthAction>[];
      await pump(
        tester,
        [c('a')],
        signedIn: false,
        ssoOnly: true,
        onSignInRequested: (action) async => asked.add(action),
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      expect(asked, [CommentsAuthAction.comment]);
      expect(find.byType(QuillEditor), findsNothing);
    });

    testWidgets('a restored session is not treated as a guest', (tester) async {
      final server = FakeServer([c('a')], now: now, guestComments: true);
      final client = server.client(tokens: MemoryTokenStore.of('token'));
      // No list yet, so the user is still unknown.
      final controller = CommentsController(client: client, topic: 't');
      addTearDown(controller.dispose);
      await clientSessionReady(client);
      write(controller, 'Hello');
      expect(client.currentUser.value, isNull);
      expect(controller.topDraft.needsGuestDetails, isFalse);
    });
  });

  group('no comments yet', () {
    testWidgets('centred in the room between the header and the pinned '
        'composer; "Add a comment" opens the composer', (tester) async {
      await pump(tester, const [], position: CommentsComposerPosition.bottom);
      final list = tester.getRect(find.byType(CustomScrollView));
      final header = tester.getRect(find.byType(CommentsHeader));
      final message = tester.getRect(find.byType(CommentsMessage));
      expect(message.center.dy, closeTo((header.bottom + list.bottom) / 2, 24));

      await tester.tap(find.text('Add a comment'));
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsOneWidget);
      expect(find.text('Add a comment'), findsNothing);
    });
  });

  group('pinned at the bottom', () {
    testWidgets(
      'the keyboard going collapses it to its draft\'s last line; a reply '
      'keeps whom it answers',
      (tester) async {
        final (_, _, controller) = await pump(tester, [
          c('a'),
        ], position: CommentsComposerPosition.bottom);
        final a = controller.roots.single;
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        write(controller, 'One\nTwo');
        await tester.pump();
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsNothing);
        expect(find.text('Two'), findsOneWidget);
        expect(controller.topDraft.body.html, '<p>One</p><p>Two</p>');

        // A reply with a draft stays a reply when it collapses.
        await tester.tap(find.text('Reply'));
        await tester.pumpAndSettle();
        write(controller, ' yes', node: a);
        await tester.pump();
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsNothing);
        expect(controller.replyTarget.value, a);
        await tester.tap(
          find.byKey(const ValueKey('composer-collapsed-draft')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Replying to \u2068Name a\u2069'), findsOneWidget);
        expect(
          tester.widget<QuillEditor>(find.byType(QuillEditor)).controller,
          same(controller.replyDraft(a).editor),
        );
      },
    );

    testWidgets(
      'it closes on the keyboard\'s first frame down, not after its slide',
      (tester) async {
        final (_, _, controller) = await pump(tester, [
          c('a'),
        ], position: CommentsComposerPosition.bottom);
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 900);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        write(controller, 'Kept');
        await tester.pump();

        // The first frame of its slide: closed already.
        tester.view.viewInsets = const FakeViewPadding(bottom: 880);
        await tester.pump();
        expect(find.byType(QuillEditor), findsNothing);
        expect(find.text('Kept'), findsOneWidget);

        // The rest of the slide is not another leaving; it opens again and
        // closes again.
        tester.view.viewInsets = const FakeViewPadding(bottom: 600);
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 200);
        await tester.pumpAndSettle();
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('composer-collapsed-draft')),
        );
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 900);
        await tester.pumpAndSettle();
        expect(find.byType(QuillEditor), findsOneWidget);
        tester.view.viewInsets = const FakeViewPadding(bottom: 890);
        await tester.pump();
        expect(find.byType(QuillEditor), findsNothing);
      },
    );

    testWidgets('Back collapses it, keeping the draft', (tester) async {
      final (_, _, controller) = await pump(tester, [
        c('a'),
      ], position: CommentsComposerPosition.bottom);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, 'Kept');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsNothing);
      expect(find.text('Kept'), findsOneWidget);
    });

    testWidgets('sits under the list and above the keyboard', (tester) async {
      await pump(tester, [c('a')], position: CommentsComposerPosition.bottom);
      expect(collapsed(), findsOneWidget);
      expect(
        tester.getTopLeft(collapsed()).dy,
        greaterThan(tester.getBottomLeft(find.text('Name a')).dy + 100),
      );
      final resting = tester.getBottomLeft(collapsed()).dy;

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      // The Scaffold makes room here, so the composer moves up with its body.
      expect(tester.getBottomLeft(collapsed()).dy, lessThan(resting - 250));
    });

    testWidgets('in a host without a resizing Scaffold it still clears it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.reset);
      final server = FakeServer([c('a')], now: now);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: ComntoComments(
              client: server.client(tokens: MemoryTokenStore.of('token')),
              topic: 't',
              composerPosition: CommentsComposerPosition.bottom,
              now: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(collapsed()).dy, lessThan(500));
    });

    testWidgets('a post scrolls the list to it', (tester) async {
      final (_, _, controller) = await pump(
        tester,
        [for (var n = 0; n < 12; n++) c('c$n')],
        position: CommentsComposerPosition.bottom,
        height: 500,
      );
      await tester.drag(find.text('Name c1'), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Name c0'), findsNothing);

      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      write(controller, 'Fresh');
      await tapSend(tester);
      expect(find.text('Fresh'), findsOneWidget);
    });

    testWidgets('on a phone it opens in place, never in a sheet', (
      tester,
    ) async {
      final (_, _, controller) = await pump(tester, [
        c('a'),
      ], position: CommentsComposerPosition.bottom);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      expect(find.byType(ComposerSheet), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.descendant(
          of: find.byType(PinnedComposerFrame),
          matching: find.byType(QuillEditor),
        ),
        findsOneWidget,
      );
      expect(controller.topComposerOpen.value, isTrue);
    });

    testWidgets('a post closes it in place and drops the keyboard', (
      tester,
    ) async {
      final (_, _, controller) = await pump(tester, [
        c('a'),
      ], position: CommentsComposerPosition.bottom);
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.context, isNotNull);
      write(controller, 'Fresh');
      await tapSend(tester);
      expect(find.byType(QuillEditor), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.descendant(
          of: find.byType(PinnedComposerFrame),
          matching: collapsed(),
        ),
        findsOneWidget,
      );
      expect(controller.topDraft.isBlank, isTrue);
      expect(
        find.ancestor(
          of: find.byType(EditableText),
          matching: find.byType(Focus),
        ),
        findsNothing,
      );
    });

    testWidgets('a reply is written in it, saying whom it answers', (
      tester,
    ) async {
      final (server, _, controller) = await pump(tester, [
        c('a'),
        c('b'),
      ], position: CommentsComposerPosition.bottom);
      final a = controller.roots.first;
      await tester.tap(find.text('Reply').first);
      await tester.pumpAndSettle();
      expect(find.byType(ComposerSheet), findsNothing);
      expect(find.byType(QuillEditor), findsOneWidget);
      final frame = find.byType(PinnedComposerFrame);
      expect(
        find.descendant(
          of: frame,
          matching: find.text('Replying to \u2068Name a\u2069'),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller,
        same(controller.replyDraft(a).editor),
      );
      write(controller, 'An answer', node: a);
      await tapSend(tester);
      expect(server.posts.single['parent_uuid'], 'a');
      expect(a.replies.map((n) => n.id), ['new1']);
      expect(find.textContaining('Replying to'), findsNothing);
      expect(find.byType(QuillEditor), findsNothing);
      expect(controller.replyTarget.value, isNull);
    });

    testWidgets('the ✕ turns a reply into a new comment; drafts stay', (
      tester,
    ) async {
      final (server, _, controller) = await pump(
        tester,
        [for (var n = 0; n < 12; n++) c('c$n')],
        position: CommentsComposerPosition.bottom,
        height: 500,
      );
      final c0 = controller.roots.first;
      await tester.tap(find.text('Reply').hitTestable().first);
      await tester.pumpAndSettle();
      write(controller, 'For c0', node: c0);
      await tester.pump();
      await tester.drag(find.text('Name c1'), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Name c0'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('composer-reply-clear')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Replying to'), findsNothing);
      expect(
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller,
        same(controller.topDraft.editor),
      );
      write(controller, 'Fresh');
      await tapSend(tester);
      expect(server.posts.single.containsKey('parent_uuid'), isFalse);
      expect(controller.roots.first.comment.bodyHtml, contains('Fresh'));
      // Scrolled to the new comment.
      expect(find.text('Fresh'), findsOneWidget);
      expect(controller.replyDraft(c0).body.html, '<p>For c0</p>');
    });

    testWidgets('Back collapses it while empty', (tester) async {
      final (_, _, controller) = await pump(tester, [
        c('a'),
      ], position: CommentsComposerPosition.bottom);
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsOneWidget);
      // The reply's own mention of its author counts as empty.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(QuillEditor), findsNothing);
      expect(controller.topComposerOpen.value, isFalse);
      expect(controller.replyTarget.value, isNull);
      expect(find.text('Name a'), findsOneWidget);
    });

    testWidgets(
      'with a mouse on a wide window it opens in place, not in a sheet',
      (tester) async {
        final (_, _, controller) = await pump(
          tester,
          [for (var n = 0; n < 12; n++) c('c$n')],
          position: CommentsComposerPosition.bottom,
          width: 1000,
          height: 500,
        );
        await tester.drag(find.text('Name c1'), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(find.text('Name c0'), findsNothing);

        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        expect(find.byType(ComposerSheet), findsNothing);
        expect(
          find.descendant(
            of: find.byType(PinnedComposerFrame),
            matching: find.byType(QuillEditor),
          ),
          findsOneWidget,
        );
        write(controller, 'Fresh');
        await tapSend(tester);
        expect(find.text('Fresh'), findsOneWidget);
        expect(find.text('Name c0'), findsOneWidget);
        // Back to the collapsed bar under the list.
        expect(
          find.descendant(
            of: find.byType(PinnedComposerFrame),
            matching: collapsed(),
          ),
          findsOneWidget,
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    group('opening in a sheet', () {
      Future<(FakeServer, ComntoClient, CommentsController)> pinned(
        WidgetTester tester,
        List<FakeComment> roots, {
        double width = 400,
      }) => pump(
        tester,
        roots,
        position: CommentsComposerPosition.bottom,
        opens: PinnedComposerOpens.sheet,
        width: width,
      );
      Finder editorIn(Finder of) =>
          find.descendant(of: of, matching: find.byType(QuillEditor));

      testWidgets(
        'the bar opens the sheet, also with a mouse',
        (tester) async {
          final (_, _, controller) = await pinned(tester, [
            c('a'),
          ], width: 1000);
          await tester.tap(collapsed());
          await tester.pumpAndSettle();
          expect(find.byType(ComposerSheet), findsOneWidget);
          expect(editorIn(find.byType(PinnedComposerFrame)), findsNothing);
          expect(controller.topComposerOpen.value, isFalse);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );

      testWidgets('a reply opens there, saying whom it answers', (
        tester,
      ) async {
        final (server, _, controller) = await pinned(tester, [c('a')]);
        final a = controller.roots.single;
        await tester.tap(find.text('Reply'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(ComposerSheet),
            matching: find.text('Replying to \u2068Name a\u2069'),
          ),
          findsOneWidget,
        );
        write(controller, 'An answer', node: a);
        await tapSend(tester);
        expect(server.posts.single['parent_uuid'], 'a');
        expect(find.byType(BottomSheet), findsNothing);
        expect(
          FocusManager.instance.primaryFocus?.context?.widget,
          isNot(isA<EditableText>()),
        );
      });

      testWidgets('closing takes the keyboard with it; the draft stays', (
        tester,
      ) async {
        final (_, _, controller) = await pinned(tester, [c('a')]);
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        write(controller, 'Half');
        await tester.pump();
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.binding.handlePopRoute();
        await tester.pump();
        // Gone as the sheet starts to close, not after.
        expect(tester.testTextInput.isVisible, isFalse);
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(tester.testTextInput.isVisible, isFalse);
        expect(controller.topDraft.body.html, '<p>Half</p>');
      });

      testWidgets('the keyboard going closes it for good; the draft stays', (
        tester,
      ) async {
        final (_, _, controller) = await pinned(tester, [c('a')]);
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        write(controller, 'Half');
        await tester.pump();
        tester.view.resetViewInsets();
        await tester.pump();
        expect(tester.testTextInput.isVisible, isFalse);
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(tester.testTextInput.isVisible, isFalse);
        expect(controller.topDraft.body.html, '<p>Half</p>');
        expect(find.text('Half'), findsOneWidget);
      });
    });

    testWidgets('never pushes the list off a small screen', (tester) async {
      await pump(
        tester,
        [c('a')],
        position: CommentsComposerPosition.bottom,
        height: 360,
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Name a'), findsOneWidget);
    });
  });

  group('look', () {
    testWidgets(
      'the comments font reaches the composer',
      (tester) async {
        await pump(tester, [
          c('a'),
        ], style: const CommentsStyle.light(fontFamily: 'Comments'));
        String? family(Finder f) => tester
            .widget<RichText>(
              find.descendant(of: f, matching: find.byType(RichText)).first,
            )
            .text
            .style
            ?.fontFamily;
        expect(family(collapsed()), 'Comments');
        await tester.tap(collapsed());
        await tester.pumpAndSettle();

        final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
        expect(
          editor.config.customStyles?.paragraph?.style.fontFamily,
          'Comments',
        );
        final context = tester.element(find.byType(QuillEditor));
        expect(Theme.of(context).textTheme.bodyMedium?.fontFamily, 'Comments');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('and to the pinned one', (tester) async {
      await pump(
        tester,
        [c('a')],
        style: const CommentsStyle.light(fontFamily: 'Comments'),
        position: CommentsComposerPosition.bottom,
      );
      await tester.tap(collapsed());
      await tester.pumpAndSettle();
      final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
      expect(
        editor.config.customStyles?.paragraph?.style.fontFamily,
        'Comments',
      );
    });

    testWidgets(
      'each line takes its own direction; a host can force one',
      (tester) async {
        final (_, _, controller) = await pump(tester, [c('a')]);
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        write(controller, 'مرحبا');
        await tester.pump();
        expect(controller.topDraft.editor.directionAt(0), TextDirection.rtl);

        final (_, _, forced) = await pump(tester, [
          c('a'),
        ], direction: CommentTextDirection.rtl);
        await tester.tap(collapsed());
        await tester.pumpAndSettle();
        write(forced, 'Hello');
        await tester.pump();
        expect(forced.topDraft.editor.directionAt(0), TextDirection.rtl);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });
}
