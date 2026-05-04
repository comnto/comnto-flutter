import 'dart:async';
import 'dart:convert';

import 'package:comnto/src/auth/guest_details.dart';
import 'package:comnto/src/data/client.dart';
import 'package:comnto/src/data/models.dart';
import 'package:comnto/src/editor/composer.dart';
import 'package:comnto/src/editor/guest_sheet.dart';
import 'package:comnto/src/editor/toolbar.dart';
import 'package:comnto/src/state/composer_controller.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:comnto/src/theming/icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../data/fixtures.dart';

const create = 'POST /app/v1/demo/topics/t/comments';
const login = 'POST /app/v1/login';

/// Answers by "METHOD /path", in order, and records every request.
class FakeServer {
  final requests = <http.Request>[];
  final _routes =
      <String, List<FutureOr<http.Response> Function(http.Request)>>{};

  void on(
    String route,
    FutureOr<http.Response> Function(http.Request) respond,
  ) => (_routes[route] ??= []).add(respond);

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

http.Response created([String? parent]) =>
    json(200, {'success': true, 'data': commentJson('c9', parent: parent)});

Map<String, Object?> bodyOf(http.Request r) =>
    jsonDecode(r.body) as Map<String, Object?>;

void main() {
  late FakeServer server;
  late List<String?> ssoTokens;

  setUp(() {
    server = FakeServer();
    ssoTokens = [];
  });

  ComntoClient client({Future<void> Function()? onSignInRequired}) =>
      ComntoClient(
        siteSlug: 'demo',
        httpClient: server.client,
        tokenStore: MemoryTokenStore(),
        trustedDomain: 'example.com',
        ssoToken: () async => ssoTokens.isEmpty ? null : ssoTokens.removeAt(0),
        onSignInRequired: onSignInRequired,
      );

  Future<ComposerController> pump(
    WidgetTester tester, {
    ComntoClient? using,
    SiteSettings settings = const SiteSettings(guestCommentsAllowed: true),
    ComposerReplyTarget? replyTo,
    ValueChanged<Comment>? onPosted,
    VoidCallback? onDone,
    bool collapsed = false,
    VoidCallback? onExpand,
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    final c = ComposerController(
      client: using ?? client(),
      topic: 't',
      settings: settings,
      pageTitle: 'Episode 1',
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Directionality(
            textDirection: textDirection,
            child: SingleChildScrollView(
              child: CommentComposer(
                client: c.client,
                topic: 't',
                controller: c,
                settings: settings,
                replyTo: replyTo,
                onPosted: onPosted,
                onDone: onDone,
                collapsed: collapsed,
                onExpand: onExpand,
              ),
            ),
          ),
        ),
      ),
    );
    return c;
  }

  void write(ComposerController c, String text) {
    final at = c.editor.document.length - 1;
    c.editor.replaceText(
      at,
      0,
      text,
      TextSelection.collapsed(offset: at + text.length),
    );
  }

  Finder post([String label = 'Post Comment']) =>
      find.byWidgetPredicate((w) => w is IconButton && w.tooltip == label);

  bool postEnabled(WidgetTester tester, [String label = 'Post Comment']) =>
      tester.widget<IconButton>(post(label)).onPressed != null;

  /// Lets the request finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Finder guestField(String key) => find.byKey(ValueKey('guest-$key'));
  Finder guestConfirm() => find.byKey(const ValueKey('guest-confirm'));

  for (final dir in TextDirection.values) {
    testWidgets('without a leading (${dir.name}), the first tool is inside, '
        'its icon on the field\'s edge', (tester) async {
      final c = await pump(tester, textDirection: dir);
      final composer = tester.getRect(find.byType(CommentComposer));
      final field = tester.getRect(find.byType(QuillEditor));
      final mention = find.byKey(const ValueKey(ComposerTool.mention));
      final button = tester.getRect(mention);
      final icon = tester.getRect(
        find.descendant(of: mention, matching: find.byType(CommentsIconView)),
      );
      final ltr = dir == TextDirection.ltr;
      // The first tool: nothing before it in the reading direction.
      expect(
        ltr ? button.left : button.right,
        ltr ? composer.left : composer.right,
      );
      expect(ltr ? icon.left : icon.right, ltr ? field.left : field.right);

      // Its outer edge, outside the icon, takes the tap.
      await tester.tapAt(
        Offset(ltr ? button.left + 2 : button.right - 2, button.center.dy),
      );
      await tester.pump();
      expect(c.editor.document.toPlainText(), '@\n');
    });
  }

