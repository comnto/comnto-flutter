// The icons of the comments UI. `CommentsIcon` and `CommentsIcons` are
// exported.
//
// The path data comes from Heroicons v2 (24 px outline, 1.5 stroke; solid
// for filled states), except `pinned`, which Heroicons does not have.
//
// Heroicons — MIT License
//
// Copyright (c) Tailwind Labs, Inc.
//
// Permission is hereby granted, free of charge, to any person obtaining a
// copy of this software and associated documentation files (the
// "Software"), to deal in the Software without restriction, including
// without limitation the rights to use, copy, modify, merge, publish,
// distribute, sublicense, and/or sell copies of the Software, and to permit
// persons to whom the Software is furnished to do so, subject to the
// following conditions:
//
// The above copyright notice and this permission notice shall be included
// in all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
// OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN
// NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
// OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE
// USE OR OTHER DEALINGS IN THE SOFTWARE.
//
// ignore_for_file: public_member_api_docs

import 'package:flutter/widgets.dart';

/// One icon of the comments UI: SVG path data drawn by the package, a font
/// icon (for example from `Icons`), or any widget.
///
/// Size and colour come from the caller, else the ambient [IconTheme].
@immutable
sealed class CommentsIcon {
  const CommentsIcon();

  /// Path data on a 24×24 grid, stroked 1.5 wide with round ends like the
  /// Heroicons outline set, or filled when [filled].
  const factory CommentsIcon.path(
    String data, {
    bool filled,
    bool matchTextDirection,
  }) = PathIcon;

  /// A font icon such as `Icons.favorite`.
  const factory CommentsIcon.data(IconData icon) = DataIcon;

  /// Anything else; gets the size and colour to draw with.
  const factory CommentsIcon.builder(
    Widget Function(BuildContext context, double size, Color color) builder,
  ) = BuilderIcon;
}

final class PathIcon extends CommentsIcon {
  const PathIcon(
    this.data, {
    this.filled = false,
    this.matchTextDirection = false,
  });

  final String data;
  final bool filled;

  /// Mirrored in right-to-left text (arrows, chevrons).
  final bool matchTextDirection;
}

final class DataIcon extends CommentsIcon {
  const DataIcon(this.icon);

  final IconData icon;
}

final class BuilderIcon extends CommentsIcon {
  const BuilderIcon(this.builder);

  final Widget Function(BuildContext context, double size, Color color) builder;
}

/// Draws a [CommentsIcon]. Like [Icon], it takes its size and colour from
/// the ambient [IconTheme] unless given, and is read out only with a
/// [semanticLabel].
class CommentsIconView extends StatelessWidget {
  const CommentsIconView(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.strokeWidth,
  });

  final CommentsIcon icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  /// The line width of an outline [PathIcon], in logical pixels, whatever
  /// its [size]. Null scales the 24 px icon's line with the size.
  final double? strokeWidth;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = this.size ?? theme.size ?? 24;
    final color = this.color ?? theme.color ?? const Color(0xFF000000);
    final icon = this.icon;
    Widget child = switch (icon) {
      DataIcon(:final icon) => Icon(icon, size: size, color: color),
      BuilderIcon(:final builder) => SizedBox.square(
        dimension: size,
        child: builder(context, size, color),
      ),
      PathIcon() => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _PathPainter(
            icon.data,
            filled: icon.filled,
            color: color,
            strokeWidth: strokeWidth,
            mirror:
                icon.matchTextDirection &&
                Directionality.maybeOf(context) == TextDirection.rtl,
          ),
        ),
      ),
    };
    final label = semanticLabel;
    child = ExcludeSemantics(child: child);
    if (label != null) child = Semantics(label: label, child: child);
    return child;
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter(
    this.data, {
    required this.filled,
    required this.color,
    required this.mirror,
    this.strokeWidth,
  });

  final String data;
  final bool filled;
  final Color color;
  final bool mirror;
  final double? strokeWidth;

  static final _cache = <String, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final path = _cache[data] ??= parseSvgPath(data);
    final scale = size.shortestSide / 24;
    canvas.save();
    if (mirror) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    canvas.scale(scale);
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    if (filled) {
      paint.style = PaintingStyle.fill;
    } else {
      paint
        ..style = PaintingStyle.stroke
        // The canvas is scaled, so a fixed width is divided back.
        ..strokeWidth = strokeWidth == null ? 1.5 : strokeWidth! / scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
    }
    canvas
      ..drawPath(path, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_PathPainter old) =>
      old.data != data ||
      old.filled != filled ||
      old.color != color ||
      old.mirror != mirror ||
      old.strokeWidth != strokeWidth;
}

