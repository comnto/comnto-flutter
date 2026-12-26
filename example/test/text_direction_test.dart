// ComposerScreen uses the internal CommentComposer widget.
// ignore_for_file: implementation_imports

import 'package:comnto/comnto.dart';
import 'package:comnto/src/editor/composer.dart';
import 'package:comnto_example/client_holder.dart';
import 'package:comnto_example/comments_screen.dart';
import 'package:comnto_example/composer_screen.dart';
import 'package:comnto_example/settings.dart';
import 'package:comnto_example/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyBundle extends AssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      throw FlutterError('Missing asset: $key');

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      throw FlutterError('Missing asset: $key');
}

void main() {
  final emptyBundle = _EmptyBundle();

  Future<ExampleSettings> loadSettings([
    Map<String, Object> initialValues = const {},
  ]) async {
    SharedPreferences.setMockInitialValues({
      'site_key': 'example-site',
      'topic': 'example-topic',
      ...initialValues,
    });
    return ExampleSettings.load(bundle: emptyBundle);
  }

  testWidgets('textDirection defaults to auto and persists all values', (
    tester,
  ) async {
    final settings = await loadSettings();
    expect(settings.textDirection, CommentTextDirection.auto);

    await settings.setTextDirection(CommentTextDirection.rtl);
    expect(
      (await ExampleSettings.load(bundle: emptyBundle)).textDirection,
      CommentTextDirection.rtl,
    );

    await settings.setTextDirection(CommentTextDirection.ltr);
    expect(
      (await ExampleSettings.load(bundle: emptyBundle)).textDirection,
      CommentTextDirection.ltr,
    );

    await settings.setTextDirection(CommentTextDirection.auto);
    expect(
      (await ExampleSettings.load(bundle: emptyBundle)).textDirection,
      CommentTextDirection.auto,
    );

    final invalid = await loadSettings({'text_direction': 'bogus'});
    expect(invalid.textDirection, CommentTextDirection.auto);
  });

  testWidgets('SettingsScreen Text direction row updates setting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final settings = await loadSettings();
    final clients = ClientHolder(settings);
    addTearDown(clients.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(settings: settings, clients: clients),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('Left to right'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Text direction'), findsOneWidget);
    final button = tester.widget<SegmentedButton<CommentTextDirection>>(
      find.byType(SegmentedButton<CommentTextDirection>),
    );
    expect(button.selected, {CommentTextDirection.auto});

    await tester.tap(find.text('Right to left'));
    await tester.pumpAndSettle();
    expect(settings.textDirection, CommentTextDirection.rtl);

    await tester.tap(find.text('Left to right'));
    await tester.pumpAndSettle();
    expect(settings.textDirection, CommentTextDirection.ltr);

    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    expect(settings.textDirection, CommentTextDirection.auto);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CommentsScreen passes textDirection to ComntoComments live', (
    tester,
  ) async {
    final settings = await loadSettings({'text_direction': 'rtl'});
    final clients = ClientHolder(settings);
    addTearDown(clients.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: CommentsScreen(settings: settings, client: clients.client!),
      ),
    );
    await tester.pump();

    expect(
      tester.widget<ComntoComments>(find.byType(ComntoComments)).direction,
      CommentTextDirection.rtl,
    );

    await settings.setTextDirection(CommentTextDirection.ltr);
    await tester.pump();
    expect(
      tester.widget<ComntoComments>(find.byType(ComntoComments)).direction,
      CommentTextDirection.ltr,
    );

    await settings.setTextDirection(CommentTextDirection.auto);
    await tester.pump();
    expect(
      tester.widget<ComntoComments>(find.byType(ComntoComments)).direction,
      CommentTextDirection.auto,
    );
  });

  testWidgets('ComposerScreen passes textDirection to CommentComposer live', (
    tester,
  ) async {
    final settings = await loadSettings({'text_direction': 'ltr'});
    final clients = ClientHolder(settings);
    addTearDown(clients.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: ComposerScreen(settings: settings, client: clients.client!),
      ),
    );
    await tester.pump();

    expect(
      tester.widget<CommentComposer>(find.byType(CommentComposer)).direction,
      CommentTextDirection.ltr,
    );

    await settings.setTextDirection(CommentTextDirection.rtl);
    await tester.pump();
    expect(
      tester.widget<CommentComposer>(find.byType(CommentComposer)).direction,
      CommentTextDirection.rtl,
    );
  });
}
