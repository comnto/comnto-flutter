// Images in the composer: the picker and the image work are stand-ins here; the
// real pipeline is in image_prepare_test.dart.
import 'dart:async';
import 'dart:typed_data';

import 'package:comnto/src/data/models.dart';
import 'package:comnto/src/editor/toolbar.dart';
import 'package:comnto/src/rendering/comment_body.dart' show FitImage;
import 'package:comnto/src/state/comments_controller.dart';
import 'package:comnto/src/uploads/comment_uploads.dart';
import 'package:comnto/src/widgets/comments_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show ChangeSource, QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../data/fixtures.dart';
import '../widgets/fake_server.dart';

final now = DateTime.utc(2026, 11, 6, 12);

const _mib2 = 2 * 1024 * 1024;

FakeServer site({bool imagesAllowed = true, int maxImages = 3}) => FakeServer(
  [],
  now: now,
  imagesAllowed: imagesAllowed,
  maxImages: maxImages,
  maxImageBytes: _mib2,
);

void main() {
  final picks = <int>[];
  var prepared = 0;
  var toPick = 1;

  setUp(() {
    picks.clear();
    prepared = 0;
    toPick = 1;
    debugCommentImagePicker = (limit) async {
      picks.add(limit);
      return [for (var n = 0; n < toPick; n++) () async => Uint8List(2048)];
    };
    debugCommentImagePreparer = (source, maxBytes) async {
      prepared++;
      return source;
    };
  });

  tearDown(() {
    debugCommentImagePicker = null;
    debugCommentImagePreparer = null;
  });

  Future<(FakeServer, CommentsController)> pump(
    WidgetTester tester, {
    FakeServer? server,
    bool allowImages = true,
  }) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = server ?? site();
    final client = fake.client(tokens: MemoryTokenStore.of('token'));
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
            allowImages: allowImages,
            now: () => now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('composer-collapsed')));
    await tester.pumpAndSettle();
    return (fake, controller);
  }

  Finder imageButton() => find.byKey(const ValueKey(ComposerTool.image));
  bool canPost(WidgetTester tester) =>
      tester
          .widget<IconButton>(find.byKey(const ValueKey('composer-send')))
          .onPressed !=
      null;

  Future<void> pick(WidgetTester tester) async {
    await tester.tap(imageButton());
    await tester.pumpAndSettle();
  }

  void write(CommentsController c, String text) {
    final editor = c.topDraft.editor;
    final at = editor.document.length - 1;
    editor.replaceText(
      at,
      0,
      text,
      TextSelection.collapsed(offset: at + text.length),
    );
  }

  group('the image button', () {
    testWidgets('follows the site', (tester) async {
      await pump(tester, server: site(imagesAllowed: false));
      expect(imageButton(), findsNothing);
    });

    testWidgets('and the host can only take it away', (tester) async {
      await pump(tester, allowImages: false);
      expect(imageButton(), findsNothing);
    });

    testWidgets('asks the gallery for what still fits', (tester) async {
      await pump(tester);
      await pick(tester);
      expect(picks, [3]);
      await pick(tester);
      expect(picks, [3, 2]);
    });
  });

  testWidgets(
    'blocks Post until it is in, then sends it as the server stores',
    (tester) async {
      final (server, c) = await pump(tester);
      final answer = Completer<void>();
      server.holdUploads = answer.future;
      write(c, 'Look');
      await tester.tap(imageButton());
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(c.topDraft.images.blocksPost, isTrue);
      expect(canPost(tester), isFalse);
      expect(
        find.text('Please wait for the image to finish uploading.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Remove image'), findsOneWidget);

      answer.complete();
      await tester.pumpAndSettle();
      expect(canPost(tester), isTrue);
      expect(
        find.text('Please wait for the image to finish uploading.'),
        findsNothing,
      );

      // Raw bytes, the gate's parent, never a bearer.
      expect(server.uploads.single, hasLength(2048));
      expect(server.uploadQueries.single['parent'], isNotNull);
      expect(server.uploadBearers.single, isNull);

      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pumpAndSettle();
      expect(
        server.posts.single['body'],
        // A paragraph of its own, as the web editor sends an upload.
        '<p>Look</p><p><a href="https://img.test/1/original.jpg" '
        'target="_blank" rel="noopener noreferrer nofollow">'
        '<img src="https://img.test/1/medium.webp" alt="" /></a></p>',
      );
    },
  );

  testWidgets('with no medium copy, the original shows', (tester) async {
    final (server, c) = await pump(tester);
    server.originalOnly = true;
    await pick(tester);
    expect(
      c.topDraft.body.html,
      contains('<img src="https://img.test/1/original.jpg"'),
    );
  });

  testWidgets('an image alone can be posted', (tester) async {
    final (server, c) = await pump(tester);
    await pick(tester);
    expect(c.topDraft.isEmpty, isFalse);
    expect(c.topDraft.canPost, isTrue);
    expect(canPost(tester), isTrue);
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await tester.pumpAndSettle();
    expect(server.posts, hasLength(1));
  });

  testWidgets('progress shows per image', (tester) async {
    final file = Completer<Uint8List>();
    debugCommentImagePicker = (limit) async => [() => file.future];
    final (server, c) = await pump(tester);
    final answer = Completer<void>();
    server.holdUploads = answer.future;

    final seen = <double?>[];
    await tester.tap(imageButton());
    await tester.pump();
    final job = c.topDraft.uploads.job('u0')!;
    job.addListener(() {
      if (job.stage == UploadStage.uploading) seen.add(job.progress);
    });
    file.complete(Uint8List(256 * 1024));
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }

    // The bytes went out in steps; then the ring waits for the server.
    expect(seen.whereType<double>().where((v) => v > 0 && v < 1), isNotEmpty);
    expect(seen.last, isNull);
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value,
      isNull,
    );

    answer.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('removing it cancels the upload and frees Post', (tester) async {
    final (server, c) = await pump(tester);
    final answer = Completer<void>();
    server.holdUploads = answer.future;
    write(c, 'Look');
    await tester.tap(imageButton());
    await tester.pump();
    await tester.pump();
    expect(canPost(tester), isFalse);
    // The editor scrolls to the new row.
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byTooltip('Remove image'));
    await tester.pump();
    expect(canPost(tester), isTrue);
    expect(c.topDraft.body.html, '<p>Look</p>');
    expect(c.topDraft.images.count, 0);

    answer.complete();
    await tester.pumpAndSettle();
    expect(c.topDraft.body.html, '<p>Look</p>');
  });

  testWidgets('an uploaded image can be removed before sending', (
    tester,
  ) async {
    final (_, c) = await pump(tester);
    write(c, 'Look');
    await pick(tester);
    expect(c.topDraft.body.imageCount, 1);

    await tester.tap(find.byTooltip('Remove image'));
    await tester.pump();
    expect(c.topDraft.body.imageCount, 0);
    expect(c.topDraft.body.html, '<p>Look</p>');
  });

  testWidgets('a failure blocks Post and retries without preparing again', (
    tester,
  ) async {
    final (server, c) = await pump(tester);
    server.uploadError = (500, 'internal_error');
    write(c, 'Look');
    await pick(tester);
    expect(canPost(tester), isFalse);
    expect(
      find.text('An image failed to upload. Remove it to post your comment.'),
      findsOneWidget,
    );
    expect(prepared, 1);

    server.uploadError = null;
    await tester.tap(find.byTooltip('Try uploading again'));
    await tester.pumpAndSettle();
    expect(prepared, 1);
    expect(server.uploads, hasLength(2));
    expect(canPost(tester), isTrue);
    expect(c.topDraft.body.imageCount, 1);
    expect(find.textContaining('failed to upload'), findsNothing);
  });

  group('says why, by the error code', () {
    for (final (status, code, text, retry) in const [
      (429, 'rate_limited', 'moment', true),
      (400, 'image_too_large', 'too large (limit 2 MB)', false),
      (400, 'unsupported_file_type', "isn't supported", false),
      (403, 'images_disabled', "doesn't accept images", false),
    ]) {
      testWidgets(code, (tester) async {
        final (server, _) = await pump(tester);
        server.uploadError = (status, code);
        await pick(tester);
        expect(find.textContaining(text), findsOneWidget);
        expect(
          find.byTooltip('Try uploading again'),
          retry ? findsOneWidget : findsNothing,
        );
        expect(find.byTooltip('Remove image'), findsOneWidget);
      });
    }

    testWidgets('a connection that stalls counts as a network failure', (
      tester,
    ) async {
      final (server, _) = await pump(tester);
      server.holdUploads = Completer<void>().future;
      await tester.tap(imageButton());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
      expect(find.byTooltip('Try uploading again'), findsOneWidget);
    });
  });

  group('the limit', () {
    testWidgets('extra images are left out, and it says so', (tester) async {
      final (_, c) = await pump(tester, server: site(maxImages: 2));
      toPick = 3;
      await pick(tester);
      expect(c.topDraft.body.imageCount, 2);
      expect(
        find.text("You've reached the maximum images per comment (2)."),
        findsOneWidget,
      );
    });

    testWidgets('at the limit the gallery does not open', (tester) async {
      await pump(tester, server: site(maxImages: 1));
      await pick(tester);
      expect(picks, [1]);
      await pick(tester);
      expect(picks, [1]);
      expect(
        find.text("You've reached the maximum images per comment (1)."),
        findsOneWidget,
      );
    });
  });

  testWidgets('three go at once; the rest wait their turn', (tester) async {
    final (server, c) = await pump(tester, server: site(maxImages: 5));
    final answer = Completer<void>();
    server.holdUploads = answer.future;
    toPick = 5;
    await tester.tap(imageButton());
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(server.uploads, hasLength(3));
    expect(c.topDraft.images.count, 5);

    answer.complete();
    await tester.pumpAndSettle();
    expect(server.uploads, hasLength(5));
    expect(c.topDraft.body.imageCount, 5);
    expect(c.topDraft.images.blocksPost, isFalse);
  });

  testWidgets(
    'discarding the draft drops the images and the uploads',
    (tester) async {
      final (server, c) = await pump(tester);
      final answer = Completer<void>();
      server.holdUploads = answer.future;
      await tester.tap(imageButton());
      await tester.pump();
      await tester.pump();
      c.topDraft.discard();
      await tester.pumpAndSettle();
      expect(c.topDraft.images.count, 0);
      expect(c.topDraft.images.blocksPost, isFalse);
      answer.complete();
      await tester.pumpAndSettle();
      expect(c.topDraft.body.isEmpty, isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('the uploads survive the composer leaving the screen', (
    tester,
  ) async {
    final (server, c) = await pump(tester);
    final answer = Completer<void>();
    server.holdUploads = answer.future;
    await tester.tap(imageButton());
    await tester.pump();
    await tester.pump();
    await c.setSort(CommentSort.oldest);
    await tester.pump();
    answer.complete();
    await tester.pumpAndSettle();
    expect(c.topDraft.body.imageCount, 1);
    expect(c.topDraft.images.blocksPost, isFalse);
  });

  group('an image is a row of its own', () {
    Future<void> typeAtCaret(CommentsController c, String text) async {
      final editor = c.topDraft.editor;
      final at = editor.selection.baseOffset;
      editor.replaceText(
        at,
        0,
        text,
        TextSelection.collapsed(offset: at + text.length),
      );
    }

    const a =
        '<a href="https://img.test/1/original.jpg" target="_blank" '
        'rel="noopener noreferrer nofollow">'
        '<img src="https://img.test/1/medium.webp" alt="" /></a>';

    testWidgets('it splits the line at the caret; text goes on after it', (
      tester,
    ) async {
      final (_, c) = await pump(tester);
      write(c, 'Hello world');
      final editor = c.topDraft.editor;
      editor.updateSelection(
        const TextSelection.collapsed(offset: 5),
        ChangeSource.local,
      );
      await pick(tester);
      await typeAtCaret(c, 'Then');
      expect(c.topDraft.body.html, '<p>Hello</p><p>$a</p><p>Then world</p>');

      // Removed, it takes its line with it.
      await tester.tap(find.byTooltip('Remove image'));
      await tester.pump();
      expect(c.topDraft.body.html, '<p>Hello</p><p>Then world</p>');
    });

    testWidgets('at the end of the text, the caret is on a new line under it', (
      tester,
    ) async {
      toPick = 2;
      final (server, c) = await pump(tester);
      write(c, 'Look');
      await pick(tester);
      await typeAtCaret(c, 'after');
      expect(
        c.topDraft.body.html,
        '<p>Look</p><p>$a</p><p>${a.replaceAll('/1/', '/2/')}</p><p>after</p>',
      );
      expect(server.uploads, hasLength(2));
    });

    testWidgets('shown at once, line wide, at most 200 high, from the file', (
      tester,
    ) async {
      final png = _png(400, 1200);
      debugCommentImagePicker = (limit) async => [() async => png];
      final (server, c) = await pump(tester);
      final answer = Completer<void>();
      server.holdUploads = answer.future;
      await tester.tap(imageButton());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      final row = find.byKey(const ValueKey('upload-u0'));
      expect(row, findsOneWidget);
      final shown = find.descendant(of: row, matching: find.byType(Image));
      expect(
        (tester.widget<Image>(shown).image as ResizeImage).imageProvider,
        isA<MemoryImage>().having((m) => m.bytes, 'bytes', same(png)),
      );
      // Decoding needs real time.
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(shown).image,
          tester.element(shown),
        ),
      );
      await tester.pump();
      final editor = tester.getSize(find.byType(QuillEditor));
      final size = tester.getSize(find.byType(FitImage));
      expect(tester.getSize(row).width, greaterThan(editor.width - 30));
      expect(size.height, lessThanOrEqualTo(200));
      // Its own shape: 1:3.
      expect(size.width, closeTo(size.height / 3, 1));
      // No file name or size.
      expect(find.textContaining('KB'), findsNothing);

      answer.complete();
      await tester.pumpAndSettle();
      // Done: the same bytes, not fetched from the image host.
      final done = tester.widget<Image>(
        find.descendant(
          of: find.byType(QuillEditor),
          matching: find.byType(Image),
        ),
      );
      expect(
        (done.image as ResizeImage).imageProvider,
        isA<MemoryImage>().having((m) => m.bytes, 'bytes', same(png)),
      );
    });
  });
}

/// A real PNG of [width] by [height], so the preview has a shape.
Uint8List _png(int width, int height) =>
    img.encodePng(img.Image(width: width, height: height));
