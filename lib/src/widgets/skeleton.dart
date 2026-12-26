// Building blocks of the loading placeholders; internal. Each placeholder
// follows the real layout's sizes, so nothing jumps when the content arrives.
// ignore_for_file: public_member_api_docs
import 'dart:async';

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

/// The root of a loading placeholder: hidden from screen readers, and
/// fading in and out ([SkeletonPulse]).
class SkeletonFrame extends StatelessWidget {
  const SkeletonFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SkeletonPulse(child: ExcludeSemantics(child: child));
}

/// Fades [child] in and out while it shows, so a placeholder reads as
/// loading. Still when the platform asks for no animations.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final _opacity = _controller.drive(
    Tween<double>(
      begin: 1,
      end: 0.45,
    ).chain(CurveTween(curve: Curves.easeInOut)),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}