/// Reads SVG path data (every command of the `d` attribute) into a [Path].
Path parseSvgPath(String d) {
  final path = Path();
  final reader = _PathReader(d);
  var current = Offset.zero;
  var start = Offset.zero;
  // The last control point, for the smooth curve commands.
  Offset? lastCubic;
  Offset? lastQuad;
  String? command;
  while (true) {
    reader.skipSeparators();
    if (reader.done) break;
    final next = reader.peek;
    if (_isCommand(next.codeUnitAt(0))) {
      command = next;
      reader.advance();
    } else if (command == null) {
      break;
    } else if (command == 'M') {
      // Pairs after a move are lines.
      command = 'L';
    } else if (command == 'm') {
      command = 'l';
    }
    final relative = command.toLowerCase() == command;
    Offset point() {
      final x = reader.number();
      final y = reader.number();
      return relative ? current + Offset(x, y) : Offset(x, y);
    }

    var cubic = false;
    var quad = false;
    switch (command.toUpperCase()) {
      case 'M':
        current = point();
        start = current;
        path.moveTo(current.dx, current.dy);
      case 'L':
        current = point();
        path.lineTo(current.dx, current.dy);
      case 'H':
        final x = reader.number();
        current = Offset(relative ? current.dx + x : x, current.dy);
        path.lineTo(current.dx, current.dy);
      case 'V':
        final y = reader.number();
        current = Offset(current.dx, relative ? current.dy + y : y);
        path.lineTo(current.dx, current.dy);
      case 'C':
        final c1 = point();
        final c2 = point();
        final end = point();
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
        lastCubic = c2;
        current = end;
        cubic = true;
      case 'S':
        final c1 = lastCubic == null ? current : current * 2 - lastCubic;
        final c2 = point();
        final end = point();
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
        lastCubic = c2;
        current = end;
        cubic = true;
      case 'Q':
        final c = point();
        final end = point();
        path.quadraticBezierTo(c.dx, c.dy, end.dx, end.dy);
        lastQuad = c;
        current = end;
        quad = true;
      case 'T':
        final c = lastQuad == null ? current : current * 2 - lastQuad;
        final end = point();
        path.quadraticBezierTo(c.dx, c.dy, end.dx, end.dy);
        lastQuad = c;
        current = end;
        quad = true;
      case 'A':
        final rx = reader.number();
        final ry = reader.number();
        final rotation = reader.number();
        final largeArc = reader.flag();
        final sweep = reader.flag();
        final end = point();
        path.arcToPoint(
          end,
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: largeArc,
          clockwise: sweep,
        );
        current = end;
      case 'Z':
        path.close();
        current = start;
      default:
        // Unknown command: stop rather than draw garbage.
        return path;
    }
    if (!cubic) lastCubic = null;
    if (!quad) lastQuad = null;
  }
  return path;
}

bool _isCommand(int c) =>
    (c >= 0x41 && c <= 0x5A || c >= 0x61 && c <= 0x7A) &&
    c != 0x65 &&
    c != 0x45;

class _PathReader {
  _PathReader(this.d);

  final String d;
  int _i = 0;

  bool get done => _i >= d.length;
  String get peek => d[_i];
  void advance() => _i++;

  void skipSeparators() {
    while (!done &&
        (peek == ' ' || peek == ',' || peek == '\n' || peek == '\t')) {
      _i++;
    }
  }

  static final _number = RegExp(r'[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?');

  double number() {
    skipSeparators();
    final match = _number.matchAsPrefix(d, _i);
    if (match == null) throw FormatException('Bad path data', d, _i);
    _i = match.end;
    return double.parse(match[0]!);
  }

  /// Arc flags may be written without separators (`a1 1 0 011 1`).
  bool flag() {
    skipSeparators();
    final c = peek;
    if (c != '0' && c != '1') throw FormatException('Bad arc flag', d, _i);
    _i++;
    return c == '1';
  }
}

