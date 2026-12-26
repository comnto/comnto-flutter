// Moving through the comments with a TV remote (or any D-pad); internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show EditorState;
import 'tokens.dart';

/// Whether the comments are moved through with a remote rather than touched:
/// Flutter's own signal for it, which the host sets (the engine never does).
/// Nothing changes for anyone else.
bool remoteNavigation(BuildContext context) =>
    MediaQuery.maybeNavigationModeOf(context) == NavigationMode.directional;

/// Rebuilds [builder] with whether the focus is in the subtree and shown, so
/// that what has it can fill itself and turn its text and icons to the colour
/// on that fill. "Shown" follows Flutter's highlight mode: focus that a touch
/// left behind is not lit.
class FocusLit extends StatefulWidget {
  const FocusLit({super.key, required this.builder});

  // ignore: avoid_positional_boolean_parameters
  final Widget Function(BuildContext context, bool lit) builder;

  @override
  State<FocusLit> createState() => _FocusLitState();
}

class _FocusLitState extends State<FocusLit> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_modeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_modeChanged);
    super.dispose();
  }

  void _modeChanged(FocusHighlightMode _) {
    if (_focused && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lit =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (focused != _focused) setState(() => _focused = focused);
      },
      child: widget.builder(context, lit),
    );
  }
}

/// One focus stop for a whole row (a person, a comment in a profile): what is
/// inside takes no focus of its own, the row is tinted with [tint] while it
/// has the focus, and OK (or a tap) runs [onActivate]. A row with nothing to
/// do still takes the focus, so a remote can move through the list and the
/// list scrolls with it.
class FocusTintRow extends StatefulWidget {
  const FocusTintRow({
    super.key,
    required this.tint,
    required this.child,
    this.onActivate,
    this.radius = BorderRadius.zero,
  });

  final Color tint;
  final VoidCallback? onActivate;
  final BorderRadius radius;
  final Widget child;

  @override
  State<FocusTintRow> createState() => _FocusTintRowState();
}

class _FocusTintRowState extends State<FocusTintRow> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final onActivate = widget.onActivate;
    return FocusableActionDetector(
      onShowFocusHighlight: (lit) => setState(() => _lit = lit),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onActivate?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onActivate,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _lit ? widget.tint : null,
            borderRadius: widget.radius,
          ),
          child: ExcludeFocus(child: widget.child),
        ),
      ),
    );
  }
}

/// In a dialog opened with a remote, puts the focus on the first thing in
/// its content: not the header's close button (Up reaches it, and Back
/// closes the dialog anyway) and never a destructive button. Content that
/// loads later (a profile's comments) takes it when it arrives, unless the
/// focus has gone somewhere in the dialog by then.
class RemoteInitialFocus extends StatefulWidget {
  const RemoteInitialFocus({
    super.key,
    required this.skip,
    required this.child,
  });

  /// Whether a focus stop at this context must not take the first focus.
  final bool Function(BuildContext context) skip;
  final Widget child;

  @override
  State<RemoteInitialFocus> createState() => _RemoteInitialFocusState();
}

