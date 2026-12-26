// The design tokens every part of the comments draws with: the fixed scale,
// the colour palette, and the Material theme built from them; internal.
// ignore_for_file: public_member_api_docs

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The fixed scale. Every size the package draws comes from here (or from a
/// `CommentsStyle` field that defaults to it).
abstract final class ComntoScale {
  // Text.
  static const double textSmall = 13;

  /// Names and button labels.
  static const double textLabel = 14;
  static const double textBody = 15;
  static const double bodyLineHeight = 22;

  /// Sheet and dialog titles.
  static const double textTitle = 17;

  // Icons.
  /// Comment actions and other icons in the list.
  static const double iconList = 18;

  /// Rows of menus and sheets, and their close buttons.
  static const double iconMenu = 20;

  /// The composer's tools.
  static const double iconTool = 22;

  // Spacing: multiples of 4.
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space6 = 24;

  // Avatars.
  /// Replies, mentions and other small avatars.
  static const double avatarSmall = 20;
  static const double avatarComment = 28;
  static const double avatarComposer = 32;

  /// The profile header and the account settings.
  static const double avatarLarge = 64;

  /// A row of a menu or a sheet.
  static const double row = 48;

  /// The smallest tap target.
  static const double tap = 44;

  // Radii.
  static const double radiusSmall = 8;

  /// Fields and images.
  static const double radiusField = 12;

  /// The top corners of a sheet, and dialogs.
  static const double radiusSheet = 16;
}

final _hexColor = RegExp(
  r'^#(?:[0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$',
);

/// A colour written as the site's colour settings store it: `#rgb`, `#rgba`,
/// `#rrggbb` or `#rrggbbaa` (CSS order: alpha last), any case, surrounding
/// whitespace ignored. Null for anything else.
Color? parseHexColor(String value) {
  final text = value.trim();
  if (!_hexColor.hasMatch(text)) return null;
  var hex = text.substring(1);
  if (hex.length <= 4) hex = hex.split('').map((c) => '$c$c').join();
  int byte(int i) => int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  return Color.fromARGB(
    hex.length == 8 ? byte(3) : 0xFF,
    byte(0),
    byte(1),
    byte(2),
  );
}

/// Mixes [base] with [other] as CSS `color-mix(in oklab, base p1%, other p2%)`
/// does, composited over [base] when the percentages add up to less than 100.
/// The web widget derives its alternate surfaces this way.
Color mixOklab(Color base, Color other, double p1, double p2) {
  final sum = p1 + p2;
  final w = p2 / sum;
  final alpha = sum >= 100 ? 1.0 : sum / 100;
  final a = _toOklab(base);
  final o = _toOklab(other);
  final mixed = _fromOklab([
    for (var i = 0; i < 3; i++) a[i] * (1 - w) + o[i] * w,
  ]);
  return Color.alphaBlend(
    mixed.withValues(alpha: alpha),
    base.withValues(alpha: 1),
  );
}

double _linear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _gamma(double c) =>
    c <= 0.0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - 0.055;

double _cbrt(double x) =>
    x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();

List<double> _toOklab(Color c) {
  final r = _linear(c.r);
  final g = _linear(c.g);
  final b = _linear(c.b);
  final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

Color _fromOklab(List<double> lab) {
  final [lightness, a, b] = lab;
  double cube(double v) => v * v * v;
  final l = cube(lightness + 0.3963377774 * a + 0.2158037573 * b);
  final m = cube(lightness - 0.1055613458 * a - 0.0638541728 * b);
  final s = cube(lightness - 0.0894841775 * a - 1.2914855480 * b);
  double channel(double v) => _gamma(v).clamp(0.0, 1.0);
  return Color.from(
    alpha: 1,
    red: channel(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: channel(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    blue: channel(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  );
}

/// The resolved colours: what `CommentsStyle` holds after its defaults and
/// the host's primary colour (for [link]) are filled in.
@immutable
class ComntoColors {
  const ComntoColors({
    required this.brightness,
    required this.primary,
    required this.primaryHover,
    required this.onPrimary,
    required this.link,
    required this.linkHover,
    required this.success,
    required this.danger,
    required this.warning,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceAltSoft,
    required this.border,
    required this.borderSoft,
    required this.text,
    required this.textMuted,
  });

  final Brightness brightness;

  /// Filled buttons (Send, a sheet's main button).
  final Color primary;

  /// [primary] under a mouse pointer.
  final Color primaryHover;
  final Color onPrimary;

  /// Tappable text: links, mentions, "View replies", "Sign in", a menu's
  /// check.
  final Color link;

  /// Links and mentions in comments under a mouse pointer.
  final Color linkHover;
  final Color success;
  final Color danger;
  final Color warning;

  /// Behind everything.
  final Color surface;

  /// Fields, chips, skeletons.
  final Color surfaceAlt;

  /// Code and revealed spoilers.
  final Color surfaceAltSoft;
  final Color border;

  /// Thread lines.
  final Color borderSoft;
  final Color text;
  final Color textMuted;

  /// Text or a check drawn on [link].
  Color get onLink =>
      ThemeData.estimateBrightnessForColor(link) == Brightness.dark
      ? const Color(0xFFFFFFFF)
      : const Color(0xFF000000);

  @override
  bool operator ==(Object other) =>
      other is ComntoColors &&
      other.brightness == brightness &&
      other.primary == primary &&
      other.primaryHover == primaryHover &&
      other.onPrimary == onPrimary &&
      other.link == link &&
      other.linkHover == linkHover &&
      other.success == success &&
      other.danger == danger &&
      other.warning == warning &&
      other.surface == surface &&
      other.surfaceAlt == surfaceAlt &&
      other.surfaceAltSoft == surfaceAltSoft &&
      other.border == border &&
      other.borderSoft == borderSoft &&
      other.text == text &&
      other.textMuted == textMuted;

  @override
  int get hashCode => Object.hash(
    brightness,
    primary,
    primaryHover,
    onPrimary,
    link,
    linkHover,
    success,
    danger,
    warning,
    surface,
    surfaceAlt,
    surfaceAltSoft,
    border,
    borderSoft,
    text,
    textMuted,
  );
}

/// The text theme of the scale, in [colors]. Material widgets inside the
/// comments (fields, buttons, tabs, tooltips) read their sizes from here, never
/// from the host's text theme.
TextTheme comntoTextTheme(ComntoColors colors) {
  TextStyle style(double size, FontWeight weight, Color color) => TextStyle(
    fontSize: size,
    height: size == ComntoScale.textBody
        ? ComntoScale.bodyLineHeight / ComntoScale.textBody
        : 1.4,
    fontWeight: weight,
    color: color,
    letterSpacing: 0,
  );
  final title = style(ComntoScale.textTitle, FontWeight.w600, colors.text);
  final body = style(ComntoScale.textBody, FontWeight.w400, colors.text);
  final label = style(ComntoScale.textLabel, FontWeight.w500, colors.text);
  final small = style(ComntoScale.textSmall, FontWeight.w400, colors.text);
  return TextTheme(
    displayLarge: title,
    displayMedium: title,
    displaySmall: title,
    headlineLarge: title,
    headlineMedium: title,
    headlineSmall: title,
    titleLarge: title,
    titleMedium: body.copyWith(fontWeight: FontWeight.w600),
    titleSmall: label,
    bodyLarge: body,
    bodyMedium: body,
    bodySmall: small.copyWith(color: colors.textMuted),
    labelLarge: label,
    labelMedium: small.copyWith(fontWeight: FontWeight.w500),
    labelSmall: small,
  );
}

/// The host's theme with the comments' tokens in place of its text sizes and
/// colours. The host's text selection theme (caret, selection) is kept.
ThemeData comntoMaterialTheme(
  ThemeData host,
  ComntoColors colors, {
  TextTheme? textTheme,
  String? fontFamily,
  List<String>? fontFamilyFallback,
}) {
  final c = colors;
  // Sizes from the scale; the family is the comments' own, else the host's.
  final hostText = host.textTheme.bodyMedium;
  final text = (textTheme ?? comntoTextTheme(c)).apply(
    fontFamily: fontFamily ?? hostText?.fontFamily,
    fontFamilyFallback: fontFamilyFallback ?? hostText?.fontFamilyFallback,
  );
  final fieldRadius = BorderRadius.circular(ComntoScale.radiusField);
  // An underline border without a line: the fill keeps every corner round
  // and a floating label stays inside the field.
  InputBorder field([BorderSide side = BorderSide.none]) =>
      UnderlineInputBorder(borderSide: side, borderRadius: fieldRadius);
  final scheme = host.colorScheme.copyWith(
    brightness: c.brightness,
    primary: c.link,
    onPrimary: c.onLink,
    secondary: c.link,
    onSecondary: c.onLink,
    error: c.danger,
    onError: c.onPrimary,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.textMuted,
    surfaceContainerLowest: c.surface,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.surfaceAlt,
    surfaceTint: Colors.transparent,
    outline: c.border,
    outlineVariant: c.border,
  );
  return host.copyWith(
    colorScheme: scheme,
    textTheme: text,
    primaryTextTheme: text,
    iconTheme: IconThemeData(color: c.textMuted, size: ComntoScale.iconMenu),
    dividerColor: c.border,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surfaceAlt,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: ComntoScale.space3,
        vertical: ComntoScale.space3,
      ),
      border: field(),
      enabledBorder: field(),
      focusedBorder: field(),
      errorBorder: field(),
      focusedErrorBorder: field(),
      disabledBorder: field(),
      labelStyle: text.bodyLarge?.copyWith(color: c.textMuted),
      floatingLabelStyle: text.bodySmall?.copyWith(color: c.textMuted),
      hintStyle: text.bodyLarge?.copyWith(color: c.textMuted),
      helperStyle: text.bodySmall,
      errorStyle: text.bodySmall?.copyWith(color: c.danger),
    ),
    tooltipTheme: TooltipThemeData(
      textStyle: text.bodySmall?.copyWith(color: c.surface),
    ),
  );
}

/// Puts [colors], the scale's text sizes and the comments' font on everything
/// below: the ambient text style, and the theme that buttons, fields and tabs
/// read. Sheets and dialogs open over the whole app, so they apply it again.
class ComntoThemeScope extends StatelessWidget {
  const ComntoThemeScope({
    super.key,
    required this.colors,
    required this.child,
    this.textTheme,
    this.fontFamily,
    this.fontFamilyFallback,
  });

  /// Null applies only the font.
  final ComntoColors? colors;

  /// The comments' text roles; null: the scale's.
  final TextTheme? textTheme;
  final String? fontFamily;
  final List<String>? fontFamilyFallback;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = this.colors;
    final host = Theme.of(context);
    if (colors == null) {
      if (fontFamily == null && fontFamilyFallback == null) return child;
      return Theme(
        data: host.copyWith(
          textTheme: host.textTheme.apply(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFamilyFallback,
          ),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFamilyFallback,
          ),
          child: child,
        ),
      );
    }
    final theme = comntoMaterialTheme(
      host,
      colors,
      textTheme: textTheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
    );
    return Theme(
      data: theme,
      child: DefaultTextStyle.merge(
        style: theme.textTheme.bodyMedium,
        child: IconTheme.merge(data: theme.iconTheme, child: child),
      ),
    );
  }
}

/// A button's shape: a pill without [radius] (the package's own look), else
/// a rounded rectangle with corners of [radius].
OutlinedBorder buttonShapeFor(double? radius) => radius == null
    ? const StadiumBorder()
    : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));

/// [buttonShapeFor] as a border radius, for a button [height] high drawn
/// with an [InkWell] or a box.
BorderRadius buttonRadiusFor(double? radius, double height) =>
    BorderRadius.circular(
      radius == null ? height / 2 : math.min(radius, height / 2),
    );