/// Every icon the comments UI draws. Defaults are Heroicons; replace any of
/// them with [CommentsIcon.data] or [CommentsIcon.builder].
@immutable
class CommentsIcons {
  const CommentsIcons({
    this.like = const PathIcon(_heart),
    this.liked = const PathIcon(_heartSolid, filled: true),
    this.dislike = const PathIcon(_thumbDown),
    this.disliked = const PathIcon(_thumbDownSolid, filled: true),
    this.reply = const PathIcon(_chatBubbleLeft),
    this.more = const PathIcon(_ellipsisHorizontalSolid, filled: true),
    this.sort = const PathIcon(_barsArrowDown),
    this.sortPopular = const PathIcon(_fire),
    this.sortLatest = const PathIcon(_sparkles),
    this.sortOldest = const PathIcon(_clock),
    this.expand = const PathIcon(_chevronDown),
    this.collapse = const PathIcon(_chevronUp),
    this.person = const PathIcon(_user),
    this.report = const PathIcon(_flag),
    this.edit = const PathIcon(_pencilSquare),
    this.delete = const PathIcon(_trash),
    this.accountSettings = const PathIcon(_pencilSquare),
    this.profile = const PathIcon(_userCircle),
    this.viewComment = const PathIcon(
      _arrowTopRightOnSquare,
      matchTextDirection: true,
    ),
    this.topic = const PathIcon(_bookmark),
    this.commentsCount = const PathIcon(_chatBubbleBottomCenterText),
    this.signOut = const PathIcon(
      _arrowLeftStartOnRectangle,
      matchTextDirection: true,
    ),
    this.check = const PathIcon(_check),
    this.done = const PathIcon(_checkCircle),
    this.empty = const PathIcon(_chatBubbleOvalLeftEllipsis),
    this.error = const PathIcon(_signalSlash),
    this.pinned = const PathIcon(_pin),
    this.close = const PathIcon(_xMark),
    this.previous = const PathIcon(_chevronLeft, matchTextDirection: true),
    this.next = const PathIcon(_chevronRight, matchTextDirection: true),
    this.viewAll = const PathIcon(_arrowRight, matchTextDirection: true),
    this.newComments = const PathIcon(_arrowUp),
    this.share = const PathIcon(_share),
    this.copy = const PathIcon(_documentDuplicate),
    this.download = const PathIcon(_arrowDownTray),
    this.image = const PathIcon(_photo),
    this.hiddenImage = const PathIcon(_eyeSlash),
    this.failed = const PathIcon(_exclamationCircle),
    this.replyingTo = const PathIcon(_arrowUturnLeft, matchTextDirection: true),
    this.send = const PathIcon(_arrowUpSolid, filled: true),
    this.retry = const PathIcon(_arrowPath),
    this.bold = const PathIcon(_bold),
    this.italic = const PathIcon(_italic),
    this.underline = const PathIcon(_underline),
    this.strike = const PathIcon(_strikethrough),
    this.spoiler = const PathIcon(_eyeSlash),
    this.code = const PathIcon(_codeBracket),
    this.codeBlock = const PathIcon(_codeBracketSquare),
    this.link = const PathIcon(_link),
    this.mention = const PathIcon(_atSymbol),
    this.formatting = const PathIcon(_bold),
  });

  /// Up vote, and up vote given.
  final CommentsIcon like;
  final CommentsIcon liked;

  /// Down vote, and down vote given.
  final CommentsIcon dislike;
  final CommentsIcon disliked;
  final CommentsIcon reply;

  /// The ⋯ menu of a comment.
  final CommentsIcon more;
  final CommentsIcon sort;

  /// The orders in the sort sheet.
  final CommentsIcon sortPopular;
  final CommentsIcon sortLatest;
  final CommentsIcon sortOldest;

  /// "View replies" and the sort chip; "Hide replies".
  final CommentsIcon expand;
  final CommentsIcon collapse;

  /// Guests and deleted comments.
  final CommentsIcon person;
  final CommentsIcon report;

  /// Edit, on one's own comment.
  final CommentsIcon edit;

  /// Delete, on one's own comment (and any, for a moderator).
  final CommentsIcon delete;
  final CommentsIcon accountSettings;
  final CommentsIcon profile;
  final CommentsIcon viewComment;
  final CommentsIcon topic;
  final CommentsIcon commentsCount;
  final CommentsIcon signOut;

  /// The current choice in a menu.
  final CommentsIcon check;

  /// A finished action (report sent).
  final CommentsIcon done;