class _RemoteInitialFocusState extends State<RemoteInitialFocus> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_place);
  }

  // Runs after each frame until something in the dialog has the focus. It
  // schedules no frames of its own.
  void _place(Duration _) {
    if (!mounted) return;
    final scope = FocusScope.of(context);
    final current = FocusManager.instance.primaryFocus;
    // Something inside already has it (a menu's current choice, or the
    // reader moved).
    if (current != null &&
        current != scope &&
        current.ancestors.contains(scope)) {
      return;
    }
    for (final node in scope.traversalDescendants) {
      final c = node.context;
      if (c == null || widget.skip(c)) continue;
      node.requestFocus();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback(_place);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A row of buttons (or tabs) that remembers which of them had the focus.
/// When an arrow brings the focus back into the row from outside it, it
/// lands on that one rather than on whichever is nearest on screen: Flutter
/// keeps only an undo of the last few moves, wiped by any sideways press,
/// and then chooses by position. Works under a [RemoteTraversal].
class RemoteFocusGroup extends StatefulWidget {
  const RemoteFocusGroup({super.key, required this.child, this.initial});

  final Widget child;

  /// Where the focus lands before any item in the row has had it.
  final FocusNode? initial;

  @override
  State<RemoteFocusGroup> createState() => _RemoteFocusGroupState();
}

class _RemoteFocusGroupState extends State<RemoteFocusGroup> {
  static final _groups = Expando<_RemoteFocusGroupState>();

  final _node = FocusNode(
    debugLabel: 'remote focus group',
    canRequestFocus: false,
    skipTraversal: true,
  );
  FocusNode? _last;

  @override
  void initState() {
    super.initState();
    _groups[_node] = this;
    FocusManager.instance.addListener(_focusMoved);
  }

  void _focusMoved() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus.ancestors.contains(_node)) _last = focus;
  }

  /// The node the focus should take instead of [target], if any.
  static FocusNode? redirect(FocusNode? from, FocusNode target) {
    for (final ancestor in target.ancestors) {
      final group = _groups[ancestor];
      if (group == null) continue;
      if (from != null && from.ancestors.contains(ancestor)) return null;
      final last = group._last ?? group.widget.initial;
      if (last == null ||
          last == target ||
          last.context == null ||
          !last.canRequestFocus ||
          !last.ancestors.contains(ancestor)) {
        return null;
      }
      return last;
    }
    return null;
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusMoved);
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _node, child: widget.child);
}

/// Arrow-key traversal for a subtree moved with a remote: Flutter's own,
/// except that entering a [RemoteFocusGroup] returns to the item it last
/// had.
class RemoteTraversal extends StatelessWidget {
  const RemoteTraversal({
    super.key,
    required this.child,
    this.releaseAtEdges = false,
    this.hold,
    this.focusNode,
  });

  final Widget child;

  /// An arrow with nowhere to go inside (nothing to move to and nothing
  /// left to scroll) is left to the host, unless [hold] says to keep it.
  /// Off in dialogs, so the focus never leaves one for what is behind it.
  final bool releaseAtEdges;
  final bool Function(TraversalDirection direction)? hold;

  /// The node around the subtree, to tell when the focus comes into it.
  final FocusNode? focusNode;

  /// A released arrow reaches the app's own shortcuts too, which come back
  /// to this subtree's action: that second call does nothing.
  static bool _released = false;