  testWidgets('a guest says who they are on the first Post, in a sheet', (
    tester,
  ) async {
    Comment? posted;
    final c = await pump(tester, onPosted: (comment) => posted = comment);
    expect(find.text('Name (required)'), findsNothing);
    expect(c.canPost, isFalse); // empty

    write(c, 'Hello there');
    await tester.pump();
    // No fields in the composer itself.
    expect(find.text('Name (required)'), findsNothing);
    expect(postEnabled(tester), isTrue);

    await tester.tap(post());
    await tester.pumpAndSettle();
    expect(find.byType(GuestDetailsSheet), findsOneWidget);
    expect(find.text('Name (required)'), findsOneWidget);
    expect(find.text('Email (optional)'), findsOneWidget);
    await tester.tap(guestConfirm());
    await tester.pump();
    expect(
      find.text('Please enter your name or choose Post anonymously.'),
      findsOneWidget,
    );
    await tester.enterText(guestField('email'), 'kim@');
    await tester.enterText(guestField('name'), ' Kim ');
    await tester.tap(guestConfirm());
    await tester.pump();
    expect(find.text('Please enter a valid email address.'), findsOneWidget);
    expect(server.requests, isEmpty);

    server.on(create, (_) => created());
    await tester.enterText(guestField('email'), '');
    await tester.tap(guestConfirm());
    await settle(tester);

    expect(find.byType(GuestDetailsSheet), findsNothing);
    final body = bodyOf(server.to(create).single);
    expect(body['body'], '<p>Hello there</p>');
    expect(body['author_name'], 'Kim');
    expect(body.containsKey('author_email'), isFalse);
    expect(body['page_title'], 'Episode 1');
    expect(posted?.id, 'c9');
    expect(c.body.isEmpty, isTrue); // cleared
    expect(find.text('As \u2068Kim\u2069'), findsOneWidget);
    // Right beside Post, at the end of the tools.
    final chip = tester.getRect(find.byKey(const ValueKey('guest-change')));
    final send = tester.getRect(find.byKey(const ValueKey('composer-send')));
    expect(send.left - chip.right, lessThan(8));

    // Saved: the next comment goes straight out.
    server.on(create, (_) => created());
    write(c, 'Again');
    await tester.pump();
    await tester.tap(post());
    await settle(tester);
    expect(find.byType(GuestDetailsSheet), findsNothing);
    expect(bodyOf(server.to(create).last)['author_name'], 'Kim');
  });

  testWidgets('Change reopens the sheet; Save changes what Post sends', (
    tester,
  ) async {
    final c = await pump(tester);
    clientGuestDetails(c.client).save(const GuestIdentity(name: 'Kim'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('guest-change')));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    await tester.enterText(guestField('name'), 'Lee');
    await tester.enterText(guestField('email'), 'lee@example.com');
    await tester.tap(guestConfirm());
    await tester.pumpAndSettle();
    expect(server.requests, isEmpty);
    expect(find.text('As \u2068Lee\u2069'), findsOneWidget);

    server.on(create, (_) => created());
    write(c, 'Hi');
    await tester.pump();
    await tester.tap(post());
    await settle(tester);
    final body = bodyOf(server.to(create).single);
    expect(body['author_name'], 'Lee');
    expect(body['author_email'], 'lee@example.com');
  });