  /// No comments yet; the list failed to load.
  final CommentsIcon empty;
  final CommentsIcon error;
  final CommentsIcon pinned;

  /// Closing the image viewer or the reply bar.
  final CommentsIcon close;

  /// Image viewer arrows (web).
  final CommentsIcon previous;
  final CommentsIcon next;

  /// The topic summary's "View all comments" button.
  final CommentsIcon viewAll;

  /// The "new comments" button over the list, for comments that arrived live.
  final CommentsIcon newComments;

  /// Image viewer: share the original (Android, iOS) or download it (web).
  final CommentsIcon share;
  final CommentsIcon copy;
  final CommentsIcon download;

  /// An image that did not load; the image tool.
  final CommentsIcon image;

  /// An image inside a hidden spoiler.
  final CommentsIcon hiddenImage;

  /// A failed upload.
  final CommentsIcon failed;

  /// The composer's "Replying to" bar.
  final CommentsIcon replyingTo;

  /// The composer's Post button. Up in either direction, so not mirrored.
  final CommentsIcon send;

  /// Another attempt at a failed upload.
  final CommentsIcon retry;

  // Composer toolbar.
  final CommentsIcon bold;
  final CommentsIcon italic;
  final CommentsIcon underline;
  final CommentsIcon strike;
  final CommentsIcon spoiler;
  final CommentsIcon code;
  final CommentsIcon codeBlock;
  final CommentsIcon link;

  /// The toolbar's @: starts a mention.
  final CommentsIcon mention;

  /// The toolbar's button that shows the formatting row.
  final CommentsIcon formatting;
}

const _heart =
    'M21 8.25c0-2.485-2.099-4.5-4.688-4.5-1.935 0-3.597 1.126-4.312 2.733-.715-1.607-2.377-2.733-4.313-2.733C5.1 3.75 3 5.765 3 8.25c0 7.22 9 12 9 12s9-4.78 9-12Z';
const _heartSolid =
    'm11.645 20.91-.007-.003-.022-.012a15.247 15.247 0 0 1-.383-.218 25.18 25.18 0 0 1-4.244-3.17C4.688 15.36 2.25 12.174 2.25 8.25 2.25 5.322 4.714 3 7.688 3A5.5 5.5 0 0 1 12 5.052 5.5 5.5 0 0 1 16.313 3c2.973 0 5.437 2.322 5.437 5.25 0 3.925-2.438 7.111-4.739 9.256a25.175 25.175 0 0 1-4.244 3.17 15.247 15.247 0 0 1-.383.219l-.022.012-.007.004-.003.001a.752.752 0 0 1-.704 0l-.003-.001Z';
const _thumbDown =
    'M7.498 15.25H4.372c-1.026 0-1.945-.694-2.054-1.715a12.137 12.137 0 0 1-.068-1.285c0-2.848.992-5.464 2.649-7.521C5.287 4.247 5.886 4 6.504 4h4.016a4.5 4.5 0 0 1 1.423.23l3.114 1.04a4.5 4.5 0 0 0 1.423.23h1.294M7.498 15.25c.618 0 .991.724.725 1.282A7.471 7.471 0 0 0 7.5 19.75 2.25 2.25 0 0 0 9.75 22a.75.75 0 0 0 .75-.75v-.633c0-.573.11-1.14.322-1.672.304-.76.93-1.33 1.653-1.715a9.04 9.04 0 0 0 2.86-2.4c.498-.634 1.226-1.08 2.032-1.08h.384m-10.253 1.5H9.7m8.075-9.75c.01.05.027.1.05.148.593 1.2.925 2.55.925 3.977 0 1.487-.36 2.89-.999 4.125m.023-8.25c-.076-.365.183-.75.575-.75h.908c.889 0 1.713.518 1.972 1.368.339 1.11.521 2.287.521 3.507 0 1.553-.295 3.036-.831 4.398-.306.774-1.086 1.227-1.918 1.227h-1.053c-.472 0-.745-.556-.5-.96a8.95 8.95 0 0 0 .303-.54';
