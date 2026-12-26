// The composer's formatting toolbar; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show Attribute, Style;

import '../data/models.dart' show EditorTool;
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import 'composer_style.dart';
import 'editor_controller.dart';
import 'link_sheet.dart';
import 'quill_codec.dart';

/// The toolbar buttons, in order. Each but [image] and [mention] is one of the
/// site's editor tools ([EditorTool], the spec's `editor.disabled_tools`
/// values); images and mentions are switched by the site's image and mention
/// settings instead.
enum ComposerTool {
  bold(EditorTool.bold),
  italic(EditorTool.italic),
  underline(EditorTool.underline),
  strike(EditorTool.strike),
  spoiler(EditorTool.spoiler),
  code(EditorTool.code),
  codeBlock(EditorTool.codeBlock),
  link(EditorTool.link),
  image(null),
  mention(null);

  const ComposerTool(this.editorTool);

  final EditorTool? editorTool;
}

/// One row: image, @, the formatting button and spoiler (not when
/// [narrow]), then [closedEnd] and [end]. The formatting button swaps the
/// tools for the formatting ones (spoiler too when [narrow]) behind a ✕, in a row
/// that scrolls sideways; [end] stays. Disabled tools are hidden; with no formatting tool
/// left there is no formatting button.
class CommentToolbar extends StatefulWidget {
  const CommentToolbar({
    super.key,
    required this.controller,
    required this.style,
    required this.strings,
    this.editorFocus,
    this.onImage,
    this.onMention,
    this.imageEnabled = true,
    this.enabled = true,
    this.narrow = false,
    this.closedEnd,
    this.end = const [],
  });

  final CommentEditorController controller;
  final ComposerStyle style;
  final ComntoStrings strings;

  /// Focus goes back to the editor after a button.
  final FocusNode? editorFocus;

  /// Shows the image button when set.
  final VoidCallback? onImage;

  /// Shows the @ button when set.
  final VoidCallback? onMention;

  /// False when the comment holds as many images as the site allows.
  final bool imageEnabled;
  final bool enabled;

  /// Little room: spoiler is only among the formatting tools.
  final bool narrow;

  /// At the end of the tools, before [end], while the formatting tools are
  /// closed; shrinks to what is left.
  final Widget? closedEnd;

  /// At the end of the row, always (the counter, Post).
  final List<Widget> end;

  @override
  State<CommentToolbar> createState() => _CommentToolbarState();
}

class _CommentToolbarState extends State<CommentToolbar> {
  bool _showFormatting = false;

  CommentEditorController get controller => widget.controller;
  ComposerStyle get style => widget.style;
  ComntoStrings get strings => widget.strings;

  bool _available(ComposerTool tool) => switch (tool) {
    ComposerTool.image => widget.onImage != null,
    ComposerTool.mention => widget.onMention != null,
    _ => controller.isToolEnabled(tool.editorTool!),
  };

