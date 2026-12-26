// The site's commenting policy, above the list; internal.
// ignore_for_file: public_member_api_docs

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../rendering/comment_body.dart';
import '../rendering/document.dart';
import '../theming/remote.dart';
import '../theming/tokens.dart';
import 'comments_scope.dart';

final _structureTag = RegExp(
  r'<(/?)(ul|ol|li|p)(?=[\s>/])[^>]*>',
  caseSensitive: false,
);

/// The policy's lists as paragraphs that start with their marker ("•", "1."),
/// since the body parser reads a list item as a plain paragraph. A paragraph
/// inside an item joins the item's own.
String policyHtmlWithListMarkers(String html) {
  final lists = <_ListCounter>[];
  var items = 0;
  final out = StringBuffer();
  var last = 0;
  for (final m in _structureTag.allMatches(html)) {
    out.write(html.substring(last, m.start));
    last = m.end;
    final closing = m[1] == '/';
    switch (m[2]!.toLowerCase()) {
      case 'ul' || 'ol':
        if (!closing) {
          lists.add(_ListCounter(ordered: m[2]!.toLowerCase() == 'ol'));
        } else if (lists.isNotEmpty) {
          lists.removeLast();
        }
      case 'li':
        if (lists.isEmpty) {
          out.write(m[0]);
        } else if (closing) {
          items = math.max(0, items - 1);
          out.write('</p>');
        } else {
          items++;
          out.write('<p>${lists.last.next()} ');
        }
      default:
        if (items == 0) {
          out.write(m[0]);
        } else if (closing) {
          out.write('<br>');
        }
    }
  }
  out.write(html.substring(last));
  return out.toString();
}

class _ListCounter {
  _ListCounter({required this.ordered});

  final bool ordered;
  int _count = 0;

  String next() => ordered ? '${++_count}.' : '•';
}

/// The parsed policy; empty when it has no text.
CommentDocument policyDocument(String html) =>
    CommentDocument.parse(policyHtmlWithListMarkers(html));

/// The policy in a soft box: a few lines, with "Show more" when the text is
/// longer. Draws nothing when the policy has no text.
class SitePolicy extends StatefulWidget {
  const SitePolicy({super.key, required this.html});

  final String html;

  @override
  State<SitePolicy> createState() => _SitePolicyState();
}

class _SitePolicyState extends State<SitePolicy> {
  late CommentDocument _document = policyDocument(widget.html);
  bool _expanded = false;
  bool _overflows = false;

  @override
  void didUpdateWidget(SitePolicy old) {
    super.didUpdateWidget(old);
    if (old.html != widget.html) {
      _document = policyDocument(widget.html);
      _expanded = false;
      _overflows = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_document.plainText().isEmpty) return const SizedBox.shrink();
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(s.policyFontSize) *
        s.policyLineHeight;
    final showMore = _overflows && !_expanded;
    return Padding(
      padding: EdgeInsets.only(bottom: s.policyGap),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: s.surfaceAlt,
          borderRadius: BorderRadius.circular(s.policyRadius),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final lines = constraints.maxWidth >= s.policyWideWidth
                ? s.policyLinesWide
                : s.policyLinesNarrow;
            return Padding(
              padding: s.policyPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LineClamp(
                    maxHeight: _expanded ? null : lines * lineHeight,
                    onOverflow: (value) {
                      if (mounted && value != _overflows) {
                        setState(() => _overflows = value);
                      }
                    },
                    child: CommentBody(
                      document: _document,
                      style: s.policyBodyStyle(),
                      strings: scope.strings,
                      direction: scope.direction,
                      onOpenLink: scope.onOpenLink,
                      onOpenImage: scope.onOpenImage,
                    ),
                  ),
                  if (showMore)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Semantics(
                        button: true,
                        label: scope.strings.policyShowMore,
                        excludeSemantics: true,
                        onTap: () => setState(() => _expanded = true),
                        child: RemoteFocusFill(
                          fill: scope.style.focusFill,
                          onFill: scope.style.onFocusFill,
                          radius: s.buttonRadius,
                          child: InkWell(
                            onTap: () => setState(() => _expanded = true),
                            customBorder: s.buttonShape,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minWidth: s.minTouchWidth,
                              ),
                              // The space above the label is part of its tap
                              // area; the box's own padding is below it.
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: ComntoScale.space3,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: Text(
                                    scope.strings.policyShowMore,
                                    style: TextStyle(
                                      fontSize: s.policyFontSize,
                                      height: 1.2,
                                      fontWeight: s.strongWeight,
                                      color: s.link,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Lays its child out at full height and shows at most [maxHeight] of it
/// (all of it when null), reporting whether anything is cut off. The cut falls
/// where [maxHeight] says, not at a line's edge, so a count of lines is only
/// approximate when paragraphs have space between them.
class _LineClamp extends SingleChildRenderObjectWidget {
  const _LineClamp({
    required this.maxHeight,
    required this.onOverflow,
    required super.child,
  });

  final double? maxHeight;
  final ValueChanged<bool> onOverflow;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLineClamp(maxHeight, onOverflow);

  @override
  void updateRenderObject(BuildContext context, _RenderLineClamp renderObject) {
    renderObject
      ..maxHeight = maxHeight
      ..onOverflow = onOverflow;
  }
}

class _RenderLineClamp extends RenderProxyBox {
  _RenderLineClamp(this._maxHeight, this.onOverflow);

  double? _maxHeight;
  set maxHeight(double? value) {
    if (value == _maxHeight) return;
    _maxHeight = value;
    markNeedsLayout();
  }

  ValueChanged<bool> onOverflow;
  bool _overflows = false;

  Size _fit(BoxConstraints constraints, Size content) => constraints.constrain(
    Size(
      content.width,
      math.min(content.height, _maxHeight ?? double.infinity),
    ),
  );

  BoxConstraints _tall(BoxConstraints c) =>
      c.copyWith(minHeight: 0, maxHeight: double.infinity);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return _fit(constraints, child.getDryLayout(_tall(constraints)));
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_tall(constraints), parentUsesSize: true);
    size = _fit(constraints, child.size);
    final over = child.size.height > size.height + 1;
    if (over != _overflows) {
      _overflows = over;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (attached) onOverflow(over);
      });
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_overflows) {
      super.paint(context, offset);
      return;
    }
    context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      super.paint,
    );
  }
}