const _thumbDownSolid =
    'M15.73 5.5h1.035A7.465 7.465 0 0 1 18 9.625a7.465 7.465 0 0 1-1.235 4.125h-.148c-.806 0-1.534.446-2.031 1.08a9.04 9.04 0 0 1-2.861 2.4c-.723.384-1.35.956-1.653 1.715a4.499 4.499 0 0 0-.322 1.672v.633A.75.75 0 0 1 9 22a2.25 2.25 0 0 1-2.25-2.25c0-1.152.26-2.243.723-3.218.266-.558-.107-1.282-.725-1.282H3.622c-1.026 0-1.945-.694-2.054-1.715A12.137 12.137 0 0 1 1.5 12.25c0-2.848.992-5.464 2.649-7.521C4.537 4.247 5.136 4 5.754 4H9.77a4.5 4.5 0 0 1 1.423.23l3.114 1.04a4.5 4.5 0 0 0 1.423.23ZM21.669 14.023c.536-1.362.831-2.845.831-4.398 0-1.22-.182-2.398-.52-3.507-.26-.85-1.084-1.368-1.973-1.368H19.1c-.445 0-.72.498-.523.898.591 1.2.924 2.55.924 3.977a8.958 8.958 0 0 1-1.302 4.666c-.245.403.028.959.5.959h1.053c.832 0 1.612-.453 1.918-1.227Z';
const _chatBubbleLeft =
    'M2.25 12.76c0 1.6 1.123 2.994 2.707 3.227 1.087.16 2.185.283 3.293.369V21l4.076-4.076a1.526 1.526 0 0 1 1.037-.443 48.282 48.282 0 0 0 5.68-.494c1.584-.233 2.707-1.626 2.707-3.228V6.741c0-1.602-1.123-2.995-2.707-3.228A48.394 48.394 0 0 0 12 3c-2.392 0-4.744.175-7.043.513C3.373 3.746 2.25 5.14 2.25 6.741v6.018Z';
const _chatBubbleOvalLeftEllipsis =
    'M8.625 12a.375.375 0 1 1-.75 0 .375.375 0 0 1 .75 0Zm0 0H8.25m4.125 0a.375.375 0 1 1-.75 0 .375.375 0 0 1 .75 0Zm0 0H12m4.125 0a.375.375 0 1 1-.75 0 .375.375 0 0 1 .75 0Zm0 0h-.375M21 12c0 4.556-4.03 8.25-9 8.25a9.764 9.764 0 0 1-2.555-.337A5.972 5.972 0 0 1 5.41 20.97a5.969 5.969 0 0 1-.474-.065 4.48 4.48 0 0 0 .978-2.025c.09-.457-.133-.901-.467-1.226C3.93 16.178 3 14.189 3 12c0-4.556 4.03-8.25 9-8.25s9 3.694 9 8.25Z';
const _ellipsisHorizontalSolid =
    'M4.5 12a1.5 1.5 0 1 1 3 0 1.5 1.5 0 0 1-3 0Zm6 0a1.5 1.5 0 1 1 3 0 1.5 1.5 0 0 1-3 0Zm6 0a1.5 1.5 0 1 1 3 0 1.5 1.5 0 0 1-3 0Z';
const _barsArrowDown =
    'M3 4.5h14.25M3 9h9.75M3 13.5h9.75m4.5-4.5v12m0 0-3.75-3.75M17.25 21 21 17.25';
const _fire =
    'M15.362 5.214A8.252 8.252 0 0 1 12 21 8.25 8.25 0 0 1 6.038 7.047 8.287 8.287 0 0 0 9 9.601a8.983 8.983 0 0 1 3.361-6.867 8.21 8.21 0 0 0 3 2.48Z'
    'M12 18a3.75 3.75 0 0 0 .495-7.468 5.99 5.99 0 0 0-1.925 3.547 5.975 5.975 0 0 1-2.133-1.001A3.75 3.75 0 0 0 12 18Z';
const _sparkles =
    'M9.813 15.904 9 18.75l-.813-2.846a4.5 4.5 0 0 0-3.09-3.09L2.25 12l2.846-.813a4.5 4.5 0 0 0 3.09-3.09L9 5.25l.813 2.846a4.5 4.5 0 0 0 3.09 3.09L15.75 12l-2.846.813a4.5 4.5 0 0 0-3.09 3.09ZM18.259 8.715 18 9.75l-.259-1.035a3.375 3.375 0 0 0-2.455-2.456L14.25 6l1.036-.259a3.375 3.375 0 0 0 2.455-2.456L18 2.25l.259 1.035a3.375 3.375 0 0 0 2.456 2.456L21.75 6l-1.035.259a3.375 3.375 0 0 0-2.456 2.456ZM16.894 20.567 16.5 21.75l-.394-1.183a2.25 2.25 0 0 0-1.423-1.423L13.5 18.75l1.183-.394a2.25 2.25 0 0 0 1.423-1.423l.394-1.183.394 1.183a2.25 2.25 0 0 0 1.423 1.423l1.183.394-1.183.394a2.25 2.25 0 0 0-1.423 1.423Z';