  static void _request(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) {
    final target =
        _RemoteFocusGroupState.redirect(
          FocusManager.instance.primaryFocus,
          node,
        ) ??
        node;
    final position = target.context == null
        ? null
        : Scrollable.maybeOf(target.context!)?.position;
    final before = position?.pixels;
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      target,
      alignmentPolicy: alignmentPolicy,
      alignment: alignment,
      duration: duration,
      curve: curve,
    );
    if (position == null || before == null) return;
    // Below a pinned title ([RemoteScrollObstruction]), which scrolling into
    // view does not count: the item's top comes out from under it, unless
    // the item is taller than the room and is being entered from above.
    final view = _visible(target.context!, position);
    if (view == null) return;
    final item = target.rect.shift(Offset(0, before - position.pixels));
    final fits = item.height <= view.height;
    double by = 0;
    if (item.top < view.top &&
        (fits ||
            alignmentPolicy !=
                ScrollPositionAlignmentPolicy.keepVisibleAtEnd)) {
      by = item.top - view.top;
    } else if (fits && item.bottom > view.bottom) {
      // Flutter counts the title against the far edge too, leaving the end
      // of an item entered from above that much past the bottom.
      by = item.bottom - view.bottom;
    }
    if (by == 0) return;
    position.jumpTo(
      (position.pixels + by).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  /// The part of [position]'s view, in global coordinates, that a pinned
  /// title does not cover.
  static Rect? _visible(BuildContext context, ScrollPosition position) {
    final box = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final view = box.localToGlobal(Offset.zero) & box.size;
    final top = remoteTopObstruction(position);
    return Rect.fromLTRB(view.left, view.top + top, view.right, view.bottom);
  }

  static final _directions = {
    LogicalKeyboardKey.arrowUp: TraversalDirection.up,
    LogicalKeyboardKey.arrowDown: TraversalDirection.down,
    LogicalKeyboardKey.arrowLeft: TraversalDirection.left,
    LogicalKeyboardKey.arrowRight: TraversalDirection.right,
  };

  /// The arrows are taken here as well as by the app's shortcuts: a host's
  /// own key handling above the comments (a TV navigation package, say)
  /// sees them before the app's shortcuts do, and would move the focus
  /// without the scrolling above, or not at all where nothing is next.
  /// Text being edited keeps its arrows.
  /// Text being edited keeps its arrows, except Up on its first line and
  /// Down on its last, which leave it: Flutter would keep them in the field,
  /// and a field above a form's buttons would hold the focus for good.
  static bool _caretAtEdge(State editing, TraversalDirection direction) {
    final up = direction == TraversalDirection.up;
    if (!up && direction != TraversalDirection.down) return false;
    final Rect Function(TextPosition)? caretAt = switch (editing) {
      EditableTextState(:final renderEditable) =>
        renderEditable.getLocalRectForCaret,
      EditorState(:final renderEditor) => renderEditor.getLocalRectForCaret,
      _ => null,
    };
    if (caretAt == null || editing is! TextSelectionDelegate) return false;
    final value = (editing as TextSelectionDelegate).textEditingValue;
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) return false;
    // Quill's text ends in a newline that no line holds.
    final last = math.max(
      0,
      value.text.length - (editing is EditorState ? 1 : 0),
    );
    double top(int offset) =>
        caretAt(TextPosition(offset: offset.clamp(0, last))).top;
    final edge = up ? 0 : last;
    return (top(selection.baseOffset) - top(edge)).abs() <= 0.5;
  }

  KeyEventResult _key(FocusNode area, KeyEvent event) {
    final direction = _directions[event.logicalKey];
    if (direction == null || event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return KeyEventResult.ignored;
    State? editing;
    context.visitAncestorElements((element) {
      if (element is StatefulElement && element.state is TextInputClient) {
        editing = element.state;
      }
      return editing == null;
    });
    Object? moved;
    final locked = switch (editing) {
      EditableTextState(:final widget) => widget.readOnly,
      EditorState(:final widget) => widget.config.readOnly,
      _ => false,
    };
    if (editing != null) {
      if (!locked && !_caretAtEdge(editing!, direction)) {
        return KeyEventResult.ignored;
      }
      // The field's own arrow action leaves text fields alone.
      moved = _arrow(direction, area);
    } else {
      final intent = DirectionalFocusIntent(direction);
      final action = Actions.maybeFind<DirectionalFocusIntent>(
        context,
        intent: intent,
      );
      if (action == null) return KeyEventResult.ignored;
      (_, moved) = Actions.of(
        context,
      ).invokeActionIfEnabled(action, intent, context);
    }
    if (moved == false && releaseAtEdges && !(hold?.call(direction) ?? false)) {
      _released = true;
      scheduleMicrotask(() => _released = false);
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode,
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: _key,
    child: Builder(
      builder: (context) {
        final area = Focus.of(context);
        return Actions(
          actions: {
            DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
              onInvoke: (intent) {
                if (_released) return false;
                return _arrow(intent.direction, area);
              },
            ),
          },
          child: FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(requestFocusCallback: _request),
            child: child,
          ),
        );
      },
    ),
  );

  /// Left and Right move only to something in the same row on screen,
  /// inside [area]: Flutter would take the nearest thing below or above
  /// when the row has nothing more, which reads as a jump.
  static bool _sideways(FocusNode node, bool left, FocusNode area) {
    final from = node.rect;
    FocusNode? best;
    var bestDistance = double.infinity;
    for (final candidate in area.traversalDescendants) {
      if (candidate == node || candidate.context == null) continue;
      final rect = candidate.rect;
      if (rect.isEmpty) continue;
      final overlap =
          math.min(from.bottom, rect.bottom) - math.max(from.top, rect.top);
      if (overlap < math.min(from.height, rect.height) / 2) continue;
      final dx = rect.center.dx - from.center.dx;
      if (left ? dx > -1 : dx < 1) continue;
      if (dx.abs() < bestDistance) {
        best = candidate;
        bestDistance = dx.abs();
      }
    }
    if (best == null) return false;
    _request(best);
    return true;
  }