  testWidgets('a closed sheet posts nothing and keeps the draft', (
    tester,
  ) async {
    final c = await pump(tester);
    write(c, 'Not yet');
    await tester.pump();
    await tester.tap(post());
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(GuestDetailsSheet), findsNothing);
    expect(server.requests, isEmpty);
    expect(c.body.html, '<p>Not yet</p>');
    expect(clientGuestDetails(c.client).saved, isNull);
  });

  group('guest details between app runs', () {
    testWidgets('a relaunch restores them', (tester) async {
      final first = await pump(tester);
      write(first, 'Hello');
      await tester.pump();
      await tester.tap(post());
      await tester.pumpAndSettle();
      await tester.enterText(guestField('name'), 'Kim');
      await tester.enterText(guestField('email'), 'kim@example.com');
      await tester.tap(find.text('Post anonymously'));
      await tester.pump();
      server.on(create, (_) => created());
      await tester.tap(guestConfirm());
      await settle(tester);

      // A new run: a new client over the same device storage.
      final relaunched = client();
      final details = clientGuestDetails(relaunched);
      await details.ready;
      expect(
        details.saved,
        const GuestIdentity(
          name: 'Kim',
          email: 'kim@example.com',
          anonymous: true,
        ),
      );
    });

    testWidgets('signing in forgets them, here and in storage', (tester) async {
      final using = client();
      final details = clientGuestDetails(using);
      await details.ready;
      details.save(const GuestIdentity(name: 'Kim'));
      server.on(login, (_) => json(200, sessionJson('a1')));
      await using.signInWithEmail(
        email: 'kim@example.com',
        password: 'password',
      );
      expect(details.saved, isNull);

      final relaunched = clientGuestDetails(client());
      await relaunched.ready;
      expect(relaunched.saved, isNull);
    });
  });

  testWidgets(
    'without guest comments, Post opens the sign-in sheet and retries once',
    (tester) async {
      final using = client(
        onSignInRequired: () async => fail('the composer asks by itself'),
      );
      final c = await pump(
        tester,
        using: using,
        settings: const SiteSettings(),
      );
      expect(find.text('Name (required)'), findsNothing);

      server.on(
        create,
        (_) => error(
          403,
          'Guest comments are disabled',
          code: 'guest_comments_disabled',
        ),
      );
      server.on(login, (_) => json(200, sessionJson('a1')));
      server.on(create, (_) => created());
      write(c, 'Members only');
      await tester.pump();
      await tester.tap(post());
      await settle(tester);

      // The sheet says why it opened; the draft waits behind it.
      expect(find.text('Please sign in to comment.'), findsOneWidget);
      expect(c.body.html, '<p>Members only</p>');
      await tester.enterText(
        find.widgetWithText(TextField, 'Email'),
        'kim@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Password'),
        'secret-pass',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await settle(tester);

      expect(find.text('Please sign in to comment.'), findsNothing);
      expect(server.to(create).map((r) => r.headers['Authorization']), [
        null,
        'Bearer a1',
      ]);
      expect(
        bodyOf(server.to(create).last).containsKey('author_name'),
        isFalse,
      );
      expect(c.body.isEmpty, isTrue);
    },
  );

  testWidgets('a closed sign-in sheet keeps the text, with no error', (
    tester,
  ) async {
    final c = await pump(
      tester,
      using: client(),
      settings: const SiteSettings(),
    );
    server.on(
      create,
      (_) => error(
        403,
        'Guest comments are disabled',
        code: 'guest_comments_disabled',
      ),
    );
    write(c, 'Still here');
    await tester.pump();
    await tester.tap(post());
    await settle(tester);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);

    expect(find.text('Please sign in to comment.'), findsNothing);
    expect(c.error, isNull);
    expect(c.body.html, '<p>Still here</p>');
    expect(find.text('Guest comments are disabled'), findsNothing);
  });

  testWidgets('the counter warns near the limit and Post stops over it', (
    tester,
  ) async {
    final c = await pump(
      tester,
      settings: const SiteSettings(
        guestCommentsAllowed: true,
        maxCommentLength: 100,
      ),
    );
    Text counter() =>
        tester.widget<Text>(find.byKey(const ValueKey('composer-counter')));

    write(c, '  a & b ');
    await tester.pump();
    // Hidden until past nine tenths of the limit.
    expect(find.byKey(const ValueKey('composer-counter')), findsNothing);
    expect(c.length, 5); // trimmed visible text, as the server counts

    write(c, 'x' * 85);
    await tester.pump();
    expect(counter().data, '91/100');
    // Next to Post.
    expect(
      (tester.getCenter(find.byKey(const ValueKey('composer-counter'))).dy -
              tester.getCenter(post()).dy)
          .abs(),
      lessThan(4),
    );
    final warning = counter().style!.color;
    expect(postEnabled(tester), isTrue);

    write(c, 'y' * 10);
    await tester.pump();
    expect(counter().data, '101/100');
    expect(counter().style!.color, isNot(warning));
    expect(postEnabled(tester), isFalse);
    await settle(tester);
  });

  group('errors', () {
    Future<void> failWith(
      WidgetTester tester,
      FutureOr<http.Response> Function(http.Request) respond,
    ) async {
      final c = await pump(tester);
      clientGuestDetails(c.client).save(const GuestIdentity(name: 'Kim'));
      server.on(create, respond);
      write(c, 'Some text');
      await tester.pump();
      await tester.tap(post());
      await settle(tester);
      expect(c.body.html, '<p>Some text</p>'); // kept
    }

    testWidgets('rate limited, with the wait', (tester) async {
      await failWith(
        tester,
        (_) => json(429, {
          'success': false,
          'error': 'errors.commentThrottled',
          'code': 'comment_throttled',
          'wait_seconds': 30,
        }),
      );
      expect(
        find.text('You are commenting too fast. Please wait 30 seconds.'),
        findsOneWidget,
      );
    });

    testWidgets('too long, in our words not the server\'s', (tester) async {
      await failWith(
        tester,
        (_) => error(
          422,
          'Comment too long. Maximum is 1000 characters.',
          code: 'comment_too_long',
        ),
      );
      expect(
        find.text('Comment is too long. Maximum is 1000 characters.'),
        findsOneWidget,
      );
      expect(
        find.text('Comment too long. Maximum is 1000 characters.'),
        findsNothing,
      );
    });

    testWidgets('empty, duplicate, closed, banned', (tester) async {
      for (final (code, status, message) in [
        ('comment_empty', 422, 'Please enter a comment.'),
        (
          'duplicate_comment',
          422,
          'Duplicate comment detected. Please add something new before posting.',
        ),
        ('topic_closed', 403, 'This topic is closed.'),
        (
          'banned',
          403,
          'Your account has been banned from commenting on this site.',
        ),
        (
          'too_many_links',
          422,
          'Too many links and images. A comment can have at most 50 in total.',
        ),
      ]) {
        await failWith(tester, (_) => error(status, 'raw $code', code: code));
        expect(find.text(message), findsOneWidget, reason: code);
        expect(find.text('raw $code'), findsNothing);
      }
    });

    testWidgets('field errors reopen the guest sheet, next to the field', (
      tester,
    ) async {
      await failWith(
        tester,
        (_) => json(400, {
          'success': false,
          'error': 'Invalid email',
          'code': 'validation_failed',
          'issues': {
            'author_email': ['Invalid email'],
          },
        }),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GuestDetailsSheet), findsOneWidget);
      final email = tester.widget<TextField>(guestField('email'));
      expect(email.decoration!.errorText, 'Invalid email');
    });

    testWidgets('network', (tester) async {
      await failWith(tester, (_) => throw http.ClientException('offline'));
      expect(
        find.text("Couldn't connect. Check your connection and try again."),
        findsOneWidget,
      );
    });

    testWidgets('anything else is generic', (tester) async {
      await failWith(
        tester,
        (_) => error(500, 'Internal error', code: 'internal_error'),
      );
      expect(find.text('Something went wrong'), findsOneWidget);
    });
  });

  testWidgets('a guest may post anonymously: no name, no e-mail', (
    tester,
  ) async {
    final c = await pump(tester);
    write(c, 'No name');
    await tester.pump();
    await tester.tap(post());
    await tester.pumpAndSettle();
    await tester.enterText(guestField('email'), 'a@b.c');
    await tester.tap(find.text('Post anonymously'));
    await tester.pump();

    server.on(create, (_) => created());
    await tester.tap(guestConfirm());
    await settle(tester);

    final body = bodyOf(server.to(create).single);
    expect(body.containsKey('author_name'), isFalse);
    expect(body.containsKey('author_email'), isFalse);
    expect(find.text('As \u2068Anonymous\u2069'), findsOneWidget);
  });

  testWidgets('reply mode says so and sends the comment\'s id', (tester) async {
    final c = await pump(
      tester,
      replyTo: const ComposerReplyTarget(commentId: 'c1', authorName: 'Sam'),
    );
    expect(find.text('Write a reply…'), findsOneWidget);

    server.on(create, (_) => created('c1'));
    write(c, 'Agreed');
    await tester.pump();
    clientGuestDetails(c.client).save(const GuestIdentity(name: 'Kim'));
    await tester.tap(post('Reply'));
    await settle(tester);
    expect(bodyOf(server.to(create).single)['parent_uuid'], 'c1');
  });

  group('done and collapsed', () {
    testWidgets('a tap outside is the reader done; one inside is not', (
      tester,
    ) async {
      var done = 0;
      await pump(tester, onDone: () => done++);
      await tester.tap(find.byType(QuillEditor));
      await tester.pump();
      expect(done, 0);
      await tester.tapAt(const Offset(790, 590));
      await tester.pump();
      expect(done, 1);
    });

    testWidgets('the keyboard going away is the reader done', (tester) async {
      var done = 0;
      await pump(tester, onDone: () => done++);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      expect(done, 0);
      tester.view.resetViewInsets();
      await tester.pump();
      await tester.pump();
      expect(done, 1);
    });

    testWidgets('not while the composer\'s own sheet is over it', (
      tester,
    ) async {
      var done = 0;
      final c = await pump(tester, onDone: () => done++);
      write(c, 'Hi');
      await tester.pump();
      // Post asks the guest their name, in a sheet.
      await tester.tap(post());
      await tester.pumpAndSettle();
      expect(find.byType(GuestDetailsSheet), findsOneWidget);
      await tester.tap(guestField('name'));
      await tester.pump();
      expect(done, 0);
    });

    testWidgets(
      'collapsed: the draft\'s last line, a tap expands, Post sends',
      (tester) async {
        var expanded = 0;
        final c = await pump(
          tester,
          collapsed: true,
          onExpand: () => expanded++,
        );
        expect(find.text('Write something …'), findsOneWidget);
        expect(find.byType(QuillEditor), findsNothing);
        write(c, 'First line\nsecond line');
        clientGuestDetails(c.client).save(const GuestIdentity(name: 'Kim'));
        await tester.pump();
        expect(find.text('second line'), findsOneWidget);
        expect(find.text('First line'), findsNothing);
        await tester.tap(find.text('second line'));
        expect(expanded, 1);

        server.on(create, (_) => created());
        await tester.tap(post());
        await settle(tester);
        expect(
          bodyOf(server.to(create).single)['body'],
          '<p>First line</p><p>second line</p>',
        );
      },
    );
  });

  testWidgets('a narrow composer shows the guest\'s name alone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = await pump(tester);
    clientGuestDetails(c.client).save(const GuestIdentity(name: 'Kim'));
    await tester.pump();
    expect(find.text('Kim'), findsOneWidget);
    expect(find.text('As \u2068Kim\u2069'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Post is disabled while sending; a second tap sends nothing', (
    tester,
  ) async {
    final reply = Completer<http.Response>();
    final c = await pump(tester);
    server.on(create, (_) => reply.future);
    write(c, 'Once');
    await tester.pump();
    clientGuestDetails(c.client).save(const GuestIdentity(name: 'Kim'));
    await tester.tap(post());
    await tester.pump();

    expect(c.sending, isTrue);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final sendButton = find.byKey(const ValueKey('composer-send'));
    expect(tester.widget<IconButton>(sendButton).onPressed, isNull);
    await tester.tap(sendButton, warnIfMissed: false);
    expect(await c.submit(ComntoStrings.forLanguage('en')), isNull);
    expect(server.to(create), hasLength(1));

    reply.complete(created());
    await settle(tester);
    expect(c.sending, isFalse);
    expect(server.to(create), hasLength(1));
  });

  testWidgets('disabled tools are hidden', (tester) async {
    await pump(
      tester,
      settings: const SiteSettings(
        guestCommentsAllowed: true,
        disabledEditorTools: {EditorTool.bold, EditorTool.link},
      ),
    );
    expect(find.byKey(const ValueKey(ComposerTool.bold)), findsNothing);
    expect(find.byKey(const ValueKey(ComposerTool.link)), findsNothing);
    await tester.tap(find.byKey(const ValueKey('composer-formatting-toggle')));
    await tester.pump();
    expect(find.byKey(const ValueKey(ComposerTool.italic)), findsOneWidget);
    // No image button without an image picker.
    expect(find.byKey(const ValueKey(ComposerTool.image)), findsNothing);
  });
}
