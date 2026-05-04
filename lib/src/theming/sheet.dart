// The package's bottom sheets (link, report, sign-in, menus):
// handle, title, scrolling fields, full-width button; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'coarse_pointer.dart'
    if (dart.library.js_interop) 'coarse_pointer_web.dart';
import 'icons.dart';
import 'tokens.dart';

@immutable
class ComntoSheetStyle {
  const ComntoSheetStyle({
    required this.background,
    required this.handleColor,
    required this.titleStyle,
    required this.iconColor,
    required this.primary,
    this.primaryHover,
    required this.onPrimary,
    required this.danger,
    this.dangerHover,
    this.onDanger = const Color(0xFFFFFFFF),
    this.radius = ComntoScale.radiusSheet,
    this.padding = ComntoScale.space4,
    this.gap = ComntoScale.space3,
    this.buttonHeight = ComntoScale.tap,
    this.closeIcon,
    this.dragHandleColor,
    this.colors,
    this.textTheme,
    this.fontFamily,
    this.fontFamilyFallback,
    this.maxHeight,
    this.barrierColor,
    this.passThrough = false,
  });

  final Color background;

  /// The outlines of second-choice buttons, and the drag handle unless
  /// [dragHandleColor] is set.
  final Color handleColor;

  /// The drag handle.
  final Color? dragHandleColor;
  final TextStyle titleStyle;

  /// A title centred over a sheet that has no close button: the same title,
  /// only centred.
  TextStyle get centeredTitleStyle => titleStyle;

  /// The close button.
  final Color iconColor;

  /// The main button, filled.
  final Color primary;

  /// The main button under a mouse pointer; null keeps [primary].
  final Color? primaryHover;
  final Color onPrimary;

  /// Destructive buttons (remove, delete) and error text.
  final Color danger;

  /// A filled danger button under a mouse pointer; null keeps [danger].
  final Color? dangerHover;

  /// Text on a filled danger button.
  final Color onDanger;

  /// Top corners.
  final double radius;

  /// Around the content.
  final double padding;

  /// Between the fields and before the buttons.
  final double gap;
  final double buttonHeight;

  /// The palette a sheet's fields and buttons are themed with; null keeps the
  /// ambient theme.
  final ComntoColors? colors;

  /// The text theme its fields and buttons read; null: the scale's.
  final TextTheme? textTheme;

  /// Defaults to the x-mark of [CommentsIcons].
  final CommentsIcon? closeIcon;

  /// The sheet opens over the whole app, outside the comments' own font,
  /// so it applies it again; null keeps the host's font.
  final String? fontFamily;
  final List<String>? fontFamilyFallback;

  /// The tallest a sheet may be above the keyboard; null: the screen.
  final double Function(BuildContext context)? maxHeight;

  /// The dimming behind the sheets that allow it (see [showComntoSheet]);
  /// null keeps the theme's.
  final Color? barrierColor;

  /// Whether taps outside the sheets that allow it reach what is behind them.
  final bool passThrough;
}

/// Windows narrower than this count as phones on the web.
const narrowWindowWidth = 600.0;

/// Whether menus and panels open as bottom sheets rather than as dropdowns and
/// dialogs.
///
/// In an app it is the platform and never the screen's size, so a device looks
/// the same in portrait and landscape: phones and tablets get sheets, computers
/// dropdowns. On the web it is [webMenusOpenAsSheets].
bool menusOpenAsSheets(BuildContext context) {
  final platform = defaultTargetPlatform;
  final mobile =
      platform == TargetPlatform.android ||
      platform == TargetPlatform.iOS ||
      platform == TargetPlatform.fuchsia;
  if (!kIsWeb) return mobile;
  return webMenusOpenAsSheets(
    width: MediaQuery.sizeOf(context).width,
    touch: mobile || browserPointerIsCoarse,
  );
}

/// A browser's window can be any size on any device, so on the web sheets go to
/// a narrow window or a touch device, and only a wide window with a mouse gets
/// dropdowns and dialogs.
bool webMenusOpenAsSheets({required double width, required bool touch}) =>
    touch || width < narrowWindowWidth;

/// Marks what the package's sheets and dialogs show, so one opened from
/// inside another is known to be on top of it.
class _InComntoSheet extends InheritedWidget {
  const _InComntoSheet({required super.child});

  @override
  bool updateShouldNotify(_InComntoSheet oldWidget) => false;
}

