// The name line of a comment; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A name followed by the rest of its line. The name gives way first: it is cut
/// short (it should ellipsize) to keep the rest beside it. Only when that would
/// leave it narrower than [minNameWidth], as with large text, the rest drops to
/// a line of its own. The first line leaves [endRoom] free at its end.
class MetaLine extends MultiChildRenderObjectWidget {
  MetaLine({
    super.key,
    required Widget name,
    required Widget rest,
    required this.gap,
    required this.endRoom,
    this.minNameWidth = 72,
  }) : super(children: [name, rest]);

  final double gap;
  final double endRoom;
  final double minNameWidth;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderMetaLine(
    gap: gap,
    endRoom: endRoom,
    minNameWidth: minNameWidth,
    direction: Directionality.of(context),
  );

  @override
  void updateRenderObject(BuildContext context, RenderMetaLine renderObject) {
    renderObject
      ..gap = gap
      ..endRoom = endRoom
      ..minNameWidth = minNameWidth
      ..direction = Directionality.of(context)
      ..markNeedsLayout();
  }
}

class _MetaLineParentData extends ContainerBoxParentData<RenderBox> {}

class RenderMetaLine extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _MetaLineParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _MetaLineParentData> {
  RenderMetaLine({
    required this.gap,
    required this.endRoom,
    required this.minNameWidth,
    required this.direction,
  });

  double gap;
  double endRoom;
  double minNameWidth;
  TextDirection direction;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MetaLineParentData) {
      child.parentData = _MetaLineParentData();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final name = firstChild!;
    final rest = lastChild!;
    final width = constraints.maxWidth;
    final restSize = rest.getDryLayout(BoxConstraints(maxWidth: width));
    final nameWidth = name.getMaxIntrinsicWidth(double.infinity);
    final room = width - endRoom - gap - restSize.width;
    final beside =
        room >= (nameWidth < minNameWidth ? nameWidth : minNameWidth);
    final nameSize = name.getDryLayout(
      BoxConstraints(maxWidth: beside ? room : width - endRoom),
    );
    return constraints.constrain(
      Size(
        width,
        beside
            ? (nameSize.height > restSize.height
                  ? nameSize.height
                  : restSize.height)
            : nameSize.height + restSize.height,
      ),
    );
  }

  @override
  void performLayout() {
    final name = firstChild!;
    final rest = lastChild!;
    final width = constraints.maxWidth;
    rest.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final nameWidth = name.getMaxIntrinsicWidth(double.infinity);
    final room = width - endRoom - gap - rest.size.width;
    final beside =
        room >= (nameWidth < minNameWidth ? nameWidth : minNameWidth);
    name.layout(
      BoxConstraints(maxWidth: beside ? room : width - endRoom),
      parentUsesSize: true,
    );
    double x(double start, double childWidth) =>
        direction == TextDirection.ltr ? start : width - start - childWidth;
    final nameData = name.parentData! as _MetaLineParentData;
    final restData = rest.parentData! as _MetaLineParentData;
    if (beside) {
      final height = name.size.height > rest.size.height
          ? name.size.height
          : rest.size.height;
      nameData.offset = Offset(
        x(0, name.size.width),
        (height - name.size.height) / 2,
      );
      restData.offset = Offset(
        x(name.size.width + gap, rest.size.width),
        (height - rest.size.height) / 2,
      );
      size = constraints.constrain(Size(width, height));
    } else {
      nameData.offset = Offset(x(0, name.size.width), 0);
      restData.offset = Offset(x(0, rest.size.width), name.size.height);
      size = constraints.constrain(
        Size(width, name.size.height + rest.size.height),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
