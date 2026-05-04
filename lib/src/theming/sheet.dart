// The package's bottom sheets (link, report, sign-in, menus):
// handle, title, scrolling fields, full-width button; internal.
// ignore_for_file: public_member_api_docs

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

/// Opens [builder]'s [ComntoSheet] from the bottom, over the whole app.
Future<T?> showComntoSheet<T>({
  required BuildContext context,
  required ComntoSheetStyle style,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  // As tall as the content (up to the screen), so it can rise with the
  // keyboard.
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: style.background,
  // No surface tint (Material 3 tints by elevation); the barrier already
  // sets the sheet apart.
  elevation: 0,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(style.radius)),
  ),
  clipBehavior: Clip.antiAlias,
  // The frame draws its own handle; one from the host's theme would be a
  // second.
  showDragHandle: false,
  builder: builder,
);

/// Opens a larger panel the way the platform's menus open: [builder]'s content
/// in a bottom sheet where [menusOpenAsSheets], else in a centred dialog of
/// [width], and of [height] when given (a tall sheet from the bottom of a large
/// screen is a long way from a menu opened by mouse).
Future<T?> showComntoPanel<T>({
  required BuildContext context,
  required ComntoSheetStyle style,
  required WidgetBuilder builder,
  double width = 420,
  double? height,
}) {
  if (menusOpenAsSheets(context)) {
    return showComntoSheet<T>(context: context, style: style, builder: builder);
  }
  return showDialog<T>(
    context: context,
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
        child: builder(context),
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

/// A sheet whose content is one tall list, [heightFactor] of the screen high.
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
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: heightFactor,
      maxChildSize: heightFactor,
      // Released below half way, it snaps to the minimum, which closes it.
      minChildSize: heightFactor / 2,
      snap: true,
      builder: (context, controller) => ComntoSheetFrame(
        style: style,
        hiddenTitle: hiddenTitle,
        child: builder(context, controller),
      ),
    );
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
/// second choice), or [danger] (text only, in the danger colour). Shows a
/// spinner while [busy].
class ComntoSheetButton extends StatelessWidget {
  const ComntoSheetButton({
    super.key,
    required this.style,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.danger = false,
    this.outlined = false,
  });

  final ComntoSheetStyle style;
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool danger;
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
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: withHoverFill(
        FilledButton.styleFrom(
          backgroundColor: s.primary,
          foregroundColor: s.onPrimary,
          disabledBackgroundColor: s.primary.withValues(alpha: busy ? 1 : 0.4),
          disabledForegroundColor: s.onPrimary,
          minimumSize: size,
          shape: shape,
        ),
        s.primaryHover,
      ),
      child: busy
          ? SizedBox.square(
              dimension: ComntoScale.iconList,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: s.onPrimary,
              ),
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