/// Whether [context] is inside one of the package's sheets or dialogs.
bool _onTopOfSheet(BuildContext context) =>
    context.getInheritedWidgetOfExactType<_InComntoSheet>() != null;

/// Opens [builder]'s [ComntoSheet] from the bottom, over the whole app.
///
/// [passThrough] marks the sheets for browsing while the host's content stays
/// in view (profile, likes): only they take the style's
/// [ComntoSheetStyle.barrierColor] and, with [ComntoSheetStyle.passThrough],
/// have no barrier, so taps outside them reach what is behind. Every other
/// sheet (composer, menus, forms, confirmations) dims as usual and closes on
/// a tap outside. So does a marked one opened on top of another sheet or
/// dialog, so that the top one stays in focus.
Future<T?> showComntoSheet<T>({
  required BuildContext context,
  required ComntoSheetStyle style,
  required WidgetBuilder builder,
  bool passThrough = false,
}) {
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(style.radius)),
  );
  final hostLook = passThrough && !_onTopOfSheet(context);
  // The route's own surface is left clear: _ScrollDragSurface draws the sheet,
  // so that it can slide down under a list dragged past its top.
  Widget capped(BuildContext context) => _InComntoSheet(
    child: _ScrollDragSurface(
      color: style.background,
      shape: shape,
      child: _SheetCap(maxHeight: style.maxHeight, child: builder(context)),
    ),
  );
  if (!(hostLook && style.passThrough)) {
    return showModalBottomSheet<T>(
      context: context,
      // As tall as the content (up to the screen), so it can rise with the
      // keyboard.
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: hostLook ? style.barrierColor : null,
      // No surface tint (Material 3 tints by elevation); the barrier already
      // sets the sheet apart.
      elevation: 0,
      shape: shape,
      clipBehavior: Clip.none,
      // The frame draws its own handle; one from the host's theme would be a
      // second.
      showDragHandle: false,
      builder: capped,
    );
  }
  // What showModalBottomSheet pushes, with the barrier left out.
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  return navigator.push(
    _PassThroughSheetRoute<T>(
      builder: capped,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: true,
      useSafeArea: true,
      barrierLabel: localizations.scrimLabel,
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: shape,
      clipBehavior: Clip.none,
      showDragHandle: false,
    ),
  );
}

/// A modal bottom sheet without a barrier: a tap outside it neither closes it
/// nor stops there, so what is behind stays usable. Back, dragging and the
/// keyboard work as in any modal sheet.
class _PassThroughSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _PassThroughSheetRoute({
    required super.builder,
    required super.capturedThemes,
    required super.isScrollControlled,
    required super.useSafeArea,
    required super.barrierLabel,
    required super.backgroundColor,
    required super.elevation,
    required super.shape,
    required super.clipBehavior,
    required super.showDragHandle,
  });

  // The barrier's overlay entry stays, empty: nothing in it takes a hit.
  @override
  Widget buildModalBarrier() => const SizedBox.shrink();
}

/// Draws the sheet, and lets a list inside it hand a downward drag to the sheet
/// once the list is at its top, as `modal_bottom_sheet` does: the sheet follows
/// the finger, and on release closes or springs back by Material's own rule for
/// dragging a sheet (faster than 700 px/s down, or more than half its height).
/// Without it the list takes the whole drag and shows its overscroll at the
/// top, since Material's sheet only drags where nothing scrolls.
///
/// Every vertical scroll view in the sheet gets [_ScrollDragPhysics] through
/// the scroll configuration. A [ComntoListSheet] puts the host's back: its
/// [DraggableScrollableSheet] already does this.
class _ScrollDragSurface extends StatefulWidget {
  const _ScrollDragSurface({
    required this.color,
    required this.shape,
    required this.child,
  });

  final Color color;
  final ShapeBorder shape;
  final Widget child;

  @override
  State<_ScrollDragSurface> createState() => _ScrollDragSurfaceState();
}

