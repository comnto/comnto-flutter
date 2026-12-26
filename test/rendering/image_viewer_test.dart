import 'dart:async';

import 'package:comnto/src/rendering/document.dart';
import 'package:comnto/src/rendering/image_saver.dart';
import 'package:comnto/src/rendering/image_viewer.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ImageInline image(int n) => ImageInline(
  src: Uri.parse('https://i.example/$n-medium.jpg'),
  original: Uri.parse('https://i.example/$n.jpg'),
);

Future<void> openViewer(
  WidgetTester tester, {
  int count = 3,
  int index = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showCommentImageViewer(context, [
            for (var n = 0; n < count; n++) image(n),
          ], index),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder get viewer => find.byType(CommentImageViewer);

/// An image whose pixels arrive when the test says so.
class ManualImage extends ImageProvider<ManualImage> {
  final info = Completer<ImageInfo>();

  @override
  Future<ManualImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ManualImage key, ImageDecoderCallback _) =>
      OneFrameImageStreamCompleter(info.future);
}

double scale(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!
    .value
    .getMaxScaleOnAxis();

Future<void> doubleTap(WidgetTester tester) async {
  final center = tester.getCenter(find.byType(InteractiveViewer));
  await tester.tapAt(center);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(center);
  await tester.pumpAndSettle();
}

void main() {
  group('save', saveTests);
  testWidgets('opens at the tapped image and closes with the button', (
    tester,
  ) async {
    await openViewer(tester);
    expect(viewer, findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Image 2 of 3'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(viewer, findsNothing);
  });

  testWidgets('a single image has no counter', (tester) async {
    await openViewer(tester, count: 1, index: 0);
    expect(find.textContaining('/'), findsNothing);
  });

  testWidgets('swipes between the images of the comment', (tester) async {
    await openViewer(tester);
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget); // the last one

    await tester.fling(find.byType(PageView), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('dragging down closes; a short drag springs back', (
    tester,
  ) async {
    await openViewer(tester);
    await tester.timedDrag(
      find.byType(PageView),
      const Offset(0, 60),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(viewer, findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(viewer, findsNothing);
  });

  testWidgets('dragging up closes too; the image follows, the black fades', (
    tester,
  ) async {
    await openViewer(tester);
    double offset() => tester
        .widget<Transform>(find.byType(Transform).first)
        .transform
        .getTranslation()
        .y;
    double black() => tester
        .widget<Material>(
          // The black backdrop around the pages.
          find.byWidgetPredicate((w) => w is Material && w.child is Stack),
        )
        .color!
        .a;

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await gesture.moveBy(const Offset(0, -20));
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(offset(), lessThanOrEqualTo(-60));
    expect(black(), inExclusiveRange(0, 1));
    // Released short of the distance: back to the middle.
    await gesture.up();
    await tester.pumpAndSettle();
    expect(viewer, findsOneWidget);
    expect(offset(), 0);
    expect(black(), 1);

    await tester.drag(find.byType(PageView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(viewer, findsNothing);
  });

  testWidgets('a quick flick up or down closes', (tester) async {
    await openViewer(tester);
    await tester.fling(find.byType(PageView), const Offset(0, -60), 1500);
    await tester.pumpAndSettle();
    expect(viewer, findsNothing);
  });

  testWidgets('double tap zooms; zoomed, swipes pan instead of paging', (
    tester,
  ) async {
    await openViewer(tester);
    expect(scale(tester), 1);

    await doubleTap(tester);
    expect(scale(tester), closeTo(2.5, 0.01));

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    // Nor does a drag down close it.
    await tester.drag(find.byType(PageView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(viewer, findsOneWidget);

    await doubleTap(tester);
    expect(scale(tester), closeTo(1, 0.01));
  });

  for (final (name, axis) in [
    ('up and down', const Offset(0, 1)),
    ('sideways', const Offset(1, 0)),
  ]) {
    testWidgets('a pinch $name zooms; it neither closes nor pages', (
      tester,
    ) async {
      await openViewer(tester);
      final center = tester.getCenter(find.byType(InteractiveViewer));
      final a = await tester.startGesture(center - axis * 20, pointer: 1);
      await tester.pump();
      final b = await tester.startGesture(center + axis * 20, pointer: 2);
      await tester.pump();
      // Fingers never move evenly: one mostly stays, the other spreads.
      for (var i = 0; i < 8; i++) {
        await a.moveBy(-axis * 3);
        await b.moveBy(axis * 15);
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(scale(tester), greaterThan(1.5));
      expect(viewer, findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(
        tester
            .widget<Transform>(find.byType(Transform).first)
            .transform
            .getTranslation()
            .y,
        0,
      );
    });
  }

  group('remote', () {
    /// The viewer under a remote, its thumbnails `width`×`height`.
    Future<void> openRemote(
      WidgetTester tester, {
      int count = 3,
      int index = 1,
      int width = 400,
      int height = 300,
      TextDirection direction = TextDirection.ltr,
    }) async {
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final picture = (await tester.runAsync(
        () => createTestImage(width: width, height: height),
      ))!;
      ImageProvider thumb() =>
          ManualImage()..info.complete(ImageInfo(image: picture.clone()));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(navigationMode: NavigationMode.directional),
            child: Directionality(textDirection: direction, child: child!),
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                PageRouteBuilder<void>(
                  opaque: false,
                  pageBuilder: (_, _, _) => CommentImageViewer(
                    images: [for (var n = 0; n < count; n++) image(n)],
                    initialIndex: index,
                    strings: ComntoStrings.forLanguage('en'),
                    thumbnailFor: (_) => thumb(),
                    imageFor: (_) => thumb(),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    Matrix4 transform(WidgetTester tester) => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!
        .value;

    testWidgets('no buttons to reach; OK zooms, arrows pan to the edge, Back '
        'zooms out and then closes', (tester) async {
      // 400×300 in a 960×540 screen: fitted 720×540, from x 120.
      await openRemote(tester);
      expect(find.byTooltip('Close'), findsNothing);
      expect(find.byTooltip('Share'), findsNothing);
      expect(find.text('2 / 3'), findsOneWidget);

      await press(tester, LogicalKeyboardKey.select);
      expect(scale(tester), closeTo(2, 0.001));

      // Far to the right: stops where the image's right edge meets the
      // screen's, and stays on the same image.
      for (var i = 0; i < 10; i++) {
        await press(tester, LogicalKeyboardKey.arrowRight);
      }
      expect(find.text('2 / 3'), findsOneWidget);
      expect(transform(tester).getTranslation().x, closeTo(960 - 840 * 2, 0.5));
      for (var i = 0; i < 10; i++) {
        await press(tester, LogicalKeyboardKey.arrowUp);
      }
      expect(transform(tester).getTranslation().y, closeTo(0, 0.5));

      // Back: zoomed out first, still open; then closed.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(viewer, findsOneWidget);
      expect(scale(tester), closeTo(1, 0.001));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(viewer, findsNothing);
    });

    testWidgets('OK again zooms back out', (tester) async {
      await openRemote(tester);
      await press(tester, LogicalKeyboardKey.enter);
      expect(scale(tester), closeTo(2, 0.001));
      await press(tester, LogicalKeyboardKey.enter);
      expect(scale(tester), closeTo(1, 0.001));
    });

    for (final direction in TextDirection.values) {
      testWidgets('fitted, Left and Right move between images '
          '(${direction.name})', (tester) async {
        await openRemote(tester, direction: direction);
        final next = direction == TextDirection.rtl
            ? LogicalKeyboardKey.arrowLeft
            : LogicalKeyboardKey.arrowRight;
        final previous = direction == TextDirection.rtl
            ? LogicalKeyboardKey.arrowRight
            : LogicalKeyboardKey.arrowLeft;
        await press(tester, next);
        expect(find.text('3 / 3'), findsOneWidget);
        await press(tester, previous);
        await press(tester, previous);
        expect(find.text('1 / 3'), findsOneWidget);
        // Up and Down do nothing.
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(find.text('1 / 3'), findsOneWidget);
        // Round: before the first is the last, after the last the first,
        // one step's slide each.
        await press(tester, previous);
        expect(find.text('3 / 3'), findsOneWidget);
        await tester.sendKeyEvent(next);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(InteractiveViewer), findsNWidgets(2));
        await tester.pumpAndSettle();
        expect(find.text('1 / 3'), findsOneWidget);
        // A held key stops at the end; only a new press goes round.
        await tester.sendKeyDownEvent(next);
        await tester.pumpAndSettle();
        await tester.sendKeyRepeatEvent(next);
        await tester.pumpAndSettle();
        await tester.sendKeyRepeatEvent(next);
        await tester.pumpAndSettle();
        await tester.sendKeyUpEvent(next);
        await tester.pumpAndSettle();
        expect(find.text('3 / 3'), findsOneWidget);
        await press(tester, next);
        expect(find.text('1 / 3'), findsOneWidget);
      });
    }

    testWidgets('a very tall image opens at a readable width; Up and Down '
        'scroll it, OK does nothing, Back closes', (tester) async {
      await openRemote(tester, count: 1, index: 0, width: 100, height: 2000);
      expect(find.byType(InteractiveViewer), findsNothing);
      final scroll = find.byType(SingleChildScrollView);
      expect(scroll, findsOneWidget);
      // As wide as the screen is high, from its top.
      final box = tester.getRect(
        find.descendant(of: scroll, matching: find.byType(Hero)),
      );
      expect(box.width, 540);
      expect(box.height, 540 * 20);
      expect(box.top, kMinInteractiveDimension);

      ScrollPosition position() => tester
          .state<ScrollableState>(
            find.descendant(of: scroll, matching: find.byType(Scrollable)),
          )
          .position;
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(position().pixels, closeTo(540 * 0.6, 0.5));
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(position().pixels, 0);
      await press(tester, LogicalKeyboardKey.select);
      expect(position().pixels, 0);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(viewer, findsNothing);
    });
  });

  testWidgets('Escape closes and arrow keys move', (tester) async {
    await openViewer(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(viewer, findsNothing);
  });

  testWidgets('the original fades in over the thumbnail, without a flash', (
    tester,
  ) async {
    final (small, large) = (await tester.runAsync(
      () async => (
        await createTestImage(width: 20, height: 20),
        await createTestImage(width: 40, height: 40),
      ),
    ))!;
    final thumbnail = ManualImage();
    final original = ManualImage();
    thumbnail.info.complete(ImageInfo(image: small));
    final shown = image(0);
    await tester.pumpWidget(
      MaterialApp(
        home: CommentImageViewer(
          images: [shown],
          initialIndex: 0,
          strings: ComntoStrings.forLanguage('en'),
          imageFor: (url) => url == shown.src ? thumbnail : original,
        ),
      ),
    );
    await tester.pump();

    final fade = find.byType(FadeTransition).last;
    Finder raw(Finder under) =>
        find.descendant(of: under, matching: find.byType(RawImage));
    double originalOpacity() =>
        tester.widget<FadeTransition>(fade).opacity.value;
    double thumbnailOpacity() => tester
        .widget<Opacity>(
          find.ancestor(
            of: find.byWidgetPredicate(
              (w) => w is RawImage && (w.image?.isCloneOf(small) ?? false),
            ),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;

    // Waiting for the original: the thumbnail shows, the original is clear.
    expect(thumbnailOpacity(), 1);
    expect(originalOpacity(), 0);
    final box = tester.renderObject<RenderImage>(raw(fade));
    expect(box.image, isNull);

    original.info.complete(ImageInfo(image: large));
    // The first frame arrives, then the fade starts.
    for (var i = 0; i < 5; i++) {
      await tester.pump();
      if (tester
              .widget<AnimatedOpacity>(find.byType(AnimatedOpacity))
              .opacity ==
          1) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 75));
    // Halfway through the fade, with the thumbnail still underneath.
    expect(originalOpacity(), inExclusiveRange(0, 1));
    expect(thumbnailOpacity(), 1);
    // The same image box all along: the frame did not rebuild it.
    expect(tester.renderObject<RenderImage>(raw(fade)), same(box));
    expect(box.image, isNotNull);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(originalOpacity(), 1);
    expect(thumbnailOpacity(), 0);
    expect(tester.renderObject<RenderImage>(raw(fade)), same(box));
  });

  testWidgets('opens on the comment\'s own thumbnail; no spinner after a '
      'failed original', (tester) async {
    final small = (await tester.runAsync(
      () => createTestImage(width: 20, height: 20),
    ))!;
    final thumbnail = ManualImage()..info.complete(ImageInfo(image: small));
    final original = ManualImage();
    final asked = <Uri>[];
    final shown = image(0);
    await tester.pumpWidget(
      MaterialApp(
        home: CommentImageViewer(
          images: [shown],
          initialIndex: 0,
          strings: ComntoStrings.forLanguage('en'),
          thumbnailFor: (src) {
            asked.add(src);
            return thumbnail;
          },
          imageFor: (url) => url == shown.src ? ManualImage() : original,
        ),
      ),
    );
    await tester.pump();
    expect(asked, [shown.src]);
    expect(find.byKey(const ValueKey('viewer-loading')), findsOneWidget);
    original.info.completeError(Exception('gone'));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('viewer-loading')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is RawImage && (w.image?.isCloneOf(small) ?? false),
      ),
      findsOneWidget,
    );
  });
}

void saveTests() {
  Future<List<Uri>> openWithSaver(
    WidgetTester tester,
    Completer<ImageSaveResult> result, {
    bool downloads = false,
  }) async {
    final saved = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: CommentImageViewer(
          images: [image(0), image(1)],
          initialIndex: 1,
          strings: ComntoStrings.forLanguage('en'),
          imageFor: (_) => MemoryImage(Uint8List(0)),
          downloads: downloads,
          saveImage: (url, {origin}) {
            saved.add(url);
            return result.future;
          },
        ),
      ),
    );
    await tester.pump();
    return saved;
  }

  testWidgets('share sends the original of the page shown, with progress', (
    tester,
  ) async {
    final result = Completer<ImageSaveResult>();
    final saved = await openWithSaver(tester, result);
    await tester.tap(find.byTooltip('Share'));
    await tester.pump();
    expect(saved, [image(1).original]);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // A second tap while preparing does nothing.
    await tester.tap(find.byTooltip('Share'));
    expect(saved, hasLength(1));

    result.complete(ImageSaveResult.dismissed);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a failed download says so in a snackbar', (tester) async {
    final result = Completer<ImageSaveResult>();
    await openWithSaver(tester, result, downloads: true);
    await tester.tap(find.byTooltip('Download'));
    result.complete(ImageSaveResult.failed);
    await tester.pumpAndSettle();
    expect(
      find.text("Couldn't download the image. Try again."),
      findsOneWidget,
    );
  });

  test('file names for saved images', () {
    expect(
      imageFileName(
        Uri.parse('https://img.example/comments/site/0f3a-91/original.png'),
        'image/png',
      ),
      '0f3a-91.png',
    );
    expect(
      imageFileName(
        Uri.parse('https://img.example/p/cat photo.webp?x=1'),
        null,
      ),
      'cat_photo.webp',
    );
    expect(
      imageFileName(Uri.parse('https://img.example/'), 'image/gif'),
      'image.gif',
    );
    expect(
      imageFileName(Uri.parse('https://img.example/a/raw'), null),
      'raw.jpg',
    );
  });
}
