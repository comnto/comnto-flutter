import 'dart:async';
import 'dart:ui' as ui;

import 'package:comnto/src/rendering/comment_body.dart';
import 'package:comnto/src/state/comments_controller.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:comnto/src/theming/icons.dart';
import 'package:comnto/src/widgets/comment_tile.dart';
import 'package:comnto/src/widgets/comments_scope.dart';
import 'package:comnto/src/widgets/comments_style.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

/// An image that arrives when the test says so.
class _PendingImage extends ImageProvider<_PendingImage> {
  final info = Completer<ImageInfo>();

  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_PendingImage key, ImageDecoderCallback _) =>
      OneFrameImageStreamCompleter(info.future);
}

void main() {
  late _PendingImage image;
  setUp(() => debugAvatarImage = (_) => image);
  tearDown(() => debugAvatarImage = null);

  Widget app(
    CommentsStyle style, {
    String? url = 'https://img.example/a.png',
    bool disableAnimations = false,
  }) {
    // Made in the test's zone, so a load error reaches the image's listener.
    image = _PendingImage();
    final server = FakeServer(const [], now: DateTime.utc(2026));
    return MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: CommentsScope(
          controller: CommentsController(client: server.client(), topic: 't'),
          style: style,
          bodyStyle: style.bodyStyle(),
          strings: ComntoStrings.forLanguage('en'),
          now: DateTime.now,
          direction: CommentTextDirection.auto,
          child: Center(child: PersonAvatar(url: url, size: 64)),
        ),
      ),
    );
  }

  Color? backdrop(WidgetTester tester) => tester
      .widget<ColoredBox>(
        find.descendant(
          of: find.byType(PersonAvatar),
          matching: find.byType(ColoredBox),
        ),
      )
      .color;

  double opacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(
        find.descendant(
          of: find.byType(PersonAvatar),
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .opacity;

  /// The opacity drawn now, mid-animation included.
  double shown(WidgetTester tester) => tester
      .widget<FadeTransition>(
        find.descendant(
          of: find.byType(AnimatedOpacity),
          matching: find.byType(FadeTransition),
        ),
      )
      .opacity
      .value;

  Future<void> arrive(WidgetTester tester) async {
    final picture = await tester.runAsync(() {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawPaint(Paint());
      return recorder.endRecording().toImage(4, 4);
    });
    image.info.complete(ImageInfo(image: picture!));
    // One pump runs the stream's callback, the next rebuilds.
    await tester.pump();
    await tester.pump();
  }

  for (final dark in [false, true]) {
    final style = dark
        ? const CommentsStyle.dark()
        : const CommentsStyle.light();
    testWidgets('a loading avatar is a ${dark ? 'dark' : 'light'} surfaceAlt '
        'circle, then the picture fades in', (tester) async {
      await tester.pumpWidget(app(style));
      expect(backdrop(tester), style.surfaceAlt);
      expect(opacity(tester), 0);
      expect(find.byType(CommentsIconView), findsNothing);

      await arrive(tester);
      expect(opacity(tester), 1);
      final fade = tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity));
      expect(fade.duration, avatarFadeDuration);
      // Mid-fade, then done.
      await tester.pump(const Duration(milliseconds: 75));
      expect(shown(tester), inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 80));
      expect(shown(tester), 1);
    });
  }

  testWidgets('with animations off the picture appears without a fade', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(const CommentsStyle.light(), disableAnimations: true),
    );
    expect(opacity(tester), 0);
    await arrive(tester);
    final fade = tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity));
    expect(fade.duration, Duration.zero);
    await tester.pump();
    expect(shown(tester), 1);
  });

  /// The person icon on its circle, as drawn when there is no picture.
  void expectPerson(WidgetTester tester, CommentsStyle style) {
    final icon = tester.widget<CommentsIconView>(find.byType(CommentsIconView));
    expect(icon.icon, same(style.icons.person));
    expect(icon.color, style.textMuted);
    final circle = tester.widget<DecoratedBox>(
      find.ancestor(
        of: find.byType(CommentsIconView),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(
      circle.decoration,
      BoxDecoration(color: style.surfaceAlt, shape: BoxShape.circle),
    );
    expect(find.byType(Text), findsNothing);
  }

  for (final dark in [false, true]) {
    final style = dark
        ? const CommentsStyle.dark()
        : const CommentsStyle.light();
    testWidgets('no picture, or one that fails, is the person icon '
        '(${dark ? 'dark' : 'light'})', (tester) async {
      await tester.pumpWidget(app(style, url: null));
      expectPerson(tester, style);

      await tester.pumpWidget(app(style));
      expect(find.byType(CommentsIconView), findsNothing);
      image.info.completeError(Exception('404'));
      await tester.pump();
      await tester.pump();
      expectPerson(tester, style);
    });
  }
}
