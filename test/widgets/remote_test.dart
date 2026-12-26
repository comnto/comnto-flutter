// The comments moved through with a TV remote (NavigationMode.directional),
// and readOnly.
import 'dart:async';
import 'dart:convert';

import 'package:comnto/src/rendering/comment_body.dart';
import 'package:comnto/src/rendering/image_viewer.dart';
import 'package:comnto/src/state/comments_controller.dart';
import 'package:comnto/src/state/composer_controller.dart';
import 'package:comnto/src/widgets/comment_thread.dart';
import 'package:comnto/src/widgets/comments_style.dart';
import 'package:comnto/src/widgets/comments_view.dart';
import 'package:comnto/src/widgets/remote_comments.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../data/fixtures.dart';
import 'fake_server.dart';

final now = DateTime.utc(2026, 11, 6, 12);

FakeComment c(String id, String body, {List<FakeComment>? replies}) =>
    FakeComment(
      id,
      'Name $id',
      body,
      age: const Duration(hours: 1),
      up: 3,
      replies: replies,
    );

/// A comment by the signed-in user, who can delete it.
FakeComment mine(String id, String body, {List<FakeComment>? replies}) =>
    FakeComment(
      id,
      'Name $id',
      body,
      age: const Duration(hours: 1),
      replies: replies,
      authorId: 'u1',
    );

