import 'dart:ui';

import 'package:comnto/src/theming/icons.dart';
import 'package:flutter_test/flutter_test.dart';

Rect drawnBounds(Path path) {
  Rect? bounds;
  for (final metric in path.computeMetrics()) {
    for (var d = 0.0; d <= metric.length; d += 0.25) {
      final point = metric.getTangentForOffset(d)!.position;
      final dot = Rect.fromCircle(center: point, radius: 0);
      bounds = bounds?.expandToInclude(dot) ?? dot;
    }
  }
  return bounds!;
}

void main() {
  test('every bundled icon parses and stays on its 24 px grid', () {
    const i = CommentsIcons();
    final icons = <String, CommentsIcon>{
      'like': i.like,
      'liked': i.liked,
      'dislike': i.dislike,
      'disliked': i.disliked,
      'reply': i.reply,
      'more': i.more,
      'sort': i.sort,
      'sortPopular': i.sortPopular,
      'sortLatest': i.sortLatest,
      'sortOldest': i.sortOldest,
      'expand': i.expand,
      'collapse': i.collapse,
      'person': i.person,
      'report': i.report,
      'edit': i.edit,
      'delete': i.delete,
      'signOut': i.signOut,
      'accountSettings': i.accountSettings,
      'send': i.send,
      'retry': i.retry,
      'profile': i.profile,
      'viewComment': i.viewComment,
      'topic': i.topic,
      'commentsCount': i.commentsCount,
      'check': i.check,
      'done': i.done,
      'empty': i.empty,
      'error': i.error,
      'pinned': i.pinned,
      'close': i.close,
      'previous': i.previous,
      'next': i.next,
      'image': i.image,
      'hiddenImage': i.hiddenImage,
      'failed': i.failed,
      'replyingTo': i.replyingTo,
      'bold': i.bold,
      'italic': i.italic,
      'underline': i.underline,
      'strike': i.strike,
      'spoiler': i.spoiler,
      'mention': i.mention,
      'code': i.code,
      'codeBlock': i.codeBlock,
      'link': i.link,
    };
    const grid = Rect.fromLTWH(0, 0, 24, 24);
    for (final MapEntry(:key, :value) in icons.entries) {
      // Sampled along the outline: Path.getBounds counts control points, which
      // for a large arc (the user-circle icon) lie outside what is drawn.
      final bounds = drawnBounds(parseSvgPath((value as PathIcon).data));
      // A misread number or command throws or lands far off the grid.
      expect(bounds.longestSide, greaterThan(4), reason: key);
      expect(grid.inflate(0.5).contains(bounds.topLeft), isTrue, reason: key);
      expect(
        grid.inflate(0.5).contains(bounds.bottomRight),
        isTrue,
        reason: key,
      );
    }
  });

  test('reads arcs, implicit commands and packed numbers', () {
    // Implicit lineto after M, packed decimals, and a half circle whose
    // arc flags are packed against the next number.
    final square = parseSvgPath('M1 1 3 1 3 3 1 3z').getBounds();
    expect(square, const Rect.fromLTRB(1, 1, 3, 3));
    final packed = parseSvgPath('M.5.5l1-.5.5 1').getBounds();
    expect(packed, const Rect.fromLTRB(0.5, 0, 2, 1));
    final arc = parseSvgPath('M0 10a10 10 0 0120 0').getBounds();
    expect(arc.left, closeTo(0, 0.01));
    expect(arc.right, closeTo(20, 0.01));
    expect(arc.top, closeTo(0, 0.01));
  });
}