const _clock = 'M12 6v6h4.5m4.5 0a9 9 0 1 1-18 0 9 9 0 0 1 18 0Z';
const _chevronDown = 'm19.5 8.25-7.5 7.5-7.5-7.5';
const _chevronUp = 'm4.5 15.75 7.5-7.5 7.5 7.5';
const _chevronLeft = 'M15.75 19.5 8.25 12l7.5-7.5';
const _chevronRight = 'm8.25 4.5 7.5 7.5-7.5 7.5';
const _arrowRight = 'M13.5 4.5 21 12m0 0-7.5 7.5M21 12H3';
const _arrowUp = 'M4.5 10.5 12 3m0 0 7.5 7.5M12 3v18';
const _userCircle =
    'M17.982 18.725A7.488 7.488 0 0 0 12 15.75a7.488 7.488 0 0 0-5.982 2.975m11.963 '
    '0a9 9 0 1 0-11.963 0m11.963 0A8.966 8.966 0 0 1 12 21a8.966 8.966 0 0 '
    '1-5.982-2.275M15 9.75a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z';
const _arrowTopRightOnSquare =
    'M13.5 6H5.25A2.25 2.25 0 0 0 3 8.25v10.5A2.25 2.25 0 0 0 5.25 21h10.5A2.25 '
    '2.25 0 0 0 18 18.75V10.5m-10.5 6L21 3m0 0h-5.25M21 3v5.25';
const _bookmark =
    'M17.593 3.322c1.1.128 1.907 1.077 1.907 2.185V21L12 17.25 4.5 21V5.507c0-1.108.806-2.057 '
    '1.907-2.185a48.507 48.507 0 0 1 11.186 0Z';
const _chatBubbleBottomCenterText =
    'M7.5 8.25h9m-9 3H12m-9.75 1.51c0 1.6 1.123 2.994 2.707 3.227 1.129.166 2.27.293 '
    '3.423.379.35.026.67.21.865.501L12 21l2.755-4.133a1.14 1.14 0 0 1 .865-.501 48.172 '
    '48.172 0 0 0 3.423-.379c1.584-.233 2.707-1.626 2.707-3.228V6.741c0-1.602-1.123-2.995-2.707-3.228A48.394 '
    '48.394 0 0 0 12 3c-2.392 0-4.744.175-7.043.513C3.373 3.746 2.25 5.14 2.25 6.741v6.018Z';
const _trash =
    'm14.74 9-.346 9m-4.788 0L9.26 9m9.968-3.21c.342.052.682.107 1.022.166m-1.022-.165L18.16 '
    '19.673a2.25 2.25 0 0 1-2.244 2.077H8.084a2.25 2.25 0 0 1-2.244-2.077L4.772 5.79m14.456 '
    '0a48.108 48.108 0 0 0-3.478-.397m-12 .562c.34-.059.68-.114 1.022-.165m0 0a48.11 48.11 0 0 1 '
    '3.478-.397m7.5 0v-.916c0-1.18-.91-2.164-2.09-2.201a51.964 51.964 0 0 0-3.32 0c-1.18.037-2.09 '
    '1.022-2.09 2.201v.916m7.5 0a48.667 48.667 0 0 0-7.5 0';
const _pencilSquare =
    'm16.862 4.487 1.687-1.688a1.875 1.875 0 1 1 2.652 2.652L10.582 16.07a4.5 '
    '4.5 0 0 1-1.897 1.13L6 18l.8-2.685a4.5 4.5 0 0 1 1.13-1.897l8.932-8.931Zm0 '
    '0L19.5 7.125M18 14v4.75A2.25 2.25 0 0 1 15.75 21H5.25A2.25 2.25 0 0 1 3 '
    '18.75V8.25A2.25 2.25 0 0 1 5.25 6H10';