  void _setFormatting(bool open) {
    setState(() => _showFormatting = open);
    widget.editorFocus?.requestFocus();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final selection = controller.getSelectionStyle();
      final inCode = _has(selection, Attribute.codeBlock);
      Widget button(ComposerTool tool) => _button(
        context,
        tool,
        active: _isActive(tool, selection),
        // A code block holds plain text only.
        enabled:
            widget.enabled &&
            switch (tool) {
              ComposerTool.image => widget.imageEnabled && !inCode,
              ComposerTool.codeBlock => true,
              _ => !inCode,
            },
      );
      final styles = [
        for (final tool in ComposerTool.values)
          if (tool != ComposerTool.image &&
              tool != ComposerTool.mention &&
              tool != ComposerTool.spoiler &&
              _available(tool))
            tool,
      ];
      final spoiler = _available(ComposerTool.spoiler);
      // Spoiler is in one place: beside the formatting button where there is
      // room (or with no other formatting tool), else among the formatting
      // tools.
      final spoilerOut = spoiler && (!widget.narrow || styles.isEmpty);
      final formatting = [
        ...styles,
        if (spoiler && !spoilerOut) ComposerTool.spoiler,
      ];
      final open = _showFormatting && formatting.isNotEmpty;
      final Widget tools;
      if (open) {
        tools = Expanded(
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('composer-formatting-close'),
                tooltip: strings.close,
                onPressed: () => _setFormatting(false),
                style: _buttonStyle(),
                iconSize: style.toolbarIconSize,
                icon: CommentsIconView(style.icons.close),
              ),
              Container(
                width: 1,
                height: style.toolbarIconSize,
                color: style.borderColor,
              ),
              Expanded(
                child: _FadingRow(
                  key: const ValueKey('composer-formatting-row'),
                  children: [for (final t in formatting) button(t)],
                ),
              ),
            ],
          ),
        );
      } else {
        final buttons = [
          for (final tool in [ComposerTool.image, ComposerTool.mention])
            if (_available(tool)) button(tool),
          if (formatting.isNotEmpty)
            _toggle(
              active: formatting.any((tool) => _isActive(tool, selection)),
            ),
          if (spoilerOut) button(ComposerTool.spoiler),
        ];
        final closedEnd = widget.closedEnd;
        tools = Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // Each tool is a square of the button size. With room for them
              // all, [closedEnd] takes what is left; else (a large text size
              // with the counter showing) the tools scroll and it waits.
              final room =
                  box.maxWidth >= buttons.length * style.toolbarButtonSize;
              if (!room) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: buttons),
                );
              }
              return Row(
                children: [
                  ...buttons,
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: closedEnd,
                    ),
                  ),
                ],
              );
            },
          ),
        );
      }
      return Semantics(
        container: true,
        label: strings.toolbar,
        child: Row(children: [tools, ...widget.end]),
      );
    },
  );

  /// The formatting button also lights up while the caret sits in formatted
  /// text, so that a format is not on unseen with the row closed.
  Widget _toggle({required bool active}) => Semantics(
    expanded: false,
    child: IconButton(
      key: const ValueKey('composer-formatting-toggle'),
      tooltip: strings.toolbar,
      isSelected: active,
      onPressed: widget.enabled ? () => _setFormatting(true) : null,
      style: _buttonStyle(),
      iconSize: style.toolbarIconSize,
      icon: CommentsIconView(style.icons.formatting),
    ),
  );

  bool _isActive(ComposerTool tool, Style s) => switch (tool) {
    ComposerTool.bold => _has(s, Attribute.bold),
    ComposerTool.italic => _has(s, Attribute.italic),
    ComposerTool.underline => _has(s, Attribute.underline),
    ComposerTool.strike => _has(s, Attribute.strikeThrough),
    ComposerTool.spoiler => _has(s, spoilerAttribute),
    ComposerTool.code => _has(s, Attribute.inlineCode),
    ComposerTool.codeBlock => _has(s, Attribute.codeBlock),
    ComposerTool.link => s.attributes.containsKey(Attribute.link.key),
    ComposerTool.image || ComposerTool.mention => false,
  };

  static bool _has(Style s, Attribute<dynamic> on) =>
      s.attributes[on.key]?.value == on.value;

  Widget _button(
    BuildContext context,
    ComposerTool tool, {
    required bool active,
    required bool enabled,
  }) {
    final icons = style.icons;
    final (icon, label) = switch (tool) {
      ComposerTool.bold => (icons.bold, strings.toolBold),
      ComposerTool.italic => (icons.italic, strings.toolItalic),
      ComposerTool.underline => (icons.underline, strings.toolUnderline),
      ComposerTool.strike => (icons.strike, strings.toolStrike),
      ComposerTool.spoiler => (icons.spoiler, strings.toolSpoiler),
      ComposerTool.code => (icons.code, strings.toolCode),
      ComposerTool.codeBlock => (icons.codeBlock, strings.toolCodeBlock),
      ComposerTool.link => (icons.link, strings.toolLink),
      ComposerTool.image => (icons.image, strings.toolImage),
      ComposerTool.mention => (icons.mention, strings.toolMention),
    };
    // The tooltip names the button for screen readers; `isSelected` gives
    // the on/off state.
    return IconButton(
      key: ValueKey(tool),
      // Size and colour come from the button's icon theme.
      icon: CommentsIconView(icon),
      tooltip: label,
      iconSize: style.toolbarIconSize,
      isSelected: active,
      onPressed: enabled ? () => _press(context, tool, active) : null,
      style: _buttonStyle(),
    );
  }

  // 44 square on every platform: Material's padded 48 on touch platforms
  // would move the icons off the field's edge.
  ButtonStyle _buttonStyle() => remoteFocusStyle(
    context,
    _ownButtonStyle(),
    fill: style.sheetStyle.focusFill,
    onFill: style.sheetStyle.onFocusFill,
  );

  ButtonStyle _ownButtonStyle() => ButtonStyle(
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    fixedSize: WidgetStatePropertyAll(Size.square(style.toolbarButtonSize)),
    minimumSize: WidgetStatePropertyAll(Size.square(style.toolbarButtonSize)),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? style.toolbarDisabledColor
          : states.contains(WidgetState.selected)
          ? style.toolbarActiveColor
          : style.toolbarIconColor,
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? style.toolbarActiveBackground
          : null,
    ),
  );

  void _press(BuildContext context, ComposerTool tool, bool active) {
    Attribute<dynamic> toggle(Attribute<dynamic> on) =>
        active ? Attribute.clone(on, null) : on;
    switch (tool) {
      case ComposerTool.bold:
        controller.formatSelection(toggle(Attribute.bold));
      case ComposerTool.italic:
        controller.formatSelection(toggle(Attribute.italic));
      case ComposerTool.underline:
        controller.formatSelection(toggle(Attribute.underline));
      case ComposerTool.strike:
        controller.formatSelection(toggle(Attribute.strikeThrough));
      case ComposerTool.spoiler:
        controller.formatSelection(toggle(spoilerAttribute));
      case ComposerTool.code:
        controller.formatSelection(toggle(Attribute.inlineCode));
      case ComposerTool.codeBlock:
        controller.formatSelection(toggle(Attribute.codeBlock));
      case ComposerTool.link:
        unawaited(
          editLink(
            context,
            controller: controller,
            style: style,
            strings: strings,
            editorFocus: widget.editorFocus,
          ),
        );
        return;
      case ComposerTool.image:
        widget.onImage?.call();
        return;
      case ComposerTool.mention:
        widget.onMention?.call();
    }
    widget.editorFocus?.requestFocus();
  }
}