void main() {
  Future<(FakeServer, CommentsController)> show(
    WidgetTester tester,
    List<FakeComment> roots, {
    bool remote = true,
    bool readOnly = false,
    bool profiles = false,
    Size size = const Size(960, 1600),
    bool rtl = false,
    CommentsStyle? style,
    Widget Function(Widget child)? host,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer(roots, now: now, profilesEnabled: profiles);
    final client = server.client(tokens: MemoryTokenStore.of('token'));
    final controller = CommentsController(client: client, topic: 't');
    addTearDown(controller.dispose);
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              navigationMode: remote
                  ? NavigationMode.directional
                  : NavigationMode.traditional,
            ),
            child: child!,
          ),
        ),
        home: Scaffold(
          body: (host ?? (child) => child)(
            ComntoComments(
              client: client,
              topic: 't',
              controller: controller,
              readOnly: readOnly,
              style: style,
              darkStyle: style,
              now: () => now,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (server, controller);
  }

  /// [text] finds the card when the name is not 'Name [id]' (the
  /// signed-in user's own comments show their name).
  FocusNode? cardFocusOf(WidgetTester tester, String id, {String? text}) {
    final card = find.ancestor(
      of: find.textContaining(text ?? 'Name $id').first,
      matching: find.byType(RemoteCommentCard),
    );
    if (card.evaluate().isEmpty) return null;
    final detector = tester.widget<FocusableActionDetector>(
      find
          .descendant(of: card, matching: find.byType(FocusableActionDetector))
          .first,
    );
    return detector.focusNode;
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
    await tester.sendKeyEvent(k);
    await tester.pumpAndSettle();
  }

  /// The sort chip and the account button come first; the comments after.
  Future<void> downTo(WidgetTester tester, String id, {String? text}) async {
    for (var i = 0; i < 8; i++) {
      if (cardFocusOf(tester, id, text: text)?.hasPrimaryFocus ?? false) {
        return;
      }
      await key(tester, LogicalKeyboardKey.arrowDown);
    }
    fail('focus never reached comment $id');
  }

  testWidgets('the comment menu has no Copy text with a remote, and its '
      'centred title has the padding above it and no close button', (
    tester,
  ) async {
    await show(tester, [c('a', '<p>Some text</p>'), c('b', '<p>B</p>')]);
    await downTo(tester, 'a');
    await key(tester, LogicalKeyboardKey.select);
    await tester.tap(find.bySemanticsLabel('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Copy text'), findsNothing);
    final surface = tester.getRect(
      find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first,
    );
    final title = tester.getRect(find.text('Comment actions'));
    // The dialog's padding, 24, above the text box (about 30 above the
    // drawn letters).
    expect(title.top - surface.top, moreOrLessEquals(24, epsilon: 0.5));
    expect(
      (title.center.dx - surface.center.dx).abs(),
      lessThan(1),
      reason: 'the title is centred',
    );
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(IconButton),
      ),
      findsNothing,
    );
  });

  testWidgets('a long opened comment reads from its start: Down scrolls '
      'through it to Like, Up back to the top', (tester) async {
    final long = [
      for (var i = 0; i < 40; i++) '<p>Line $i of a long comment.</p>',
    ].join();
    await show(tester, [
      c('a', long),
      c('b', '<p>Second</p>'),
    ], size: const Size(960, 540));
    await downTo(tester, 'a');
    await key(tester, LogicalKeyboardKey.enter);
    double top(String text) =>
        tester.getTopLeft(find.textContaining(text).first).dy;
    // Opens at the text's start, with the focus on its top rather than on
    // Like, out of sight below.
    expect(
      FocusManager.instance.primaryFocus!.debugLabel,
      'opened comment start',
    );
    expect(top('Line 0 '), inInclusiveRange(0, 540));
    var last = top('Line 39');
    for (var i = 0; i < 6; i++) {
      await key(tester, LogicalKeyboardKey.arrowDown);
      final now = top('Line 39');
      // Never more than half a screen at a time, so no line is skipped.
      expect(last - now, lessThanOrEqualTo(270.5));
      last = now;
    }
    final like = FocusManager.instance.primaryFocus!;
    expect(like.debugLabel, 'comment first action');
    expect(
      tester.getRect(find.byWidget(like.context!.widget)).bottom,
      lessThanOrEqualTo(540),
    );
    for (var i = 0; i < 8; i++) {
      await key(tester, LogicalKeyboardKey.arrowUp);
    }
    expect(top('Line 0 '), inInclusiveRange(0, 540));
  });

  testWidgets('a long opened comment reads from its start in a host that '
      'takes the arrows itself and scrolls to the focus', (tester) async {
    // What a TV navigation package does: the arrows handled above the
    // comments, and whatever takes the focus scrolled into view.
    void reveal() {
      final c = FocusManager.instance.primaryFocus?.context;
      if (c != null && c.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            c,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
      }
    }

    FocusManager.instance.addListener(reveal);
    addTearDown(() => FocusManager.instance.removeListener(reveal));
    final long = [
      for (var i = 0; i < 40; i++) '<p>Line $i of a long comment.</p>',
    ].join();
    await show(
      tester,
      [c('a', long), c('b', '<p>Second</p>')],
      size: const Size(960, 540),
      readOnly: true,
      host: (child) => Focus(
        canRequestFocus: false,
        onKeyEvent: (node, event) {
          final direction = {
            LogicalKeyboardKey.arrowUp: TraversalDirection.up,
            LogicalKeyboardKey.arrowDown: TraversalDirection.down,
          }[event.logicalKey];
          if (direction == null || event is! KeyDownEvent) {
            return KeyEventResult.ignored;
          }
          FocusManager.instance.primaryFocus?.focusInDirection(direction);
          return KeyEventResult.handled;
        },
        child: child,
      ),
    );
    await downTo(tester, 'a');
    await key(tester, LogicalKeyboardKey.enter);
    double top(String text) =>
        tester.getTopLeft(find.textContaining(text).first).dy;
    expect(top('Line 0 '), inInclusiveRange(0, 540));
    for (var i = 0; i < 12; i++) {
      await key(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(
      FocusManager.instance.primaryFocus!.debugLabel,
      'comment first action',
    );
    expect(top('Line 39'), inInclusiveRange(0, 540));
    for (var i = 0; i < 12; i++) {
      await key(tester, LogicalKeyboardKey.arrowUp);
    }
    expect(top('Line 0 '), inInclusiveRange(0, 540));
  });

  group('arrows with nowhere to go reach the host', () {
    late List<LogicalKeyboardKey> reached;
    Widget host(Widget child) => Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        final arrow = {
          LogicalKeyboardKey.arrowUp,
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
        }.contains(event.logicalKey);
        if (!arrow) return KeyEventResult.ignored;
        if (event is KeyDownEvent) reached.add(event.logicalKey);
        return KeyEventResult.handled;
      },
      child: child,
    );
    setUp(() => reached = []);

    testWidgets('at the end of the list, and at both ends of a long opened '
        'comment once it has been scrolled through', (tester) async {
      final long = [
        for (var i = 0; i < 40; i++) '<p>Line $i of a long comment.</p>',
      ].join();
      await show(
        tester,
        [c('a', '<p>First</p>'), c('b', long)],
        size: const Size(960, 540),
        readOnly: true,
        host: host,
      );
      await downTo(tester, 'b');
      expect(reached, isEmpty);
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(reached, [LogicalKeyboardKey.arrowDown]);
      expect(cardFocusOf(tester, 'b')!.hasPrimaryFocus, isTrue);
      reached.clear();
      await key(tester, LogicalKeyboardKey.enter);
      // Down scrolls through the text to Like, and only then leaves.
      var onLike = false;
      for (var i = 0; i < 20 && reached.isEmpty; i++) {
        onLike =
            FocusManager.instance.primaryFocus!.debugLabel ==
            'comment first action';
        await key(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(onLike, isTrue);
      expect(reached, [LogicalKeyboardKey.arrowDown]);
      expect(
        tester.getTopLeft(find.textContaining('Line 39').first).dy,
        inInclusiveRange(0, 540),
      );
      expect(
        FocusManager.instance.primaryFocus!.debugLabel,
        'comment first action',
      );
      reached.clear();
      double lineTop() =>
          tester.getTopLeft(find.textContaining('Line 0 ').first).dy;
      var atTop = false;
      for (var i = 0; i < 20 && reached.isEmpty; i++) {
        atTop = lineTop() >= 0;
        await key(tester, LogicalKeyboardKey.arrowUp);
      }
      expect(atTop, isTrue);
      expect(reached, [LogicalKeyboardKey.arrowUp]);
    });

    for (final rtl in [false, true]) {
      testWidgets('sideways only within the row (${rtl ? 'RTL' : 'LTR'})', (
        tester,
      ) async {
        await show(
          tester,
          [c('a', '<p>First</p>'), c('b', '<p>Second</p>')],
          rtl: rtl,
          readOnly: true,
          host: host,
        );
        await downTo(tester, 'a');
        final start = rtl
            ? LogicalKeyboardKey.arrowRight
            : LogicalKeyboardKey.arrowLeft;
        final end = rtl
            ? LogicalKeyboardKey.arrowLeft
            : LogicalKeyboardKey.arrowRight;
        // A card is alone in its row.
        await key(tester, LogicalKeyboardKey.arrowLeft);
        await key(tester, LogicalKeyboardKey.arrowRight);
        expect(reached, [
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
        ]);
        expect(cardFocusOf(tester, 'a')!.hasPrimaryFocus, isTrue);
        reached.clear();
        // Up to the header: the sort button, alone in its row when read
        // only, never goes down to a comment sideways.
        for (var i = 0; i < 4; i++) {
          if (FocusManager.instance.primaryFocus!.debugLabel !=
              'comment card') {
            break;
          }
          await key(tester, LogicalKeyboardKey.arrowUp);
        }
        final header = FocusManager.instance.primaryFocus;
        expect(header!.debugLabel, isNot('comment card'));
        for (final k in [
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowLeft,
        ]) {
          await key(tester, k);
          expect(
            FocusManager.instance.primaryFocus!.rect.center.dy,
            moreOrLessEquals(header.rect.center.dy, epsilon: 12),
          );
        }
        // At either end of the row the key went to the host.
        expect(reached, isNotEmpty);
        expect(
          FocusManager.instance.primaryFocus!.debugLabel,
          isNot('comment card'),
        );
        reached.clear();
        // The opened comment's actions: along the row, then out.
        await downTo(tester, 'a');
        await key(tester, LogicalKeyboardKey.enter);
        final like = FocusManager.instance.primaryFocus;
        expect(like!.debugLabel, 'comment first action');
        await key(tester, start);
        expect(reached, [start]);
        reached.clear();
        await key(tester, end);
        expect(reached, isEmpty);
        expect(FocusManager.instance.primaryFocus, isNot(like));
        final row = like.rect;
        for (var i = 0; i < 4 && reached.isEmpty; i++) {
          expect(
            FocusManager.instance.primaryFocus!.rect.center.dy,
            moreOrLessEquals(row.center.dy, epsilon: 12),
          );
          await key(tester, end);
        }
        expect(reached, [end]);
      });
    }

    testWidgets('never from a dialog', (tester) async {
      await show(tester, [c('a', '<p>First</p>')], host: host);
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.enter);
      await tester.tap(find.bySemanticsLabel('More options'));
      await tester.pumpAndSettle();
      for (final k in [
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
      ]) {
        await key(tester, k);
      }
      expect(reached, isEmpty);
      expect(find.text('Report'), findsOneWidget);
    });

    testWidgets('in a plain app a released arrow moves nothing', (
      tester,
    ) async {
      await show(tester, [c('a', '<p>First</p>'), c('b', '<p>Second</p>')]);
      await downTo(tester, 'b');
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(cardFocusOf(tester, 'b')!.hasPrimaryFocus, isTrue);
      await key(tester, LogicalKeyboardKey.arrowUp);
      expect(cardFocusOf(tester, 'a')!.hasPrimaryFocus, isTrue);
    });
  });

  group('the report dialog with a remote', () {
    for (final ownKeys in [false, true]) {
      for (final details in [false, true]) {
        testWidgets(
          'reaches Report and sends (${ownKeys ? 'host takes the '
                    'arrows' : 'plain app'}, ${details ? 'with' : 'no'} details)',
          (tester) async {
            final (server, _) = await show(
              tester,
              [c('a', '<p>First</p>')],
              host: ownKeys
                  ? (child) => Focus(
                      canRequestFocus: false,
                      onKeyEvent: (node, event) {
                        final d = {
                          LogicalKeyboardKey.arrowUp: TraversalDirection.up,
                          LogicalKeyboardKey.arrowDown: TraversalDirection.down,
                        }[event.logicalKey];
                        if (d == null || event is! KeyDownEvent) {
                          return KeyEventResult.ignored;
                        }
                        FocusManager.instance.primaryFocus?.focusInDirection(d);
                        return KeyEventResult.handled;
                      },
                      child: child,
                    )
                  : null,
            );
            await downTo(tester, 'a');
            await key(tester, LogicalKeyboardKey.enter);
            await tester.tap(find.bySemanticsLabel('More options'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Report'));
            await tester.pumpAndSettle();
            String? focusedText() {
              final w = FocusManager.instance.primaryFocus?.context?.widget;
              if (w == null) return null;
              final texts = find.descendant(
                of: find.byWidget(w),
                matching: find.byType(Text),
              );
              return texts.evaluate().isEmpty
                  ? null
                  : (texts.evaluate().first.widget as Text).data;
            }

            bool inField() {
              final w = FocusManager.instance.primaryFocus?.context?.widget;
              return w != null &&
                  find
                      .ancestor(
                        of: find.byWidget(w),
                        matching: find.byType(EditableText),
                      )
                      .evaluate()
                      .isNotEmpty;
            }

            bool picked(String label) => tester
                .widget<Semantics>(
                  find
                      .ancestor(
                        of: find.text(label),
                        matching: find.byWidgetPredicate(
                          (w) => w is Semantics && w.properties.checked != null,
                        ),
                      )
                      .first,
                )
                .properties
                .checked!;
            // The first reason has the focus; arrows move it, not the choice.
            final first = focusedText();
            expect(first, isNotNull);
            await key(tester, LogicalKeyboardKey.arrowDown);
            final second = focusedText();
            expect(second, isNot(first));
            expect(picked(second!), isFalse);
            await key(tester, LogicalKeyboardKey.select);
            expect(picked(second), isTrue);
            // Down past the last reason: the field, then Report. No wrapping.
            for (var i = 0; i < 20; i++) {
              if (inField()) break;
              await key(tester, LogicalKeyboardKey.arrowDown);
            }
            final field = find.byType(EditableText);
            expect(inField(), isTrue);
            // Reaching the field opens no keyboard; OK does.
            bool editable() => !tester.widget<EditableText>(field).readOnly;
            expect(editable(), isFalse);
            expect(tester.testTextInput.isVisible, isFalse);
            if (details) {
              await key(tester, LogicalKeyboardKey.select);
              expect(editable(), isTrue);
              expect(tester.testTextInput.isVisible, isTrue);
              tester.testTextInput.enterText('Two lines\nof details');
              await tester.pumpAndSettle();
            }
            expect(field, findsOneWidget);
            await key(tester, LogicalKeyboardKey.arrowDown);
            if (details) {
              // The caret was at the end, on the last line.
            }
            expect(focusedText(), 'Report');
            // Leaving ends the editing. Up goes back the same way, and
            // passes through the field without opening the keyboard.
            expect(editable(), isFalse);
            await key(tester, LogicalKeyboardKey.arrowUp);
            expect(inField(), isTrue);
            expect(editable(), isFalse);
            await key(tester, LogicalKeyboardKey.arrowDown);
            expect(focusedText(), 'Report');
            await key(tester, LogicalKeyboardKey.select);
            await tester.pumpAndSettle();
            expect(find.textContaining('Thank'), findsOneWidget);
            expect(
              server.requests.where((r) => r.contains('/report')),
              isNotEmpty,
            );
          },
        );
      }
    }
  });

  group('after a post with a remote', () {
    bool onCardWith(WidgetTester tester, String text) {
      final f = FocusManager.instance.primaryFocus;
      if (f?.debugLabel != 'comment card') return false;
      return find
          .descendant(
            of: find.byWidget(f!.context!.widget),
            matching: find.textContaining(text),
          )
          .evaluate()
          .isNotEmpty;
    }

    Future<void> typeAndSend(
      WidgetTester tester,
      ComposerController draft,
    ) async {
      // Opened with OK, the editor takes the keyboard at once.
      expect(tester.testTextInput.isVisible, isTrue);
      draft.editor.replaceText(
        0,
        0,
        'Hello there',
        const TextSelection.collapsed(offset: 11),
      );
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.arrowDown);
      final send = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_SendButton',
      );
      for (var i = 0; i < 8; i++) {
        final f = FocusManager.instance.primaryFocus!;
        if (find
            .descendant(of: send, matching: find.byWidget(f.context!.widget))
            .evaluate()
            .isNotEmpty) {
          break;
        }
        await key(tester, LogicalKeyboardKey.arrowRight);
      }
      await key(tester, LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
    }

    testWidgets('the new comment takes the focus', (tester) async {
      final (_, controller) = await show(tester, [c('a', '<p>First</p>')]);
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.arrowUp);
      await key(tester, LogicalKeyboardKey.select);
      await typeAndSend(tester, controller.topDraft);
      expect(onCardWith(tester, 'Hello there'), isTrue);
    });

    testWidgets('and so does a new reply', (tester) async {
      final (_, controller) = await show(tester, [c('a', '<p>First</p>')]);
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.enter);
      for (var i = 0; i < 5; i++) {
        final w = FocusManager.instance.primaryFocus!.context!.widget;
        if (find
            .descendant(of: find.byWidget(w), matching: find.text('Reply'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
        await key(tester, LogicalKeyboardKey.arrowRight);
      }
      await key(tester, LogicalKeyboardKey.select);
      await typeAndSend(tester, controller.replyDraft(controller.roots.first));
      expect(onCardWith(tester, 'Hello there'), isTrue);
    });
  });

  group('the first focus goes to the first comment', () {
    testWidgets('rather than the header', (tester) async {
      await show(tester, [c('a', '<p>First</p>'), c('b', '<p>Second</p>')]);
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(cardFocusOf(tester, 'a')!.hasPrimaryFocus, isTrue);
      // Only the first time: Up reaches the header and stays there.
      for (var i = 0; i < 3; i++) {
        await key(tester, LogicalKeyboardKey.arrowUp);
      }
      expect(
        FocusManager.instance.primaryFocus!.debugLabel,
        isNot('comment card'),
      );
    });

    testWidgets('after a first page that was still loading', (tester) async {
      final hold = Completer<void>();
      final server = FakeServer([
        c('a', '<p>First</p>'),
        c('b', '<p>Second</p>'),
      ], now: now)..holdLists = hold.future;
      final client = server.client(tokens: MemoryTokenStore.of('token'));
      tester.view.physicalSize = const Size(960, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(navigationMode: NavigationMode.directional),
            child: child!,
          ),
          home: Scaffold(
            body: ComntoComments(client: client, topic: 't', now: () => now),
          ),
        ),
      );
      await tester.pump();
      // Nothing in the skeleton takes the focus.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      hold.complete();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(cardFocusOf(tester, 'a')!.hasPrimaryFocus, isTrue);
    });

    testWidgets('when the host puts the focus in the comments itself', (
      tester,
    ) async {
      await show(tester, [c('a', '<p>First</p>'), c('b', '<p>Second</p>')]);
      // What a panel does when it opens: the first focusable thing in it.
      final context = tester.element(find.byType(RemoteCommentCard).first);
      FocusScope.of(context).nextFocus();
      await tester.pumpAndSettle();
      expect(cardFocusOf(tester, 'a')!.hasPrimaryFocus, isTrue);
      // The header is still reached with Up.
      for (var i = 0; i < 3; i++) {
        await key(tester, LogicalKeyboardKey.arrowUp);
      }
      expect(
        FocusManager.instance.primaryFocus!.debugLabel,
        isNot('comment card'),
      );
    });

    testWidgets('not when there are none', (tester) async {
      await show(tester, []);
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(FocusManager.instance.primaryFocus, isNotNull);
      expect(find.byType(RemoteCommentCard), findsNothing);
    });
  });

  testWidgets('one stop per comment; OK opens it, Back returns to it', (
    tester,
  ) async {
    await show(tester, [
      c('a', '<p>First</p>'),
      c(
        'b',
        '<p>Second</p>',
        replies: [c('r1', '<p>Reply one</p>'), c('r2', '<p>Reply two</p>')],
      ),
      c('d', '<p>Third</p>'),
    ]);
    expect(find.byType(CommentThread), findsNothing);
    expect(find.byType(RemoteCommentCard), findsNWidgets(3));
    // Counts are text, not buttons: no Reply in the list.
    expect(find.text('Reply'), findsNothing);

    await downTo(tester, 'a');
    await key(tester, LogicalKeyboardKey.arrowDown);
    expect(cardFocusOf(tester, 'b')!.hasPrimaryFocus, isTrue);

    await key(tester, LogicalKeyboardKey.select);
    expect(find.text('Name a'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('Reply'), findsOneWidget);
    // The replies came in as cards; Like has the focus.
    expect(find.text('Reply one'), findsOneWidget);
    expect(find.text('Reply two'), findsOneWidget);
    final like = FocusManager.instance.primaryFocus!;
    expect(like.debugLabel, 'comment first action');

    final popped = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(popped, isTrue);
    expect(find.text('Name a'), findsOneWidget);
    expect(cardFocusOf(tester, 'b')!.hasPrimaryFocus, isTrue);
  });

  testWidgets('a reply opens over its comment; Back goes back one level', (
    tester,
  ) async {
    await show(tester, [
      c('a', '<p>First</p>', replies: [c('r1', '<p>Reply one</p>')]),
    ]);
    await downTo(tester, 'a');
    await key(tester, LogicalKeyboardKey.select);
    await key(tester, LogicalKeyboardKey.arrowDown);
    expect(cardFocusOf(tester, 'r1')!.hasPrimaryFocus, isTrue);
    await key(tester, LogicalKeyboardKey.enter);
    expect(find.text('First'), findsNothing);
    expect(find.text('Reply one'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('First'), findsOneWidget);
    expect(cardFocusOf(tester, 'r1')!.hasPrimaryFocus, isTrue);
  });

  testWidgets('⋯ in the opened comment opens a dialog, not a sheet', (
    tester,
  ) async {
    await show(tester, [c('a', '<p>First</p>')]);
    await downTo(tester, 'a');
    await key(tester, LogicalKeyboardKey.select);
    await tester.tap(find.bySemanticsLabel('More options'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Comment actions'), findsOneWidget);
    // The first row has the focus.
    expect(FocusManager.instance.primaryFocus, isNotNull);
    expect(
      find.ancestor(
        of: find.byWidget(FocusManager.instance.primaryFocus!.context!.widget),
        matching: find.byType(Dialog),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a spoiler in the opened comment is a stop; OK reveals it', (
    tester,
  ) async {
    await show(tester, [c('a', '<p>Plain <mark>secret</mark> end</p>')]);
    await downTo(tester, 'a');
    await key(tester, LogicalKeyboardKey.select);
    // Like has the focus; up reaches the spoiler above it.
    await key(tester, LogicalKeyboardKey.arrowUp);
    final spoiler = FocusManager.instance.primaryFocus!;
    expect(spoiler.debugLabel, isNot('comment first action'));
    await key(tester, LogicalKeyboardKey.select);
    // Still on it after it is revealed.
    expect(FocusManager.instance.primaryFocus, spoiler);
  });

  testWidgets('more replies: focus stays while loading, then the first new '
      'reply when the button goes', (tester) async {
    final replies = [for (var i = 0; i < 25; i++) c('r$i', '<p>R $i</p>')];
    await show(tester, [c('a', '<p>First</p>', replies: replies)]);
    await downTo(tester, 'a');
    await key(tester, LogicalKeyboardKey.select);
    final more = find.textContaining('more repl');
    expect(more, findsOneWidget);
    final loaded = find.byType(RemoteCommentCard).evaluate().length;
    final button = Focus.of(tester.element(more));
    button.requestFocus();
    await tester.pump();
    await key(tester, LogicalKeyboardKey.select);
    expect(find.textContaining('more repl'), findsNothing);
    final first = cardFocusOf(tester, 'r$loaded');
    expect(first!.hasPrimaryFocus, isTrue);
  });

  testWidgets('readOnly: no composer, Reply, Edit or Add a comment', (
    tester,
  ) async {
    await show(tester, [c('a', '<p>First</p>')], remote: false, readOnly: true);
    expect(find.text('Reply'), findsNothing);
    expect(find.text('Write a comment…'), findsNothing);
  });

  testWidgets('readOnly with an empty list offers no Add a comment', (
    tester,
  ) async {
    await show(tester, const [], remote: false, readOnly: true);
    expect(find.text('Add a comment'), findsNothing);
  });

  group('images', () {
    String img(int n, {bool spoiler = false}) {
      final tag =
          '<a href="https://i.example/$n.jpg">'
          '<img src="https://i.example/$n-medium.jpg"></a>';
      return spoiler ? '<mark>$tag</mark>' : tag;
    }

    Finder fitIn(Finder of) =>
        find.descendant(of: of, matching: find.byType(FitImage));
    Finder card(String id) => find.ancestor(
      of: find.text('Name $id').first,
      matching: find.byType(RemoteCommentCard),
    );

    testWidgets('a card clamps its text alone; the first image shows whole '
        'below it, a third of the screen at most, with the total count', (
      tester,
    ) async {
      final long = List.filled(12, 'Many words that wrap.').join(' ');
      await show(tester, [
        c('a', '<p>$long</p><p>${img(1)}${img(2)}${img(3)}</p><p>more</p>'),
        c('b', '<p>${img(4)}</p>'),
      ], size: const Size(960, 540));
      // The failed image's box is 4:3, so its height is the cap.
      expect(fitIn(card('a')), findsOneWidget);
      expect(tester.getSize(fitIn(card('a'))).height, 180);
      expect(
        find.descendant(
          of: find
              .ancestor(of: fitIn(card('a')), matching: find.byType(Stack))
              .first,
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      // An image alone: no empty text box above it.
      expect(fitIn(card('b')), findsOneWidget);
      expect(
        find.descendant(
          of: find
              .ancestor(of: fitIn(card('b')), matching: find.byType(Stack))
              .first,
          matching: find.text('1'),
        ),
        findsNothing,
      );
      // Still one stop per card.
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(cardFocusOf(tester, 'b')!.hasPrimaryFocus, isTrue);
    });

    testWidgets('a card keeps an image in a spoiler hidden', (tester) async {
      await show(tester, [
        c('d', '<p>Hidden:</p><p>${img(5, spoiler: true)}</p>'),
      ]);
      expect(fitIn(card('d')), findsOneWidget);
      expect(
        find.descendant(of: card('d'), matching: find.byType(Image)),
        findsNothing,
      );
    });

    testWidgets('opened: images up to half the screen; closing the viewer '
        'puts the focus back on the image', (tester) async {
      await show(tester, [
        c('a', '<p>First</p><p>${img(1)}</p><p>after</p>'),
        c('b', '<p>Second</p>'),
      ], size: const Size(960, 540));
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.enter);
      expect(tester.getSize(find.byType(FitImage)).height, 270);
      // Up from the action row lands on the image.
      await key(tester, LogicalKeyboardKey.arrowUp);
      final image = FocusManager.instance.primaryFocus;
      expect(
        find.ancestor(
          of: find.byType(FitImage),
          matching: find.byWidget(image!.context!.widget),
        ),
        findsOneWidget,
      );
      await key(tester, LogicalKeyboardKey.enter);
      expect(find.byType(CommentImageViewer), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CommentImageViewer), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(image));
    });
  });

  testWidgets('without a remote nothing changes', (tester) async {
    await show(tester, [c('a', '<p>First</p>')], remote: false);
    expect(find.byType(RemoteCommentCard), findsNothing);
    expect(find.byType(CommentThread), findsOneWidget);
    expect(find.text('Reply'), findsOneWidget);
  });

  group('with profiles on', () {
    http.Response ok(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json'},
    );

    /// What has the focus: a comment card, or something else.
    bool onCard() =>
        FocusManager.instance.primaryFocus?.debugLabel == 'comment card';

    testWidgets('the name is no stop of its own, in the list or the replies', (
      tester,
    ) async {
      await show(tester, [
        c('a', '<p>First</p>'),
        c(
          'b',
          '<p>Second</p>',
          replies: [c('r1', '<p>R1</p>'), c('r2', '<p>R2</p>')],
        ),
      ], profiles: true);
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(cardFocusOf(tester, 'b')!.hasPrimaryFocus, isTrue);
      await key(tester, LogicalKeyboardKey.select);
      // Like, then each reply as a whole.
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(cardFocusOf(tester, 'r1')!.hasPrimaryFocus, isTrue);
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(cardFocusOf(tester, 'r2')!.hasPrimaryFocus, isTrue);
      await key(tester, LogicalKeyboardKey.arrowUp);
      await key(tester, LogicalKeyboardKey.arrowUp);
      expect(onCard(), isFalse);
      expect(
        FocusManager.instance.primaryFocus!.debugLabel,
        'comment first action',
      );
    });

    testWidgets('⋯ sits in the middle of its button', (tester) async {
      await show(tester, [c('a', '<p>First</p>')], profiles: true);
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.select);
      final ink = find
          .descendant(
            of: find.bySemanticsLabel('More options'),
            matching: find.byType(InkWell),
          )
          .first;
      final icon = find
          .descendant(
            of: ink,
            matching: find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == 'CommentsIconView',
            ),
          )
          .first;
      expect(tester.getCenter(icon).dx, tester.getCenter(ink).dx);
      expect(tester.getCenter(icon).dy, tester.getCenter(ink).dy);
    });

    testWidgets('likes: starts on the Likes tab, Down is the first person', (
      tester,
    ) async {
      final (server, _) = await show(
        tester,
        [
          FakeComment(
            'a',
            'Name a',
            '<p>First</p>',
            age: const Duration(hours: 1),
            up: 30,
            down: 5,
          ),
        ],
        profiles: true,
        size: const Size(960, 540),
      );
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.select);
      server.override = (request) async => ok({
        'success': true,
        'data': [
          for (var i = 0; i < 30; i++)
            {
              'uuid': 'v$i',
              'name': 'Voter $i',
              'username': null,
              'is_moderator': false,
            },
        ],
        'meta': {'next_cursor': null, 'has_more': false},
      });
      await tester.tap(find.bySemanticsLabel('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Votes'));
      await tester.pumpAndSettle();
      final tab = FocusManager.instance.primaryFocus!;
      expect(
        find.ancestor(
          of: find.byWidget(tab.context!.widget),
          matching: find.byType(TabBar),
        ),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.byWidget(tab.context!.widget)).dx,
        lessThan(tester.getCenter(find.byType(TabBar)).dx),
      );
      await key(tester, LogicalKeyboardKey.arrowDown);
      final row = FocusManager.instance.primaryFocus!.context!;
      expect(
        find.descendant(
          of: find.byWidget(row.widget),
          matching: find.text('Voter 0'),
        ),
        findsOneWidget,
      );
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(
        find.descendant(
          of: find.byWidget(
            FocusManager.instance.primaryFocus!.context!.widget,
          ),
          matching: find.text('Voter 1'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('profile: Down moves through its comments and scrolls', (
      tester,
    ) async {
      final (server, _) = await show(
        tester,
        [c('a', '<p>First</p>')],
        profiles: true,
        size: const Size(960, 540),
      );
      server.profiles = (request) async => ok({
        'success': true,
        'data': {
          'user': {
            'uuid': 'user-Name a',
            'name': 'Name a',
            'username': 'na',
            'is_moderator': false,
            'comments_count': 12,
          },
          'comments': [
            for (var i = 0; i < 12; i++)
              {
                ...FakeComment(
                  'h$i',
                  'Name a',
                  '<p>History $i</p>',
                  age: const Duration(hours: 2),
                ).json(now),
                'replies_count': null,
                'topic': {'identifier': 't', 'title': 'Topic', 'url': null},
                'url': null,
              },
          ],
        },
        'meta': {'next_cursor': null, 'has_more': false, 'total': 12},
      });
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.select);
      await tester.tap(find.bySemanticsLabel('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Name a').last);
      await tester.pumpAndSettle();
      // The first comment has the focus once the history has loaded.
      expect(
        find.descendant(
          of: find.byWidget(
            FocusManager.instance.primaryFocus!.context!.widget,
          ),
          matching: find.text('History 0', findRichText: true),
        ),
        findsOneWidget,
      );
      for (var i = 0; i < 8; i++) {
        await key(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(find.text('History 8', findRichText: true), findsOneWidget);
      final focused = FocusManager.instance.primaryFocus!.context!.widget;
      expect(
        find.descendant(
          of: find.byWidget(focused),
          matching: find.textContaining('History', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.byWidget(focused)).bottom,
        lessThanOrEqualTo(540),
      );
    });

    testWidgets('profile: a comment taller than the dialog is scrolled to '
        'its end before Down leaves it', (tester) async {
      final (server, _) = await show(
        tester,
        [c('a', '<p>First</p>')],
        profiles: true,
        size: const Size(960, 540),
      );
      final long = [for (var i = 0; i < 30; i++) '<p>Long $i</p>'].join();
      server.profiles = (request) async => ok({
        'success': true,
        'data': {
          'user': {
            'uuid': 'user-Name a',
            'name': 'Name a',
            'username': 'na',
            'is_moderator': false,
            'comments_count': 2,
          },
          'comments': [
            for (final (i, body) in [long, '<p>After</p>'].indexed)
              {
                ...FakeComment(
                  'h$i',
                  'Name a',
                  body,
                  age: const Duration(hours: 2),
                ).json(now),
                'replies_count': null,
                'topic': {'identifier': 't', 'title': 'Topic', 'url': null},
                'url': null,
              },
          ],
        },
        'meta': {'next_cursor': null, 'has_more': false, 'total': 2},
      });
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.select);
      await tester.tap(find.bySemanticsLabel('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Name a').last);
      await tester.pumpAndSettle();
      final first = FocusManager.instance.primaryFocus!;
      bool shows(String text) {
        final rect = tester.getRect(find.text(text, findRichText: true).first);
        return rect.top >= 0 && rect.bottom <= 540;
      }

      var presses = 0;
      var endShown = false;
      while (FocusManager.instance.primaryFocus == first && presses < 20) {
        endShown = shows('Long 29');
        await key(tester, LogicalKeyboardKey.arrowDown);
        presses++;
      }
      // Its last line was on screen before the focus left it.
      expect(endShown, isTrue);
      expect(presses, greaterThan(1));
      expect(shows('After'), isTrue);
      // And back up, through it to its start.
      for (var i = 0; i < 20; i++) {
        await key(tester, LogicalKeyboardKey.arrowUp);
        if (shows('Long 0')) break;
      }
      expect(shows('Long 0'), isTrue);
    });
  });

  group('focus memory', () {
    http.Response ok(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json'},
    );

    Finder focusedText(String text) => find.descendant(
      of: find.byWidget(FocusManager.instance.primaryFocus!.context!.widget),
      matching: find.text(text),
    );

    String? focusedLabel() {
      final widget = FocusManager.instance.primaryFocus!.context!.widget;
      return find
          .ancestor(of: find.byWidget(widget), matching: find.byType(Semantics))
          .evaluate()
          .map((e) => (e.widget as Semantics).properties.label)
          .whereType<String>()
          .firstOrNull;
    }

    testWidgets('the action row returns to its last button, even after a '
        'sideways press and a long walk through replies of mixed heights', (
      tester,
    ) async {
      await show(tester, [
        c(
          'a',
          '<p>First</p>',
          replies: [
            for (var i = 0; i < 12; i++)
              c(
                'r$i',
                '<p>${List.filled(i.isOdd ? 12 : 1, 'Reply $i').join(' ')}</p>',
              ),
          ],
        ),
      ], size: const Size(960, 540));
      await downTo(tester, 'a');
      await key(tester, LogicalKeyboardKey.select);
      await key(tester, LogicalKeyboardKey.arrowRight);
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedLabel(), 'Reply');
      for (var i = 0; i < 8; i++) {
        await key(tester, LogicalKeyboardKey.arrowDown);
        // Nothing focused under the opened view's title, nor past the end.
        final rect = FocusManager.instance.primaryFocus!.rect;
        expect(rect.top, greaterThanOrEqualTo(remoteTitleHeight - 0.5));
        expect(rect.bottom, lessThanOrEqualTo(540.5));
      }
      expect(cardFocusOf(tester, 'r7')!.hasPrimaryFocus, isTrue);
      // Wipes Flutter's own undo of the last moves.
      await key(tester, LogicalKeyboardKey.arrowLeft);
      for (var i = 0; i < 8; i++) {
        await key(tester, LogicalKeyboardKey.arrowUp);
        final rect = FocusManager.instance.primaryFocus!.rect;
        expect(rect.top, greaterThanOrEqualTo(remoteTitleHeight - 0.5));
      }
      expect(focusedLabel(), 'Reply');
    });

    for (final rtl in [false, true]) {
      testWidgets('likes tabs (${rtl ? 'RTL' : 'LTR'}): a focused tab opens '
          'its list, sideways never reaches ✕, and coming back up lands on '
          'the open tab', (tester) async {
        final (server, _) = await show(
          tester,
          [
            FakeComment(
              'a',
              'Name a',
              '<p>First</p>',
              age: const Duration(hours: 1),
              up: 3,
              down: 3,
            ),
          ],
          profiles: true,
          size: const Size(960, 540),
          rtl: rtl,
        );
        server.override = (request) async {
          final up = request.url.queryParameters['value'] == '1';
          return ok({
            'success': true,
            'data': [
              for (var i = 0; i < 3; i++)
                {
                  'uuid': '${up ? 'u' : 'd'}$i',
                  'name': '${up ? 'Liker' : 'Disliker'} $i',
                  'username': null,
                  'is_moderator': false,
                },
            ],
            'meta': {'next_cursor': null, 'has_more': false},
          });
        };
        await downTo(tester, 'a');
        await key(tester, LogicalKeyboardKey.select);
        await tester.tap(
          find.bySemanticsLabel(rtl ? 'More options' : 'More options'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Votes'));
        await tester.pumpAndSettle();
        final tabs = tester.widget<TabBar>(find.byType(TabBar)).controller!;
        final back = rtl
            ? LogicalKeyboardKey.arrowRight
            : LogicalKeyboardKey.arrowLeft;
        final next = rtl
            ? LogicalKeyboardKey.arrowLeft
            : LogicalKeyboardKey.arrowRight;
        FocusNode focus() => FocusManager.instance.primaryFocus!;
        final likes = focus();
        expect(tabs.index, 0);
        // Before the first tab: stays.
        await key(tester, back);
        expect(focus(), likes);
        await key(tester, next);
        final dislikes = focus();
        expect(dislikes, isNot(likes));
        expect(tabs.index, 1);
        expect(find.text('Disliker 0'), findsOneWidget);
        // Past the last tab: stays.
        await key(tester, next);
        expect(focus(), dislikes);
        await key(tester, LogicalKeyboardKey.arrowDown);
        expect(focusedText('Disliker 0'), findsOneWidget);
        await key(tester, LogicalKeyboardKey.arrowDown);
        // Sideways on a person: stays in that list.
        await key(tester, next);
        await key(tester, back);
        expect(focusedText('Disliker 1'), findsOneWidget);
        expect(tabs.index, 1);
        await key(tester, LogicalKeyboardKey.arrowUp);
        await key(tester, LogicalKeyboardKey.arrowUp);
        expect(focus(), dislikes);
        // Nothing above the tabs: no close button with a remote.
        await key(tester, LogicalKeyboardKey.arrowUp);
        expect(focus(), dislikes);
      });
    }

    testWidgets('after a sort change Down starts from the first comment', (
      tester,
    ) async {
      await show(tester, [
        FakeComment(
          'old',
          'Name old',
          '<p>Old</p>',
          age: const Duration(days: 2),
          up: 9,
        ),
        FakeComment(
          'new',
          'Name new',
          '<p>New</p>',
          age: const Duration(hours: 1),
        ),
        FakeComment(
          'mid',
          'Name mid',
          '<p>Mid</p>',
          age: const Duration(hours: 5),
          up: 1,
        ),
      ]);
      await downTo(tester, 'mid');
      await key(tester, LogicalKeyboardKey.arrowDown);
      // Up to the sort chip.
      for (var i = 0; i < 6; i++) {
        if (focusedLabel()?.startsWith('Sort') ?? false) break;
        await key(tester, LogicalKeyboardKey.arrowUp);
      }
      expect(focusedLabel(), startsWith('Sort'));
      await key(tester, LogicalKeyboardKey.select);
      final order = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .toList();
      final other = ['Newest', 'Oldest'].firstWhere(order.contains);
      await tester.tap(find.text(other));
      await tester.pumpAndSettle();
      expect(focusedLabel(), startsWith('Sort'));
      final first = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .firstWhere((t) => t != null && t.startsWith('Name '))!;
      for (var i = 0; i < 4; i++) {
        if (FocusManager.instance.primaryFocus?.debugLabel == 'comment card') {
          break;
        }
        await key(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(cardFocusOf(tester, first.substring(5))!.hasPrimaryFocus, isTrue);
    });
  });

  group('focused buttons take the focus colours', () {
    const host = (fill: Color(0xFF1D4ED8), on: Color(0xFFFFFFFF));
    final styles = <String, (CommentsStyle, Color, Color)>{
      'light defaults': (
        const CommentsStyle.light(),
        const CommentsStyle.light().focusFill,
        const CommentsStyle.light().onFocusFill,
      ),
      'dark defaults': (
        const CommentsStyle.dark(),
        const CommentsStyle.dark().focusFill,
        const CommentsStyle.dark().onFocusFill,
      ),
      'host pair': (
        const CommentsStyle.dark(
          focusFill: Color(0xFF1D4ED8),
          onFocusFill: Color(0xFFFFFFFF),
        ),
        host.fill,
        host.on,
      ),
    };

    for (final MapEntry(key: name, value: (style, fill, on))
        in styles.entries) {
      testWidgets('dialog buttons rest on one quiet fill; only the focused '
          'one is coloured, red for Delete ($name)', (tester) async {
        await show(tester, [mine('a', '<p>Mine</p>')], style: style);
        await downTo(tester, 'a', text: 'Mine');
        await key(tester, LogicalKeyboardKey.select);
        await tester.tap(find.bySemanticsLabel('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        // A key press: the fills are for a remote's focus, not a tap's.
        await key(tester, LogicalKeyboardKey.shiftLeft);
        final sheet = style.sheetStyle;
        ButtonStyle styleOf(String label) => tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text(label).last,
                matching: find.byType(FilledButton),
              ),
            )
            .style!;
        const focused = {WidgetState.focused};
        const rest = <WidgetState>{};
        final cancel = styleOf('Cancel');
        final delete = styleOf('Delete');
        expect(
          cancel.backgroundColor!.resolve(rest),
          delete.backgroundColor!.resolve(rest),
        );
        expect(cancel.foregroundColor!.resolve(rest), sheet.titleStyle.color);
        expect(delete.foregroundColor!.resolve(rest), sheet.danger);
        expect(cancel.backgroundColor!.resolve(focused), fill);
        expect(cancel.foregroundColor!.resolve(focused), on);
        expect(delete.backgroundColor!.resolve(focused), sheet.danger);
        expect(delete.foregroundColor!.resolve(focused), sheet.onDanger);
        expect(cancel.side?.resolve(rest), anyOf(isNull, BorderSide.none));
      });

      testWidgets('the composer bar and the account button ($name)', (
        tester,
      ) async {
        await show(tester, [c('a', '<p>First</p>')], style: style);
        await key(tester, LogicalKeyboardKey.arrowDown);
        bool focusIn(Finder f) => find
            .descendant(
              of: f,
              matching: find.byWidget(
                FocusManager.instance.primaryFocus!.context!.widget,
              ),
            )
            .evaluate()
            .isNotEmpty;
        final account = find
            .ancestor(of: find.text('Sam'), matching: find.byType(InkWell))
            .first;
        // Up to the composer's bar: its field fills.
        await key(tester, LogicalKeyboardKey.arrowUp);
        final bar = find.byKey(const ValueKey('composer-collapsed'));
        expect(focusIn(bar), isTrue);
        expect(
          find.descendant(
            of: bar,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).color == fill,
            ),
          ),
          findsOneWidget,
        );
        // Up to the header row, then along it.
        await key(tester, LogicalKeyboardKey.arrowUp);
        for (final k in [
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowRight,
        ]) {
          if (focusIn(account)) break;
          await key(tester, k);
        }
        expect(focusIn(account), isTrue);
        final box = tester.widget<DecoratedBox>(
          find.ancestor(of: account, matching: find.byType(DecoratedBox)).first,
        );
        expect((box.decoration as ShapeDecoration).color, fill);
        expect(tester.widget<Text>(find.text('Sam')).style!.color, on);
      });

      testWidgets('the sort chip ($name)', (tester) async {
        await show(tester, [c('a', '<p>First</p>')], style: style);
        final chip = find.bySemanticsLabel(RegExp('^Sort'));
        final before = tester.getRect(chip);
        // The first comment takes the focus; the header is above it.
        await key(tester, LogicalKeyboardKey.arrowDown);
        expect(cardFocusOf(tester, 'a')!.hasPrimaryFocus, isTrue);
        bool onChip() => find
            .descendant(
              of: chip,
              matching: find.byWidget(
                FocusManager.instance.primaryFocus!.context!.widget,
              ),
            )
            .evaluate()
            .isNotEmpty;
        // Past the composer's bar.
        for (var i = 0; i < 3 && !onChip(); i++) {
          await key(tester, LogicalKeyboardKey.arrowUp);
        }
        expect(
          find.descendant(
            of: chip,
            matching: find.byWidget(
              FocusManager.instance.primaryFocus!.context!.widget,
            ),
          ),
          findsOneWidget,
        );
        // The bigger fill is drawn outside the button: the header keeps its
        // size.
        expect(tester.getRect(chip), before);
        final filter = tester.widget<ColorFiltered>(
          find.descendant(of: chip, matching: find.byType(ColorFiltered)),
        );
        expect(filter.colorFilter, ColorFilter.mode(on, BlendMode.srcIn));
        // Still works: OK opens the sort menu.
        final barriers = find.byType(ModalBarrier).evaluate().length;
        await key(tester, LogicalKeyboardKey.select);
        expect(
          find.byType(ModalBarrier).evaluate().length,
          greaterThan(barriers),
        );
      });
    }

    testWidgets('without a remote nothing is filtered or restyled', (
      tester,
    ) async {
      await show(tester, [c('a', '<p>First</p>')], remote: false);
      expect(find.byType(ColorFiltered), findsNothing);
      for (final button in tester.widgetList<ButtonStyleButton>(
        find.byWidgetPredicate((w) => w is ButtonStyleButton),
      )) {
        expect(
          button.style?.backgroundColor?.resolve({WidgetState.focused}),
          isNot(const CommentsStyle.light().focusFill),
        );
      }
    });
  });

  group('deleting with a remote', () {
    bool focusedOn(WidgetTester tester, String label) =>
        Focus.of(tester.element(find.text(label).last)).hasPrimaryFocus;

    Future<void> confirmFromOpened(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
    }

    testWidgets('the confirmation: Cancel then Delete side by side, at one '
        'width, Cancel focused first', (tester) async {
      await show(tester, [mine('a', '<p>Mine</p>')]);
      await downTo(tester, 'a', text: 'Mine');
      await key(tester, LogicalKeyboardKey.select);
      await confirmFromOpened(tester);
      final cancel = tester.getRect(
        find.ancestor(
          of: find.text('Cancel'),
          matching: find.byType(FilledButton),
        ),
      );
      final delete = tester.getRect(
        find.byKey(const ValueKey('confirm-delete')),
      );
      expect(cancel.top, delete.top);
      expect(cancel.width, moreOrLessEquals(delete.width, epsilon: 0.5));
      expect(delete.left - cancel.right, moreOrLessEquals(8, epsilon: 0.5));
      expect(focusedOn(tester, 'Cancel'), isTrue);
      // A second OK on Cancel deletes nothing.
      await key(tester, LogicalKeyboardKey.select);
      expect(find.text('Mine'), findsWidgets);
    });

    testWidgets('a deleted comment closes, and its card in the list takes '
        'the focus', (tester) async {
      final (_, controller) = await show(tester, [
        c('x', '<p>Before</p>'),
        mine('a', '<p>Mine</p>'),
        c('b', '<p>After</p>'),
      ]);
      await downTo(tester, 'a', text: 'Mine');
      await key(tester, LogicalKeyboardKey.select);
      await confirmFromOpened(tester);
      await key(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedOn(tester, 'Delete'), isTrue);
      await key(tester, LogicalKeyboardKey.select);
      expect(controller.roots[1].comment.isDeleted, isTrue);
      expect(find.text('This comment is deleted'), findsOneWidget);
      expect(
        cardFocusOf(
          tester,
          'a',
          text: 'This comment is deleted',
        )?.hasPrimaryFocus,
        isTrue,
      );
      expect(cardFocusOf(tester, 'x'), isNotNull, reason: 'back in the list');
    });

    testWidgets(
      'a deleted reply closes, and its card in the view of its parent '
      'takes the focus',
      (tester) async {
        final (_, controller) = await show(tester, [
          c('p', '<p>Parent</p>', replies: [mine('r', '<p>My reply</p>')]),
        ]);
        await downTo(tester, 'p');
        await key(tester, LogicalKeyboardKey.select);
        for (var i = 0; i < 6; i++) {
          if (cardFocusOf(tester, 'r', text: 'My reply')?.hasPrimaryFocus ??
              false) {
            break;
          }
          await key(tester, LogicalKeyboardKey.arrowDown);
        }
        expect(
          cardFocusOf(tester, 'r', text: 'My reply')?.hasPrimaryFocus,
          isTrue,
        );
        await key(tester, LogicalKeyboardKey.select);
        await confirmFromOpened(tester);
        await key(tester, LogicalKeyboardKey.arrowRight);
        await key(tester, LogicalKeyboardKey.select);
        expect(
          controller.roots.single.replies.single.comment.isDeleted,
          isTrue,
        );
        expect(
          cardFocusOf(
            tester,
            'r',
            text: 'This comment is deleted',
          )?.hasPrimaryFocus,
          isTrue,
        );
        // The parent is still the open comment, not a card in the list.
        expect(cardFocusOf(tester, 'p'), isNull);
        expect(find.text('Parent'), findsOneWidget);
      },
    );
  });

  group('the button radius from the host', () {
    OutlinedBorder? shapeOf(WidgetTester tester, Finder button) => tester
        .widget<ButtonStyleButton>(button)
        .style!
        .shape!
        .resolve(const {});

    for (final remote in [false, true]) {
      testWidgets('dialog buttons follow it; pills without it '
          '(${remote ? 'remote' : 'touch'})', (tester) async {
        for (final radius in [null, 12.0]) {
          await show(
            tester,
            [mine('a', '<p>Mine</p>')],
            remote: remote,
            style: CommentsStyle.light(buttonRadius: radius),
          );
          if (remote) {
            await downTo(tester, 'a', text: 'Mine');
            await key(tester, LogicalKeyboardKey.select);
          }
          await tester.tap(find.bySemanticsLabel('More options').first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Delete'));
          await tester.pumpAndSettle();
          final shape = shapeOf(
            tester,
            find.descendant(
              of: find.byKey(const ValueKey('confirm-delete')),
              matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
            ),
          );
          if (radius == null) {
            expect(shape, isA<StadiumBorder>());
          } else {
            expect(
              shape,
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius),
              ),
            );
          }
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  });
}