const _documentDuplicate =
    'M15.75 17.25v3.375c0 .621-.504 1.125-1.125 1.125h-9.75a1.125 1.125 0 0 1-1.125-1.125V7.875c0-.621.504-1.125 1.125-1.125H6.75a9.06 9.06 0 0 1 1.5.124m7.5 10.376h3.375c.621 0 1.125-.504 1.125-1.125V11.25c0-4.46-3.243-8.161-7.5-8.876a9.06 9.06 0 0 0-1.5-.124H9.375c-.621 0-1.125.504-1.125 1.125v3.5m7.5 10.375H9.375a1.125 1.125 0 0 1-1.125-1.125v-9.25m12 6.625v-1.875a3.375 3.375 0 0 0-3.375-3.375h-1.5a1.125 1.125 0 0 1-1.125-1.125v-1.5a3.375 3.375 0 0 0-3.375-3.375H9.75';
const _share =
    'M7.217 10.907a2.25 2.25 0 1 0 0 2.186m0-2.186c.18.324.283.696.283 1.093s-.103.77-.283 1.093m0-2.186 9.566-5.314m-9.566 7.5 9.566 5.314m0 0a2.25 2.25 0 1 0 3.935 2.186 2.25 2.25 0 0 0-3.935-2.186Zm0-12.814a2.25 2.25 0 1 0 3.933-2.185 2.25 2.25 0 0 0-3.933 2.185Z';
const _arrowDownTray =
    'M3 16.5v2.25A2.25 2.25 0 0 0 5.25 21h13.5A2.25 2.25 0 0 0 21 18.75V16.5M16.5 12 12 16.5m0 0L7.5 12m4.5 4.5V3';
const _xMark = 'M6 18 18 6M6 6l12 12';
const _user =
    'M15.75 6a3.75 3.75 0 1 1-7.5 0 3.75 3.75 0 0 1 7.5 0ZM4.501 20.118a7.5 7.5 0 0 1 14.998 0A17.933 17.933 0 0 1 12 21.75c-2.676 0-5.216-.584-7.499-1.632Z';
const _arrowLeftStartOnRectangle =
    'M8.25 9V5.25A2.25 2.25 0 0 1 10.5 3h6a2.25 2.25 0 0 1 2.25 2.25v13.5A2.25 2.25 0 0 1 16.5 21h-6a2.25 2.25 0 0 1-2.25-2.25V15m-3 0-3-3m0 0 3-3m-3 3H15';
const _flag =
    'M3 3v1.5M3 21v-6m0 0 2.77-.693a9 9 0 0 1 6.208.682l.108.054a9 9 0 0 0 6.086.71l3.114-.732a48.524 48.524 0 0 1-.005-10.499l-3.11.732a9 9 0 0 1-6.085-.711l-.108-.054a9 9 0 0 0-6.208-.682L3 4.5M3 15V4.5';
const _check = 'm4.5 12.75 6 6 9-13.5';
const _checkCircle =
    'M9 12.75 11.25 15 15 9.75M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0Z';
const _signalSlash =
    'm3 3 8.735 8.735m0 0a.374.374 0 1 1 .53.53m-.53-.53.53.53m0 0L21 21M14.652 9.348a3.75 3.75 0 0 1 0 5.304m2.121-7.425a6.75 6.75 0 0 1 0 9.546m2.121-11.667c3.808 3.807 3.808 9.98 0 13.788m-9.546-4.242a3.733 3.733 0 0 1-1.06-2.122m-1.061 4.243a6.75 6.75 0 0 1-1.625-6.929m-.496 9.05c-3.068-3.067-3.664-7.67-1.79-11.334M12 12h.008v.008H12V12Z';
const _photo =
    'm2.25 15.75 5.159-5.159a2.25 2.25 0 0 1 3.182 0l5.159 5.159m-1.5-1.5 1.409-1.409a2.25 2.25 0 0 1 3.182 0l2.909 2.909m-18 3.75h16.5a1.5 1.5 0 0 0 1.5-1.5V6a1.5 1.5 0 0 0-1.5-1.5H3.75A1.5 1.5 0 0 0 2.25 6v12a1.5 1.5 0 0 0 1.5 1.5Zm10.5-11.25h.008v.008h-.008V8.25Zm.375 0a.375.375 0 1 1-.75 0 .375.375 0 0 1 .75 0Z';