/// A row that scrolls sideways, its edges fading where there is more.
class _FadingRow extends StatefulWidget {
  const _FadingRow({super.key, required this.children});

  final List<Widget> children;

  @override
  State<_FadingRow> createState() => _FadingRowState();
}

class _FadingRowState extends State<_FadingRow> {
  final _scroll = ScrollController();
  bool _before = false;
  bool _after = false;

  static const _fade = 24.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _measure(ScrollMetricsNotification n) {
    _update(n.metrics);
    return false;
  }

  bool _scrolled(ScrollUpdateNotification n) {
    _update(n.metrics);
    return false;
  }

  void _update(ScrollMetrics m) {
    final before = m.extentBefore > 0.5;
    final after = m.extentAfter > 0.5;
    if (before == _before && after == _after) return;
    setState(() {
      _before = before;
      _after = after;
    });
  }

  @override
  Widget build(BuildContext context) {
    final row = NotificationListener<ScrollMetricsNotification>(
      onNotification: _measure,
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: _scrolled,
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(children: widget.children),
        ),
      ),
    );
    // Always masked, so that the scroll view keeps its place in the tree
    // (and its position) as the edges change. The scroll view runs with the
    // text direction: "before" is its start.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final left = rtl ? _after : _before;
    final right = rtl ? _before : _after;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final w = bounds.width;
        final f = w <= 0 ? 0.0 : (_fade / w).clamp(0.0, 0.5);
        return LinearGradient(
          colors: [
            Color(left ? 0x00000000 : 0xFF000000),
            const Color(0xFF000000),
            const Color(0xFF000000),
            Color(right ? 0x00000000 : 0xFF000000),
          ],
          stops: [0, f, 1 - f, 1],
        ).createShader(bounds);
      },
      child: row,
    );
  }
}