class _ScrollDragSurfaceState extends State<_ScrollDragSurface>
    with SingleTickerProviderStateMixin {
  /// How far the sheet is pulled down from where it stands.
  final _offset = ValueNotifier<double>(0);

  /// Springs the sheet back when let go short of closing.
  late final AnimationController _back;
  double _releasedAt = 0;

  @override
  void initState() {
    super.initState();
    _back = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..addListener(_springBack);
  }

  bool _dragging = false;
  bool _closing = false;

  // Material's numbers for dragging a sheet (bottom_sheet.dart).
  static const _minFlingVelocity = 700.0;
  static const _closeProgressThreshold = 0.5;

  double get _height => context.size?.height ?? 0;

  /// Moves the sheet by [delta] (down is positive) and returns what is left
  /// for the list: nothing while the sheet is pulled down, the rest of an
  /// upward drag once it is back in place.
  double _move(double delta) {
    if (_closing) return 0;
    _back.stop();
    _dragging = true;
    final from = _offset.value;
    final to = math.max(0.0, from + delta);
    _offset.value = to;
    return delta - (to - from);
  }

  /// The drag that moved the sheet ended at [velocity] (down is positive).
  void _release(double velocity) {
    _dragging = false;
    final height = _height;
    if (_offset.value == 0 || height == 0) return;
    if (velocity > _minFlingVelocity ||
        _offset.value / height > _closeProgressThreshold) {
      _closing = true;
      // The route slides away from where the finger left the sheet.
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent) Navigator.of(context).pop();
      return;
    }
    _releasedAt = _offset.value;
    unawaited(_back.forward(from: 0));
  }

  void _springBack() {
    _offset.value =
        _releasedAt * (1 - Easing.legacyDecelerate.transform(_back.value));
  }

  @override
  void dispose() {
    _back.dispose();
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = ScrollConfiguration.of(context);
    return _ScrollDragScope(
      base: base,
      child: ScrollConfiguration(
        behavior: base.copyWith(
          physics: _ScrollDragPhysics(
            this,
            parent: base.getScrollPhysics(context),
          ),
        ),
        child: ValueListenableBuilder<double>(
          valueListenable: _offset,
          builder: (context, offset, child) =>
              Transform.translate(offset: Offset(0, offset), child: child),
          child: Material(
            color: widget.color,
            shape: widget.shape,
            clipBehavior: Clip.antiAlias,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// The scroll configuration a sheet was opened with, for a [ComntoListSheet]
/// to put back.
class _ScrollDragScope extends InheritedWidget {
  const _ScrollDragScope({required this.base, required super.child});

  final ScrollBehavior base;

  @override
  bool updateShouldNotify(_ScrollDragScope oldWidget) => base != oldWidget.base;
}

/// Hands a vertical list's drag to its sheet: down while the list is at its
/// top, and all of it while the sheet is pulled down.
class _ScrollDragPhysics extends ScrollPhysics {
  const _ScrollDragPhysics(this.sheet, {super.parent});

  final _ScrollDragSurfaceState sheet;

  @override
  _ScrollDragPhysics applyTo(ScrollPhysics? ancestor) =>
      _ScrollDragPhysics(sheet, parent: buildParent(ancestor));

  bool _handles(ScrollMetrics position) =>
      position.axisDirection == AxisDirection.down;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (_handles(position) &&
        (sheet._offset.value > 0 ||
            (offset > 0 && position.pixels <= position.minScrollExtent))) {
      return super.applyPhysicsToUserOffset(position, sheet._move(offset));
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (_handles(position) && sheet._dragging) {
      // A scroll's velocity is the other way round from the finger's.
      sheet._release(-velocity);
      return super.createBallisticSimulation(position, 0);
    }
    return super.createBallisticSimulation(position, velocity);
  }
}

/// Caps a sheet's height at [maxHeight] above the keyboard.
class _SheetCap extends StatelessWidget {
  const _SheetCap({required this.maxHeight, required this.child});

  final double Function(BuildContext context)? maxHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final maxHeight = this.maxHeight;
    if (maxHeight == null) return child;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.max(0, maxHeight(context)) + keyboard,
      ),
      child: child,
    );
  }
}

/// Opens a larger panel the way the platform's menus open: [builder]'s content
/// in a bottom sheet where [menusOpenAsSheets], else in a centred dialog of
/// [width], and of [height] when given (a tall sheet from the bottom of a large
/// screen is a long way from a menu opened by mouse). [passThrough] and the
/// barrier colour: see [showComntoSheet]; a dialog always has its barrier.
Future<T?> showComntoPanel<T>({
  required BuildContext context,
  required ComntoSheetStyle style,
  required WidgetBuilder builder,
  double width = 420,
  double? height,
  bool passThrough = false,
}) {
  if (menusOpenAsSheets(context)) {
    return showComntoSheet<T>(
      context: context,
      style: style,
      builder: builder,
      passThrough: passThrough,
    );
  }
  return showDialog<T>(
    context: context,
    barrierColor: passThrough && !_onTopOfSheet(context)
        ? style.barrierColor
        : null,
    builder: (context) => Dialog(
      backgroundColor: style.background,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(style.radius),
      ),
      child: ConstrainedBox(
        constraints: height == null
            ? BoxConstraints(maxWidth: width)
            : BoxConstraints.tightFor(width: width, height: height),
        child: _InComntoSheet(child: builder(context)),
      ),
    ),
  );
}

/// What every sheet has: the font, room for the keyboard and the home
/// indicator, and the drag handle above [child].
class ComntoSheetFrame extends StatelessWidget {
  const ComntoSheetFrame({
    super.key,
    required this.style,
    required this.child,
    this.handle = true,
    this.hiddenTitle,
  });

  final ComntoSheetStyle style;
  final Widget child;

  /// False where nothing can be dragged (a dialog).
  final bool handle;

  /// What screen readers announce for a sheet with no visible title. Carried by
  /// the handle.
  final String? hiddenTitle;

  @override
  Widget build(BuildContext context) {
    final s = style;
    final insets = MediaQuery.viewInsetsOf(context);
    return ComntoThemeScope(
      colors: s.colors,
      textTheme: s.textTheme,
      fontFamily: s.fontFamily,
      fontFamilyFallback: s.fontFamilyFallback,
      child: Padding(
        padding: EdgeInsets.only(bottom: insets.bottom),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (handle)
                Semantics(
                  container: true,
                  header: hiddenTitle != null,
                  label: hiddenTitle,
                  child: Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        vertical: ComntoScale.space2,
                      ),
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: s.dragHandleColor ?? s.handleColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sheet whose content is one tall list, [heightFactor] of the screen high,
/// or as high as the style's [ComntoSheetStyle.maxHeight] allows.
/// [builder] gets the controller the list must use, so that dragging the list
/// down from its top closes the sheet just as dragging the handle does. In a
/// [dialog] the controller is null.
class ComntoListSheet extends StatelessWidget {
  const ComntoListSheet({
    super.key,
    required this.style,
    required this.heightFactor,
    required this.dialog,
    required this.hiddenTitle,
    required this.builder,
  });

  final ComntoSheetStyle style;
  final double heightFactor;
  final bool dialog;
  final String hiddenTitle;
  final Widget Function(BuildContext context, ScrollController? controller)
  builder;

  @override
  Widget build(BuildContext context) {
    if (dialog) {
      return ComntoSheetFrame(
        style: style,
        handle: false,
        child: builder(context, null),
      );
    }
    // Under a cap the sheet's room is already the cap (see _SheetCap).
    final factor = style.maxHeight == null ? heightFactor : 1.0;
    final sheet = DraggableScrollableSheet(
      expand: false,
      initialChildSize: factor,
      maxChildSize: factor,
      // Released below half way, it snaps to the minimum, which closes it.
      minChildSize: factor / 2,
      snap: true,
      builder: (context, controller) => ComntoSheetFrame(
        style: style,
        hiddenTitle: hiddenTitle,
        child: builder(context, controller),
      ),
    );
    // The sheet already follows its list; _ScrollDragPhysics would pull twice.
    final base = context
        .getInheritedWidgetOfExactType<_ScrollDragScope>()
        ?.base;
    if (base == null) return sheet;
    return ScrollConfiguration(behavior: base, child: sheet);
  }
}

/// A sheet's [title]: at the start with a close button, or centred and larger
/// without one.
class ComntoSheetHeader extends StatelessWidget {
  const ComntoSheetHeader({
    super.key,
    required this.style,
    required this.title,
    required this.closeLabel,
    this.onClose,
  });

  final ComntoSheetStyle style;
  final String title;

  /// The close button's tooltip (its screen-reader name). Null for a sheet with
  /// no close button, which closes by dragging or a tap outside.
  final String? closeLabel;

  /// Defaults to closing the sheet.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final s = style;
    final closeLabel = this.closeLabel;
    if (closeLabel == null) {
      return Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          s.padding,
          ComntoScale.space1,
          s.padding,
          ComntoScale.space3,
        ),
        child: Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: s.centeredTitleStyle,
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: s.padding,
        end: ComntoScale.space1,
        top: ComntoScale.space1,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: s.titleStyle),
            ),
          ),
          IconButton(
            tooltip: closeLabel,
            onPressed: onClose ?? () => Navigator.of(context).pop(),
            icon: CommentsIconView(
              s.closeIcon ?? const CommentsIcons().close,
              size: ComntoScale.iconMenu,
              color: s.iconColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// A sheet's content: drag handle, [title] (see [ComntoSheetHeader]), [body]
/// (scrolls when the screen or the room above the keyboard is short) and
/// [actions] (full-width buttons) kept in view above the keyboard.
class ComntoSheet extends StatelessWidget {
  const ComntoSheet({
    super.key,
    required this.style,
    required this.title,
    required this.closeLabel,
    required this.body,
    this.actions = const [],
    this.onClose,
    this.handle = true,
  });

  final ComntoSheetStyle style;
  final String title;

  /// False where nothing can be dragged (a dialog).
  final bool handle;

  /// See [ComntoSheetHeader.closeLabel].
  final String? closeLabel;
  final Widget body;
  final List<Widget> actions;

  /// Defaults to closing the sheet.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final s = style;
    return ComntoSheetFrame(
      style: s,
      handle: handle,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ComntoSheetHeader(
            style: s,
            title: title,
            closeLabel: closeLabel,
            onClose: onClose,
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: s.padding),
              child: body,
            ),
          ),
          if (actions.isNotEmpty)
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                s.padding,
                s.gap,
                s.padding,
                s.padding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: ComntoScale.space2,
                children: actions,
              ),
            )
          else
            SizedBox(height: s.padding),
        ],
      ),
    );
  }
}

