import 'package:comnto/src/widgets/comments_view.dart';
import 'package:comnto/src/widgets/list_parts.dart';
import 'package:comnto/src/widgets/site_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

final _now = DateTime.utc(2026, 11, 4, 12);

Future<void> _pump(
  WidgetTester tester,
  String? policy, {
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = FakeServer(
    [FakeComment('a', 'Ann', '<p>Hi</p>', age: const Duration(hours: 1))],
    now: _now,
    commentingPolicy: policy,
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ComntoComments(
          client: server.client(),
          topic: 't',
          now: () => _now,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _paragraphs(int n) =>
    [for (var i = 0; i < n; i++) '<p>Rule number $i of the house.</p>'].join();

void main() {
  group('list markers', () {
    test('bullets and numbers start each item, nested lists restart', () {
      final text = policyDocument(
        '<ul><li>one</li><li>two</li></ul>'
        '<ol><li>first</li><li>second<ul><li>inner</li></ul></li></ol>',
      ).plainText();
      expect(text.split('\n'), [
        '• one',
        '• two',
        '1. first',
        '2. second',
        '• inner',
      ]);
    });

    test('a paragraph inside an item joins the item', () {
      final text = policyDocument(
        '<ol><li><p>alpha</p></li><li><p>beta</p></li></ol>',
      ).plainText();
      expect(text.split('\n'), ['1. alpha', '2. beta']);
    });

    test('paragraphs outside lists are untouched', () {
      expect(policyDocument('<p>one</p><p>two</p>').plainText().split('\n'), [
        'one',
        'two',
      ]);
    });
  });

  group('commenting policy', () {
    testWidgets('shows above the header, in the site text', (tester) async {
      await _pump(tester, '<p>Be <strong>kind</strong>.</p>');
      final policy = find.byType(SitePolicy);
      expect(policy, findsOneWidget);
      expect(
        find.descendant(of: policy, matching: find.textContaining('kind')),
        findsOneWidget,
      );
      expect(
        tester.getRect(policy).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(CommentsHeader)).top),
      );
    });

    testWidgets('is hidden when empty or without text', (tester) async {
      for (final policy in [null, '', '<p> </p>', '<p></p><br>']) {
        await _pump(tester, policy);
        expect(
          find.descendant(
            of: find.byType(SitePolicy),
            matching: find.byType(DecoratedBox),
          ),
          findsNothing,
          reason: 'policy: $policy',
        );
        expect(find.byType(CommentsHeader), findsOneWidget);
      }
    });

    testWidgets('a long policy is cut, and "Show more" shows all of it', (
      tester,
    ) async {
      await _pump(tester, _paragraphs(12));
      final policy = find.byType(SitePolicy);
      final cut = tester.getSize(policy).height;
      expect(find.text('Show more'), findsOneWidget);
      expect(find.text('Rule number 11 of the house.'), findsOneWidget);

      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      expect(find.text('Show more'), findsNothing);
      expect(tester.getSize(policy).height, greaterThan(cut * 1.5));
    });

    testWidgets('a short policy has no "Show more"', (tester) async {
      await _pump(tester, _paragraphs(2));
      expect(find.text('Show more'), findsNothing);
    });

    testWidgets('a wide list shows fewer lines than a narrow one', (
      tester,
    ) async {
      await _pump(tester, _paragraphs(12));
      final narrow = tester.getSize(find.byType(SitePolicy)).height;
      await _pump(tester, _paragraphs(12), width: 800);
      expect(tester.getSize(find.byType(SitePolicy)).height, lessThan(narrow));
    });

    testWidgets('"Show more" has a 44 high tap area', (tester) async {
      await _pump(tester, _paragraphs(12));
      final area = find.ancestor(
        of: find.text('Show more'),
        matching: find.byType(InkWell),
      );
      expect(tester.getSize(area).height, 44);
    });
  });
}
