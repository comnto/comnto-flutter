// Edit and delete on one's own comment, from the ⋯ menu.
import 'package:comnto/src/editor/composer.dart';
import 'package:comnto/src/state/comments_controller.dart';
import 'package:comnto/src/widgets/comments_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import '../data/fixtures.dart';
import 'fake_server.dart';

final now = DateTime.utc(2026, 11, 6, 12);

FakeComment mine(String id, String body, {List<FakeComment>? replies}) =>
    FakeComment(
      id,
      'Sam',
      body,
      age: const Duration(hours: 1),
      authorId: 'u1',
      replies: replies,
    );

FakeComment theirs(String id) => FakeComment(
  id,
  'Other',
  '<p>Theirs $id</p>',
  age: const Duration(hours: 1),
);

void main() {
  Future<(FakeServer, CommentsController)> show(
    WidgetTester tester,
    List<FakeComment> roots, {
    bool signedIn = true,
    CommentsComposerPosition position = CommentsComposerPosition.above,
  }) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer(roots, now: now);
    final client = server.client(
      tokens: signedIn ? MemoryTokenStore.of('token') : null,
    );
    final controller = CommentsController(client: client, topic: 't');
    addTearDown(controller.dispose);
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComntoComments(
            client: client,
            topic: 't',
            controller: controller,
            composerPosition: position,
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (server, controller);
  }

  Finder more() => find.bySemanticsLabel('More options');

  Future<void> openMenu(WidgetTester tester, {int index = 0}) async {
    await tester.tap(more().at(index));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Edit and Delete on yours only; a guest sees neither', (
    tester,
  ) async {
    await show(tester, [mine('a', '<p>Mine</p>'), theirs('b')]);
    await openMenu(tester);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Report'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await openMenu(tester, index: 1);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Report'), findsOneWidget);
  });

  testWidgets('a guest has no Edit or Delete on comments with the same name', (
    tester,
  ) async {
    await show(tester, [mine('a', '<p>Mine</p>')], signedIn: false);
    await openMenu(tester);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('an own image-only comment has a menu: Edit and Delete', (
    tester,
  ) async {
    await show(tester, [mine('a', '<p><img src="https://i.test/m.jpg"></p>')]);
    await openMenu(tester);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  group('edit', () {
    testWidgets('opens in a sheet with the body; saving shows it, edited', (
      tester,
    ) async {
      final (server, controller) = await show(tester, [
        mine('a', '<p>Mine</p>'),
      ]);
      await openMenu(tester);
      await choose(tester, 'Edit');
      expect(find.text('Editing comment'), findsOneWidget);
      expect(find.byType(QuillEditor), findsOneWidget);
      final node = controller.roots.single;
      final draft = controller.editDraft(node);
      expect(draft.body.html, '<p>Mine</p>');
      expect(draft.isBlank, isTrue);
      // Not a guest, whatever the site allows.
      expect(draft.guestMode, isFalse);

      final at = draft.editor.document.length - 1;
      draft.editor.replaceText(
        at,
        0,
        ' changed',
        TextSelection.collapsed(offset: at + 8),
      );
      await tester.pump();
      // Send says Edit, as the web widget's button does.
      expect(find.byTooltip('Edit'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pumpAndSettle();

      expect(server.requests.last, startsWith('PUT /app/v1/'));
      expect(server.requests.last, contains('/comments/a?'));
      expect(server.writeBearers.single, 'Bearer token');
      expect(find.text('Editing comment'), findsNothing);
      expect(find.text('Mine changed'), findsOneWidget);
      expect(find.text('(edited)'), findsOneWidget);
      expect(node.comment.isEdited, isTrue);
    });

    testWidgets('closed unchanged, the draft goes; changed, it stays', (
      tester,
    ) async {
      final (_, controller) = await show(tester, [mine('a', '<p>Mine</p>')]);
      final node = controller.roots.single;
      await openMenu(tester);
      await choose(tester, 'Edit');
      final first = controller.editDraft(node);
      await tester.tap(find.byKey(const ValueKey('composer-edit-close')));
      await tester.pumpAndSettle();
      expect(find.text('Editing comment'), findsNothing);
      expect(first.isDisposed, isTrue);

      await openMenu(tester);
      await choose(tester, 'Edit');
      final second = controller.editDraft(node);
      expect(second, isNot(same(first)));
      second.editor.replaceText(
        0,
        0,
        'New ',
        const TextSelection.collapsed(offset: 4),
      );
      await tester.tap(find.byKey(const ValueKey('composer-edit-close')));
      await tester.pumpAndSettle();
      expect(second.isDisposed, isFalse);

      await openMenu(tester);
      await choose(tester, 'Edit');
      expect(controller.editDraft(node), same(second));
      expect(second.body.html, '<p>New Mine</p>');
      // The comment itself is unchanged until saved.
      expect(find.text('Mine'), findsOneWidget);
    });

    testWidgets('a refused edit stays open and says why', (tester) async {
      final (server, controller) = await show(tester, [
        mine('a', '<p>Mine</p>'),
      ]);
      server.writeError = (403, 'banned');
      await openMenu(tester);
      await choose(tester, 'Edit');
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pumpAndSettle();
      expect(find.text('Editing comment'), findsOneWidget);
      expect(controller.editDraft(controller.roots.single).error, isNotNull);
      expect(find.text('Mine'), findsWidgets);
    });

    testWidgets('the pinned composer keeps its own draft meanwhile', (
      tester,
    ) async {
      final (_, controller) = await show(tester, [
        mine('a', '<p>Mine</p>'),
      ], position: CommentsComposerPosition.bottom);
      final top = controller.topDraft;
      top.editor.replaceText(
        0,
        0,
        'Draft',
        const TextSelection.collapsed(offset: 5),
      );
      await openMenu(tester);
      await choose(tester, 'Edit');
      expect(find.byType(CommentComposer), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('composer-send')).last);
      await tester.pumpAndSettle();
      expect(top.body.html, '<p>Draft</p>');
    });
  });

  group('delete', () {
    testWidgets('asks first; Cancel keeps it', (tester) async {
      final (server, _) = await show(tester, [mine('a', '<p>Mine</p>')]);
      await openMenu(tester);
      await choose(tester, 'Delete');
      expect(find.text('Are you sure?'), findsOneWidget);
      await choose(tester, 'Cancel');
      expect(server.requests.where((r) => r.startsWith('DELETE')), isEmpty);
      expect(find.text('Mine'), findsOneWidget);
    });

    testWidgets('Delete leaves "This comment is deleted" and its replies', (
      tester,
    ) async {
      final (server, controller) = await show(tester, [
        mine('a', '<p>Mine</p>', replies: [theirs('r')]),
      ]);
      final total = controller.total;
      await openMenu(tester);
      await choose(tester, 'Delete');
      await tester.tap(find.byKey(const ValueKey('confirm-delete')));
      await tester.pumpAndSettle();
      expect(server.requests.last, startsWith('DELETE /app/v1/'));
      expect(server.requests.last, contains('/comments/a?'));
      expect(find.text('Mine'), findsNothing);
      expect(find.text('This comment is deleted'), findsOneWidget);
      final node = controller.roots.single;
      expect(node.comment.isDeleted, isTrue);
      expect(node.repliesCount, 1);
      // As in the web widget, the count stays.
      expect(controller.total, total);
    });

    testWidgets('a refused delete says so under the comment', (tester) async {
      final (server, controller) = await show(tester, [
        mine('a', '<p>Mine</p>'),
      ]);
      server.writeError = (500, 'internal_error');
      await openMenu(tester);
      await choose(tester, 'Delete');
      await tester.tap(find.byKey(const ValueKey('confirm-delete')));
      await tester.pumpAndSettle();
      expect(find.text('Mine'), findsOneWidget);
      expect(controller.roots.single.failure?.kind, ActionKind.delete);
      expect(find.text('Something went wrong'), findsOne);
      await tester.pump(const Duration(seconds: 7));
      expect(controller.roots.single.failure, isNull);
    });
  });
}