  /// Up and Down as Android's own scrolling views take them
  /// (`ScrollView.arrowScroll`): when what is next is more than half a
  /// screen beyond the edge, or there is nothing, the view scrolls half a
  /// screen instead of moving the focus, so nothing between is skipped. And
  /// first, a focused item still running past the edge (a long comment, a
  /// big picture) is scrolled through to its end before the focus leaves it.
  /// Whether anything moved or scrolled.
  static bool _arrow(TraversalDirection direction, FocusNode area) {
    final node = FocusManager.instance.primaryFocus;
    if (node == null) return false;
    final vertical =
        direction == TraversalDirection.up ||
        direction == TraversalDirection.down;
    if (!vertical) {
      return _sideways(node, direction == TraversalDirection.left, area);
    }
    final scrollable = node.context == null
        ? null
        : Scrollable.maybeOf(node.context!);
    final box = scrollable?.context.findRenderObject();
    if (!vertical ||
        scrollable == null ||
        scrollable.position.axis != Axis.vertical ||
        box is! RenderBox ||
        !box.hasSize) {
      return node.focusInDirection(direction);
    }
    final position = scrollable.position;
    final whole = box.localToGlobal(Offset.zero) & box.size;
    final view = Rect.fromLTRB(
      whole.left,
      whole.top + remoteTopObstruction(position),
      whole.right,
      whole.bottom,
    );
    final down = direction == TraversalDirection.down;
    final jump = view.height / 2;

    bool scrollBy(double distance) {
      final target = (position.pixels + (down ? distance : -distance)).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (target == position.pixels) return false;
      unawaited(
        position.animateTo(
          target,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        ),
      );
      return true;
    }

    final item = node.rect;
    final rest = down ? item.bottom - view.bottom : view.top - item.top;
    if (rest > 1) return scrollBy(math.min(rest, jump));
    final before = position.pixels;
    // The focus itself moves after this frame; the scope knows at once.
    final moved = node.focusInDirection(direction);
    final next = node.nearestScope?.focusedChild;
    if (!moved || next == null || next == node) return scrollBy(jump);
    if (next.context == null ||
        Scrollable.maybeOf(next.context!)?.position != position) {
      return true;
    }
    // Where it was before moving the focus scrolled it into view.
    final was = next.rect.shift(Offset(0, position.pixels - before));
    final beyond = down ? was.top - view.bottom : view.top - was.bottom;
    if (beyond > jump) {
      node.requestFocus();
      position.jumpTo(before);
      scrollBy(jump);
    }
    return true;
  }
}

/// A [TabBar] moved with a remote, as TV tab rows work: the tab with the
/// focus is the open one, Left and Right step between the tabs (in reading
/// order on either side) and stop at the ends, and coming back to the row
/// lands on the open tab.
class RemoteTabs extends StatefulWidget {
  const RemoteTabs({super.key, required this.controller, required this.child});

  final TabController controller;
  final Widget child;

  @override
  State<RemoteTabs> createState() => _RemoteTabsState();
}