/// A full-width sheet button: filled in the primary colour, [outlined] (a
/// second choice), [danger] (text only, in the danger colour, for a
/// destructive second choice), or [dangerFilled] (filled in the danger
/// colour, for a destructive main choice such as a confirmed delete). Shows a
/// spinner while [busy].
class ComntoSheetButton extends StatelessWidget {
  const ComntoSheetButton({
    super.key,
    required this.style,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.danger = false,
    this.dangerFilled = false,
    this.outlined = false,
  });

  final ComntoSheetStyle style;
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool danger;
  final bool dangerFilled;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final s = style;
    const shape = StadiumBorder();
    final size = Size.fromHeight(s.buttonHeight);
    if (danger) {
      return TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: s.danger,
          minimumSize: size,
          shape: shape,
        ),
        child: Text(label),
      );
    }
    if (outlined) {
      return OutlinedButton(
        onPressed: busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: s.titleStyle.color,
          side: BorderSide(color: s.handleColor),
          minimumSize: size,
          shape: shape,
        ),
        child: Text(label),
      );
    }
    final fill = dangerFilled ? s.danger : s.primary;
    final onFill = dangerFilled ? s.onDanger : s.onPrimary;
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: withHoverFill(
        FilledButton.styleFrom(
          backgroundColor: fill,
          foregroundColor: onFill,
          disabledBackgroundColor: fill.withValues(alpha: busy ? 1 : 0.4),
          disabledForegroundColor: onFill,
          minimumSize: size,
          shape: shape,
        ),
        dangerFilled ? s.dangerHover : s.primaryHover,
      ),
      child: busy
          ? SizedBox.square(
              dimension: ComntoScale.iconList,
              child: CircularProgressIndicator(strokeWidth: 2, color: onFill),
            )
          : Text(label),
    );
  }
}

/// [base] with [hover] as its fill under a mouse pointer, in place of the
/// faint overlay Material adds (the web widget swaps the colour). Only a
/// mouse hovers, so touch is unchanged.
ButtonStyle withHoverFill(ButtonStyle base, Color? hover) {
  if (hover == null) return base;
  bool hovered(Set<WidgetState> states) =>
      states.contains(WidgetState.hovered) &&
      !states.contains(WidgetState.disabled);
  return base.copyWith(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          hovered(states) ? hover : base.backgroundColor?.resolve(states),
    ),
    overlayColor: WidgetStateProperty.resolveWith(
      (states) => hovered(states) && !states.contains(WidgetState.pressed)
          ? const Color(0x00000000)
          : base.overlayColor?.resolve(states),
    ),
  );
}
