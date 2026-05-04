// Look of a rendered comment body; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';
import '../theming/icons.dart';
import '../widgets/comments_style.dart';

/// Everything the body renderer draws with. [CommentBodyStyle.fromTheme]
/// gives the comments' defaults for the ambient brightness.
@immutable
class CommentBodyStyle {
  const CommentBodyStyle({
    required this.textStyle,
    required this.linkColor,
    required this.mentionColor,
    this.linkHoverColor,
    required this.codeTextStyle,
    required this.codeBackground,
    required this.codeBlockPadding,
    required this.codeBlockRadius,
    required this.spoilerColor,
    required this.spoilerRevealedBackground,
    required this.paragraphSpacing,
    required this.imageMaxWidth,
    required this.imageMaxHeight,
    required this.imageRadius,
    required this.imageSpacing,
    required this.imagePlaceholderColor,
    required this.imageIconColor,
    this.underlineLinks = true,
    this.icons = const CommentsIcons(),
    this.leadingImageOffset = 0,
    this.mentionWeight = FontWeight.w600,
  });

  /// The comments' tokens for [theme]'s brightness; see `CommentsStyle`.
  factory CommentBodyStyle.fromTheme(ThemeData theme) =>
      CommentsStyle.fromTheme(theme).bodyStyle();

  /// This style with a different text style, paragraph gap or link look.
  CommentBodyStyle copyWith({
    TextStyle? textStyle,
    double? paragraphSpacing,
    bool? underlineLinks,
  }) => CommentBodyStyle(
    textStyle: textStyle ?? this.textStyle,
    linkColor: linkColor,
    mentionColor: mentionColor,
    linkHoverColor: linkHoverColor,
    codeTextStyle: codeTextStyle,
    codeBackground: codeBackground,
    codeBlockPadding: codeBlockPadding,
    codeBlockRadius: codeBlockRadius,
    spoilerColor: spoilerColor,
    spoilerRevealedBackground: spoilerRevealedBackground,
    paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
    imageMaxWidth: imageMaxWidth,
    imageMaxHeight: imageMaxHeight,
    imageRadius: imageRadius,
    imageSpacing: imageSpacing,
    imagePlaceholderColor: imagePlaceholderColor,
    imageIconColor: imageIconColor,
    underlineLinks: underlineLinks ?? this.underlineLinks,
    icons: icons,
    leadingImageOffset: leadingImageOffset,
    mentionWeight: mentionWeight,
  );

  /// Body text; colour and size included.
  final TextStyle textStyle;
  final Color linkColor;
  final Color mentionColor;

  /// A link or a tappable mention under a mouse pointer; null keeps its
  /// colour.
  final Color? linkHoverColor;

  /// Merged over [textStyle] for inline code and code blocks.
  final TextStyle codeTextStyle;
  final Color codeBackground;
  final EdgeInsets codeBlockPadding;
  final BorderRadius codeBlockRadius;

  /// A hidden spoiler: text and background both take this colour.
  final Color spoilerColor;
  final Color spoilerRevealedBackground;
  final double paragraphSpacing;

  /// Bounds of an inline image thumbnail (also capped by the width given).
  final double imageMaxWidth;
  final double imageMaxHeight;
  final BorderRadius imageRadius;
  final double imageSpacing;
  final Color imagePlaceholderColor;
  final Color imageIconColor;

  final bool underlineLinks;

  /// The broken-image and hidden-image icons, and the viewer's.
  final CommentsIcons icons;

  /// Space above an image that starts the body. A first line of text shows
  /// its glyphs below the top of its line box (half the leading, plus the
  /// room above capitals), so without this an image-first body would sit
  /// closer to what is above it than a text-first one.
  final double leadingImageOffset;

  /// Mentions not otherwise bold.
  final FontWeight mentionWeight;
}
