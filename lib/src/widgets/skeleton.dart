// Building blocks of the loading placeholders; internal. Each placeholder
// follows the real layout's sizes, so nothing jumps when the content arrives.
// ignore_for_file: public_member_api_docs
import 'package:flutter/widgets.dart';

import 'comments_style.dart';

/// A grey block; a circle when [circle].
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    super.key,
    required this.style,
    this.width,
    required this.height,
    this.circle = false,
  });

  /// A circle [size] across, as an avatar.
  const SkeletonBlock.circle({
    super.key,
    required this.style,
    required double size,
  }) : width = size,
       height = size,
       circle = true;

  final CommentsStyle style;
  final double? width;
  final double height;
  final bool circle;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: style.surfaceAlt,
      borderRadius: BorderRadius.circular(
        circle ? height / 2 : style.skeletonRadius,
      ),
    ),
  );
}

/// A bar standing for one line of text: [lineHeight] tall like the line, the
/// bar [height] tall in its middle, [widthFactor] of the width or [width].
class SkeletonLine extends StatelessWidget {
  const SkeletonLine({
    super.key,
    required this.style,
    required this.lineHeight,
    this.widthFactor,
    this.width,
    this.height = 12,
  });

  final CommentsStyle style;
  final double lineHeight;
  final double? widthFactor;
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bar = SkeletonBlock(style: style, width: width, height: height);
    return SizedBox(
      height: lineHeight,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: widthFactor == null
            ? bar
            : FractionallySizedBox(widthFactor: widthFactor, child: bar),
      ),
    );
  }
}
