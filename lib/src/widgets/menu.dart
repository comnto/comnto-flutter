// The menus of the sort chip and the ⋯ button: a bottom sheet on phones and
// tablets, a compact dropdown on computers; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';

import '../theming/icons.dart';
import '../theming/sheet.dart';
import 'comments_style.dart';

class CommentsMenuItem<T> {
  const CommentsMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.sheetIcon,
    this.color,
    this.checked = false,
  });

  final T value;
  final String label;

  /// Before the label.
  final CommentsIcon? icon;

  /// Before the label in the sheet, where every row has an icon; [icon] when
  /// null.
  final CommentsIcon? sheetIcon;

  /// Label and icon colour; the style's text colour when null.
  final Color? color;

  /// Shows a small check after the label (the current choice).
  final bool checked;
}

/// A menu opened by the widget [builder] returns (it gets the function that
/// opens or closes it): a bottom sheet with [title] where [menusOpenAsSheets],
/// else a dropdown as wide as its longest label, with short rows.
class CommentsMenu<T> extends StatelessWidget {
  const CommentsMenu({
    super.key,
    required this.style,
    required this.title,
    required this.items,
    required this.onSelected,
    required this.builder,
    this.alignmentOffset = Offset.zero,
    this.titleInDropdown = false,
    this.titleInSheet = false,
  });

  final CommentsStyle style;

  /// What the menu is. Screen readers get it in a sheet; it shows only with
  /// [titleInSheet] or [titleInDropdown].
  final String title;
  final List<CommentsMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final Widget Function(BuildContext context, VoidCallback toggle) builder;

  /// Moves the dropdown from its place under the start of [builder]'s widget.
  final Offset alignmentOffset;

  /// Heads the dropdown with [title].
  final bool titleInDropdown;

  /// Heads the sheet with [title].
  final bool titleInSheet;

  Future<void> _openSheet(BuildContext context) async {
    final chosen = await showComntoSheet<T>(
      context: context,
      style: style.sheetStyle,
      builder: (_) => CommentsMenuSheet<T>(
        style: style,
        title: title,
        showTitle: titleInSheet,
        items: items,
      ),
    );
    if (chosen != null) onSelected(chosen);
  }

  @override
  Widget build(BuildContext context) {
    if (menusOpenAsSheets(context)) {
      return builder(context, () => unawaited(_openSheet(context)));
    }
    final s = style;
    // Buttons replace the ambient text style; starting from the theme keeps
    // the host's font.
    final text = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
        .merge(s.menuText);
    return MenuAnchor(
      alignmentOffset: alignmentOffset,
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(s.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(s.menuShadow),
        elevation: const WidgetStatePropertyAll(2),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: s.menuPadding),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(s.menuRadius),
            side: BorderSide(color: s.border),
          ),
        ),
        visualDensity: VisualDensity.standard,
      ),
      menuChildren: [
        if (titleInDropdown)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: s.menuItemPadding,
                vertical: 8,
              ),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text
                    .merge(s.metaText)
                    .copyWith(fontWeight: s.strongWeight),
              ),
            ),
          ),
        for (final item in items)
          MenuItemButton(
            onPressed: () => onSelected(item.value),
            leadingIcon: item.icon == null
                ? null
                : CommentsIconView(
                    item.icon!,
                    size: s.menuIconSize,
                    color: item.color ?? s.text,
                  ),
            trailingIcon: item.checked
                ? CommentsIconView(
                    s.icons.check,
                    size: s.menuIconSize,
                    color: s.link,
                  )
                : null,
            style: ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(0, s.menuItemHeight)),
              maximumSize: WidgetStatePropertyAll(
                Size(double.infinity, s.menuItemHeight),
              ),
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: s.menuItemPadding),
              ),
              visualDensity: VisualDensity.standard,
              // Rows are drawn and tapped at menuItemHeight.
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: WidgetStatePropertyAll(item.color ?? s.text),
              overlayColor: WidgetStatePropertyAll(
                (item.color ?? s.text).withValues(alpha: 0.08),
              ),
              textStyle: WidgetStatePropertyAll(
                text.copyWith(fontWeight: item.checked ? s.strongWeight : null),
              ),
            ),
            child: Text(item.label),
          ),
      ],
      builder: (context, controller, _) => builder(
        context,
        () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

/// A menu as sheet content: drag handle, an optional title and tall rows. It
/// closes by dragging or a tap outside, and pops with the chosen item's value.
class CommentsMenuSheet<T> extends StatelessWidget {
  const CommentsMenuSheet({
    super.key,
    required this.style,
    required this.title,
    required this.items,
    this.showTitle = false,
  });

  final CommentsStyle style;
  final String title;

  /// Otherwise [title] is for screen readers only.
  final bool showTitle;
  final List<CommentsMenuItem<T>> items;

  @override
  Widget build(BuildContext context) {
    final s = style;
    final sheet = s.sheetStyle;
    return ComntoSheetFrame(
      style: sheet,
      hiddenTitle: showTitle ? null : title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showTitle)
            ComntoSheetHeader(style: sheet, title: title, closeLabel: null),
          // Scrolls on a phone in landscape with many rows.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final item in items) _row(context, item)],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, CommentsMenuItem<T> item) {
    final s = style;
    final color = item.color ?? s.text;
    final icon = item.sheetIcon ?? item.icon;
    // From the theme, so the host's font family stays.
    final text = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
        .merge(s.sheetRowText)
        .copyWith(
          color: color,
          fontWeight: item.checked ? s.strongWeight : null,
        );
    return Semantics(
      button: true,
      selected: item.checked,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(item.value),
        child: Container(
          constraints: BoxConstraints(minHeight: s.sheetRowHeight),
          padding: EdgeInsets.symmetric(horizontal: s.sheetStyle.padding),
          child: Row(
            spacing: s.sheetRowGap,
            children: [
              if (icon != null)
                CommentsIconView(icon, size: s.sheetRowIconSize, color: color),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text,
                ),
              ),
              if (item.checked)
                CommentsIconView(
                  s.icons.check,
                  size: s.sheetRowIconSize,
                  color: s.link,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