class _RemoteTabsState extends State<RemoteTabs> {
  final _node = FocusNode(
    debugLabel: 'remote tabs',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusMoved);
  }

  /// The tabs' own focus nodes, in the controller's order.
  List<FocusNode> _tabs() {
    final tabs = _node.traversalDescendants.toList()
      ..sort((a, b) => a.rect.left.compareTo(b.rect.left));
    return Directionality.of(context) == TextDirection.rtl
        ? tabs.reversed.toList()
        : tabs;
  }

  void _focusMoved() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || !focus.ancestors.contains(_node)) return;
    final index = _tabs().indexOf(focus);
    if (index >= 0 && index != widget.controller.index) {
      widget.controller.animateTo(index);
    }
  }

  void _step(TraversalDirection direction) {
    final tabs = _tabs();
    final focus = FocusManager.instance.primaryFocus;
    final at = focus == null ? -1 : tabs.indexOf(focus);
    if (at < 0) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final forward = (direction == TraversalDirection.right) != rtl;
    final next = at + (forward ? 1 : -1);
    if (next < 0 || next >= tabs.length) return;
    tabs[next].requestFocus();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusMoved);
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RemoteFocusGroup(
    child: Focus(
      focusNode: _node,
      child: Actions(
        actions: {
          DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
            onInvoke: (intent) {
              switch (intent.direction) {
                case TraversalDirection.left:
                case TraversalDirection.right:
                  _step(intent.direction);
                case TraversalDirection.up:
                case TraversalDirection.down:
                  FocusManager.instance.primaryFocus?.focusInDirection(
                    intent.direction,
                  );
              }
              return null;
            },
          ),
        },
        child: widget.child,
      ),
    ),
  );
}

/// [RemoteTabs] around [child] with a remote; [child] alone otherwise.
class RemoteTabsIf extends StatelessWidget {
  const RemoteTabsIf({
    super.key,
    required this.controller,
    required this.child,
  });

  final TabController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => remoteNavigation(context)
      ? RemoteTabs(controller: controller, child: child)
      : child;
}

/// [base] for a Material button that, with a remote, fills with [fill] while
/// it has the focus, its text and icon turned to [onFill]; [base] unchanged
/// otherwise. The icon must take its colour from the button (no colour of
/// its own) for [onFill] to reach it.
ButtonStyle remoteFocusStyle(
  BuildContext context,
  ButtonStyle base, {
  required Color fill,
  required Color onFill,
}) {
  if (!remoteNavigation(context)) return base;
  bool lit(Set<WidgetState> states) =>
      states.contains(WidgetState.focused) &&
      !states.contains(WidgetState.disabled) &&
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
  WidgetStateProperty<Color?> or(
    WidgetStateProperty<Color?>? own,
    Color focused,
  ) => WidgetStateProperty.resolveWith(
    (states) => lit(states) ? focused : own?.resolve(states),
  );
  return base.copyWith(
    backgroundColor: or(base.backgroundColor, fill),
    foregroundColor: or(base.foregroundColor, onFill),
    iconColor: or(base.iconColor, onFill),
    overlayColor: or(base.overlayColor, const Color(0x00000000)),
    side: WidgetStateProperty.resolveWith(
      (states) =>
          lit(states) ? BorderSide(color: fill) : base.side?.resolve(states),
    ),
  );
}

/// With a remote, a text-and-icon control (an [InkWell] with no fill of its
/// own) that fills with [fill] while it has the focus, everything drawn in
/// it turned to [onFill], whatever colours it was given. Not for anything
/// holding a picture: it would turn to a silhouette.
class RemoteFocusFill extends StatelessWidget {
  const RemoteFocusFill({
    super.key,
    required this.fill,
    required this.onFill,
    required this.child,
    this.radius,
    this.minFillHeight,
    this.fillOutset = 0,
  });

  final Color fill;
  final Color onFill;

  /// The fill's corner radius (`CommentsStyle.buttonRadius`); a pill when
  /// null.
  final double? radius;
  final Widget child;

  /// When set, the fill is a pill at least this tall and [fillOutset] wider
  /// on each side, drawn beyond the control's own box so that the layout
  /// around it does not move.
  final double? minFillHeight;
  final double fillOutset;

