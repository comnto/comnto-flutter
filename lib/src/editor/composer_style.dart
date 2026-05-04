// Look of the comment composer; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show
        DefaultStyles,
        DefaultTextBlockStyle,
        HorizontalSpacing,
        InlineCodeStyle,
        VerticalSpacing;

import '../theming/icons.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import '../widgets/comments_style.dart';

/// Everything the composer (editor, toolbar, link sheet, counter, Post)
/// draws with: the comments' tokens (`CommentsStyle.composerStyle`), laid out
/// for the composer.
@immutable
class ComposerStyle {
  const ComposerStyle({
    required this.textStyle,
    required this.placeholderStyle,
    required this.linkColor,
    required this.codeTextStyle,
    required this.codeBackground,
    required this.codeBlockRadius,
    required this.lineSpacing,
    required this.editorPadding,
    required this.editorMinHeight,
    required this.editorMaxHeight,
    required this.background,
    required this.editorBackground,
    required this.borderColor,
    required this.borderRadius,
    required this.imageSize,
    required this.imagePlaceholderColor,
    required this.toolbarIconColor,
    required this.toolbarActiveColor,
    required this.toolbarActiveBackground,
    required this.toolbarDisabledColor,
    required this.toolbarIconSize,
    required this.toolbarButtonSize,
    required this.labelStyle,
    required this.counterStyle,
    required this.warningColor,
    required this.errorColor,
    required this.spacing,
    required this.sendColor,
    this.sendHoverColor,
    required this.onSendColor,
    required this.sendDisabledColor,
    required this.onSendDisabledColor,
    required this.actionColor,
    this.leadingSize = ComntoScale.avatarComposer,
    this.spoilerBackground = const Color(0x5C9CA3AF),
    this.imagePreviewMaxHeight = 200,
    this.icons = const CommentsIcons(),
    this.sheet,
    this.colors,
    this.fontFamily,
    this.fontFamilyFallback,
    this.buttonTextStyle,
    this.strongWeight = FontWeight.w600,
  });

  /// The comments' tokens for [theme]'s brightness, with links in its
  /// primary colour; see `CommentsStyle`.
  factory ComposerStyle.fromTheme(ThemeData theme) =>
      CommentsStyle.fromTheme(theme).composerStyle();

  /// Text in the editor; colour and size included.
  final TextStyle textStyle;
  final TextStyle placeholderStyle;
  final Color linkColor;

  /// Merged over [textStyle] for inline code and code blocks.
  final TextStyle codeTextStyle;
  final Color codeBackground;
  final BorderRadius codeBlockRadius;

  /// Space below a code block in the editor. Other lines have none between
  /// them (see [quillStyles]).
  final double lineSpacing;
  final EdgeInsetsDirectional editorPadding;
  final double editorMinHeight;

  /// The editor grows with its text up to this height, then scrolls.
  final double editorMaxHeight;

  /// Behind the mention list and the link sheet.
  final Color background;

  /// The editor's filled, borderless field.
  final Color editorBackground;

  /// Around the mention list.
  final Color borderColor;

  /// The editor's field and the mention list.
  final BorderRadius borderRadius;

  /// Side of an image thumbnail in the editor, beside text on one line.
  final double imageSize;

  /// The tallest an image on a row of its own is shown in the editor. Posted
  /// comments show it at the list's size.
  final double imagePreviewMaxHeight;
  final Color imagePlaceholderColor;

  final Color toolbarIconColor;
  final Color toolbarActiveColor;
  final Color toolbarActiveBackground;
  final Color toolbarDisabledColor;
  final double toolbarIconSize;

  /// Tap target of a toolbar button (square).
  final double toolbarButtonSize;

  /// Width of what sits beside the editor at its start (the user's avatar).
  final double leadingSize;

  /// The reply banner and field captions.
  final TextStyle labelStyle;
  final TextStyle counterStyle;

  /// The counter near the limit.
  final Color warningColor;

  /// The counter over the limit, and error messages.
  final Color errorColor;
  final double spacing;

  /// The Post button, a small pill.
  final Color sendColor;

  /// The Post button under a mouse pointer; null keeps [sendColor].
  final Color? sendHoverColor;
  final Color onSendColor;

  /// The Post button while there is nothing to send (or it cannot be sent).
  final Color sendDisabledColor;
  final Color onSendDisabledColor;

  /// Cancel and "Change" under the editor.
  final Color actionColor;

  /// The host's style for button labels, over the composer's own.
  final TextStyle? buttonTextStyle;

  /// Emphasis: mentions, names in the mention list.
  final FontWeight strongWeight;

  /// Behind spoiler text in the editor (the reader hides it instead). The
  /// default is a translucent grey that reads on light and dark.
  final Color spoilerBackground;

  /// Toolbar, reply bar and upload icons.
  final CommentsIcons icons;

  /// The link sheet.
  final ComntoSheetStyle? sheet;

  /// The palette the composer's fields, buttons and sheets are themed with;
  /// null leaves the ambient theme as it is.
  final ComntoColors? colors;

  /// A font for the composer only: everything but the editor's text, which
  /// takes it from [textStyle]. Null uses the host's.
  final String? fontFamily;
  final List<String>? fontFamilyFallback;

  ComntoSheetStyle get sheetStyle =>
      sheet ??
      ComntoSheetStyle(
        background: background,
        handleColor: borderColor,
        titleStyle: textStyle.copyWith(
          fontSize: ComntoScale.textTitle,
          height: 1.4,
          fontWeight: FontWeight.w600,
        ),
        iconColor: toolbarIconColor,
        primary: sendColor,
        primaryHover: sendHoverColor,
        onPrimary: onSendColor,
        colors: colors,
        danger: errorColor,
        closeIcon: icons.close,
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      );

  /// Quill's styles for the editor, merged over its defaults (which follow
  /// the app's theme).
  DefaultStyles quillStyles() {
    final code = textStyle.merge(codeTextStyle);
    return DefaultStyles(
      // No gap between lines. quill lays out lines whose direction differs
      // from the ambient one as a block, whose last line gets no spacing
      // below it, and gives the block none of its own; any gap would leave
      // those lines shorter than an empty line beside them.
      paragraph: DefaultTextBlockStyle(
        textStyle,
        HorizontalSpacing.zero,
        VerticalSpacing.zero,
        VerticalSpacing.zero,
        null,
      ),
      code: DefaultTextBlockStyle(
        code,
        HorizontalSpacing.zero,
        VerticalSpacing(0, lineSpacing),
        VerticalSpacing.zero,
        BoxDecoration(color: codeBackground, borderRadius: codeBlockRadius),
      ),
      inlineCode: InlineCodeStyle(style: code, backgroundColor: codeBackground),
      link: TextStyle(
        color: linkColor,
        decoration: TextDecoration.underline,
        decorationColor: linkColor,
      ),
    );
  }
}