const _eyeSlash =
    'M3.98 8.223A10.477 10.477 0 0 0 1.934 12C3.226 16.338 7.244 19.5 12 19.5c.993 0 1.953-.138 2.863-.395M6.228 6.228A10.451 10.451 0 0 1 12 4.5c4.756 0 8.773 3.162 10.065 7.498a10.522 10.522 0 0 1-4.293 5.774M6.228 6.228 3 3m3.228 3.228 3.65 3.65m7.894 7.894L21 21m-3.228-3.228-3.65-3.65m0 0a3 3 0 1 0-4.243-4.243m4.242 4.242L9.88 9.88';
const _exclamationCircle =
    'M12 9v3.75m9-.75a9 9 0 1 1-18 0 9 9 0 0 1 18 0Zm-9 3.75h.008v.008H12v-.008Z';
const _arrowUturnLeft = 'M9 15 3 9m0 0 6-6M3 9h12a6 6 0 0 1 0 12h-3';
const _arrowPath =
    'M16.023 9.348h4.992v-.001M2.985 19.644v-4.992m0 0h4.992m-4.993 0 3.181 '
    '3.183a8.25 8.25 0 0 0 13.803-3.7M4.031 9.865a8.25 8.25 0 0 1 13.803-3.7l3.181 '
    '3.182m0-4.991v4.99';
const _arrowUpSolid =
    'M11.47 2.47a.75.75 0 0 1 1.06 0l7.5 7.5a.75.75 0 1 1-1.06 1.06l-6.22-6.22'
    'V21a.75.75 0 0 1-1.5 0V4.81l-6.22 6.22a.75.75 0 1 1-1.06-1.06l7.5-7.5Z';
const _bold =
    'M6.75 3.744h-.753v8.25h7.125a4.125 4.125 0 0 0 0-8.25H6.75Zm0 0v.38m0 16.122h6.747a4.5 4.5 0 0 0 0-9.001h-7.5v9h.753Zm0 0v-.37m0-15.751h6a3.75 3.75 0 1 1 0 7.5h-6m0-7.5v7.5m0 0v8.25m0-8.25h6.375a4.125 4.125 0 0 1 0 8.25H6.75m.747-15.38h4.875a3.375 3.375 0 0 1 0 6.75H7.497v-6.75Zm0 7.5h5.25a3.75 3.75 0 0 1 0 7.5h-5.25v-7.5Z';
const _italic =
    'M5.248 20.246H9.05m0 0h3.696m-3.696 0 5.893-16.502m0 0h-3.697m3.697 0h3.803';
const _underline = 'M17.995 3.744v7.5a6 6 0 1 1-12 0v-7.5m-2.25 16.502h16.5';
const _strikethrough =
    'M12 12a8.912 8.912 0 0 1-.318-.079c-1.585-.424-2.904-1.247-3.76-2.236-.873-1.009-1.265-2.19-.968-3.301.59-2.2 3.663-3.29 6.863-2.432A8.186 8.186 0 0 1 16.5 5.21M6.42 17.81c.857.99 2.176 1.812 3.761 2.237 3.2.858 6.274-.23 6.863-2.431.233-.868.044-1.779-.465-2.617M3.75 12h16.5';
const _codeBracket =
    'M17.25 6.75 22.5 12l-5.25 5.25m-10.5 0L1.5 12l5.25-5.25m7.5-3-4.5 16.5';
const _codeBracketSquare =
    'M14.25 9.75 16.5 12l-2.25 2.25m-4.5 0L7.5 12l2.25-2.25M6 20.25h12A2.25 2.25 0 0 0 20.25 18V6A2.25 2.25 0 0 0 18 3.75H6A2.25 2.25 0 0 0 3.75 6v12A2.25 2.25 0 0 0 6 20.25Z';
const _link =
    'M13.19 8.688a4.5 4.5 0 0 1 1.242 7.244l-4.5 4.5a4.5 4.5 0 0 1-6.364-6.364l1.757-1.757m13.35-.622 1.757-1.757a4.5 4.5 0 0 0-6.364-6.364l-4.5 4.5a4.5 4.5 0 0 0 1.242 7.244';
const _atSymbol =
    'M16.5 12a4.5 4.5 0 1 1-9 0 4.5 4.5 0 0 1 9 0Zm0 0c0 1.657 1.007 3 2.25 3'
    'S21 13.657 21 12a9 9 0 1 0-2.636 6.364M16.5 12V8.25';

// Not a Heroicon (the set has no pin): a push pin in the same outline style.
const _pin = 'M9 3.75h6m-4.5 0V9l-3 3.75v1.5h9v-1.5L13.5 9V3.75M12 14.25V21';
