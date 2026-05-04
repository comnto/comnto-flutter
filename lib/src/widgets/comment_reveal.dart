// Brings the comment a list was opened on into view; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../state/comments_controller.dart';
import 'comments_scope.dart';

/// Scrolls [child] into view, once, when [node] is the comment the list was
/// opened on and some of it is off screen. Nothing marks it.
class CommentReveal extends StatefulWidget {
  const CommentReveal({super.key, required this.node, required this.child});

  final CommentNode node;
  final Widget child;

  @override
  State<CommentReveal> createState() => _CommentRevealState();
}

class _CommentRevealState extends State<CommentReveal> {
  ValueNotifier<String?>? _opened;
  bool _revealed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final opened = CommentsScope.of(context).controller.openedOn;
    if (opened != _opened) {
      _opened?.removeListener(_changed);
      _opened = opened..addListener(_changed);
      _changed();
    }
  }

  @override
  void dispose() {
    _opened?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (_revealed || _opened?.value != widget.node.id) return;
    _revealed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _reveal() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final position = Scrollable.maybeOf(context)?.position;
    if (box == null || position == null || !box.attached) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    final atTop = viewport.getOffsetToReveal(box, 0).offset;
    final atBottom = viewport.getOffsetToReveal(box, 1).offset;
    if (position.pixels <= atTop && position.pixels >= atBottom) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