  @override
  Widget build(BuildContext context) {
    if (!remoteNavigation(context)) return child;
    return FocusLit(
      // The same widgets lit or not, so the control keeps its focus.
      builder: (context, lit) => _fill(
        lit,
        ColorFiltered(
          colorFilter: lit
              ? ColorFilter.mode(onFill, BlendMode.srcIn)
              : const ColorFilter.mode(Color(0x00000000), BlendMode.dst),
          // The control's own focus highlight would show through the
          // filter as a tint.
          child: Theme(
            data: Theme.of(
              context,
            ).copyWith(focusColor: const Color(0x00000000)),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _fill(bool lit, Widget content) {
    final minHeight = minFillHeight;
    if (minHeight == null) {
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: lit ? fill : null,
          shape: buttonShapeFor(radius),
        ),
        child: content,
      );
    }
    return CustomPaint(
      painter: _PillPainter(
        lit ? fill : null,
        minHeight: minHeight,
        outset: fillOutset,
        radius: radius,
      ),
      child: content,
    );
  }
}

class _PillPainter extends CustomPainter {
  _PillPainter(
    this.color, {
    required this.minHeight,
    required this.outset,
    required this.radius,
  });

  final Color? color;
  final double minHeight;
  final double outset;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    final color = this.color;
    if (color == null) return;
    final height = size.height < minHeight ? minHeight : size.height;
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width + 2 * outset,
      height: height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        Radius.circular(math.min(radius ?? height / 2, height / 2)),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_PillPainter old) =>
      old.color != color ||
      old.minHeight != minHeight ||
      old.outset != outset ||
      old.radius != radius;
}

final _obstructions = Expando<double>('remote top obstruction');

/// How much of [position]'s view a pinned title covers at the top, while a
/// [RemoteScrollObstruction] is in it; 0 otherwise.
double remoteTopObstruction(ScrollPosition position) =>
    _obstructions[position] ?? 0;

/// Marks [child] as pinned over the top [extent] of the view it scrolls in,
/// so that moving the focus with a remote keeps items out from under it.
class RemoteScrollObstruction extends StatefulWidget {
  const RemoteScrollObstruction({
    super.key,
    required this.extent,
    required this.child,
  });

  final double extent;
  final Widget child;

  @override
  State<RemoteScrollObstruction> createState() =>
      _RemoteScrollObstructionState();
}

class _RemoteScrollObstructionState extends State<RemoteScrollObstruction> {
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _register();
  }

  @override
  void didUpdateWidget(RemoteScrollObstruction old) {
    super.didUpdateWidget(old);
    _register();
  }

  void _register() {
    final position = Scrollable.maybeOf(context)?.position;
    if (_position != null && _position != position) {
      _obstructions[_position!] = null;
    }
    _position = position;
    if (position != null) _obstructions[position] = widget.extent;
  }

  @override
  void dispose() {
    if (_position case final p?) _obstructions[p] = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// With a remote, a text field is a stop like any other until OK: reaching it
/// opens no keyboard and the arrows pass through it, as on Android TV, so a
/// form's fields can be crossed on the way to its buttons. OK starts editing,
/// and with it the keyboard; leaving the field ends it. [builder] gets
/// `locked`, for the field's `readOnly`. Never locked without a remote.
class RemoteEditGate extends StatefulWidget {
  const RemoteEditGate({
    super.key,
    required this.builder,
    this.editing = false,
  });

  final Widget Function(BuildContext context, {required bool locked}) builder;

  /// Starts out editing: for a field that only gets the focus because OK on
  /// something else opened it (the composer).
  final bool editing;

  @override
  State<RemoteEditGate> createState() => _RemoteEditGateState();
}

class _RemoteEditGateState extends State<RemoteEditGate> {
  late bool _editing = widget.editing;

  static final _ok = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.gameButtonA,
  };

  @override
  Widget build(BuildContext context) {
    if (!remoteNavigation(context)) {
      return widget.builder(context, locked: false);
    }
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (focused) {
        if (!focused && _editing) setState(() => _editing = false);
      },
      onKeyEvent: (node, event) {
        if (_editing ||
            event is! KeyDownEvent ||
            !_ok.contains(event.logicalKey)) {
          return KeyEventResult.ignored;
        }
        setState(() => _editing = true);
        return KeyEventResult.handled;
      },
      child: widget.builder(context, locked: !_editing),
    );
  }
}
