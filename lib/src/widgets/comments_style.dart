// The look of the comments: one set of tokens for the list, its sheets,
// dialogs and menus, and the composer. Exported: hosts build it with
// `CommentsStyle.light` / `.dark`. The sizes are readable but not settable
// (they stay on the scale; text is restyled through the role text styles),
// so most of them carry no doc comment. Exceptions: the image caps and the
// list's outer padding, which depend on where the host puts the comments.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../editor/composer_style.dart';
import '../rendering/body_style.dart';
import '../theming/icons.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';

const _black = Color(0xFF000000);
const _white = Color(0xFFFFFFFF);

/// Every colour, size, gap and icon the comments draw with, in one place: the
/// one theme object a host passes to the comments widgets.
///
/// Pass one for light and one for dark, as `MaterialApp` takes `theme` and
/// `darkTheme`; the comments pick by the brightness of the ambient [Theme]:
///
/// ```dart
/// ComntoComments(
///   client: client,
///   topic: 'post-42',
///   style: const CommentsStyle.light(primary: Color(0xFF1D4ED8)),
///   darkStyle: const CommentsStyle.dark(primary: Color(0xFF3B82F6)),
/// )
/// ```
///
/// Colours carry the web widget's names and defaults (`primary`, `onPrimary`,
/// `link`, `success`, `danger`, `warning`, `surface`, `surfaceAlt`, `border`,
/// `text`, `textMuted`), so a site themed for the web is themed here the same
/// way. As there, [textMuted] and [border] follow [text], and [surfaceAlt]
/// follows [surface], unless they are given. [link] (tappable text) follows the
/// host theme's `colorScheme.primary` unless it is given. Nothing else comes
/// from the host theme: not its text sizes, nor its other colours.
///
/// Sizes and gaps follow the package's fixed scale. Text is styled per role
/// ([titleTextStyle], [nameTextStyle], [bodyTextStyle], [timeTextStyle] …):
/// each is merged over its default wherever that role appears, so a host can
/// set its own weights, sizes and line heights:
///
/// ```dart
/// const CommentsStyle.light(
///   fontFamily: 'Inter',
///   nameTextStyle: TextStyle(fontWeight: FontWeight.w500),
///   titleTextStyle: TextStyle(fontWeight: FontWeight.w700),
/// )
/// ```
@immutable
class CommentsStyle {
  const CommentsStyle._({
    this.brightness = Brightness.light,
    this.primary = const Color(0xFF374151),
    this._primaryHover,
    this.onPrimary = _white,
    this._link,
    this._linkHover,
    this.success = const Color(0xFF16A34A),
    this.successHover = const Color(0xFF15803D),
    this.danger = const Color(0xFFDC2626),
    this.dangerHover = const Color(0xFFB91C1C),
    this.onDanger = _white,
    this.warning = const Color(0xFFF97316),
    this.warningHover = const Color(0xFFEA580C),
    this.surface = _white,
    this._surfaceAlt,
    this._surfaceAltSoft,
    this._border,
    this._borderSoft,
    this.text = const Color(0xFF111827),
    this._textMuted,
    this.spoiler = const Color(0xFF9CA3AF),
    this._memberAvatar,
    this._onMemberAvatar,
    this._focusTint,
    this._focusFill,
    this._onFocusFill,
    this._focusBorder,
    this.menuShadow = const Color(0x24000000),
    this.sidePadding = ComntoScale.space3,
    this.topPadding = ComntoScale.space3,
    this.bottomPadding = ComntoScale.space4,
    this.sheetMaxHeight,
    this.buttonRadius,
    this.sheetBarrierColor,
    this.sheetPassThrough = false,
    this.sectionGap = ComntoScale.space3,
    this.composerAvatar = ComntoScale.avatarComposer,
    this.composerMinRowHeight = ComntoScale.tap,
    this.composerMinHeight = ComntoScale.tap,
    this.composerMaxHeight = 280,
    this.composerRadius = ComntoScale.radiusField,
    this.composerLabelSize = ComntoScale.textSmall,
    this.composerSpacing = ComntoScale.space2,
    this.rootGap = ComntoScale.space6,
    this.replyGap = ComntoScale.space3,
    this.repliesTop = ComntoScale.space3,
    this.rootAvatar = ComntoScale.avatarComment,
    this.replyAvatar = ComntoScale.avatarSmall,
    this.avatarGap = ComntoScale.space2,
    this.rootIndent = 20,
    this.replyIndent = ComntoScale.space4,
    this.lineWidth = 1,
    this.lineGap = ComntoScale.space2,
    this.lineCurve = ComntoScale.radiusSmall,
    this.lineOvershoot = ComntoScale.space1,
    this.toggleHeight = 32,
    this.toggleTapHeight = ComntoScale.tap,
    this.toggleTapPadding = ComntoScale.space3,
    this.toggleFontSize = ComntoScale.textLabel,
    this.toggleIconSize = ComntoScale.iconList,
    this.toggleIconGap = ComntoScale.space1,
    this.metaFontSize = ComntoScale.textSmall,
    this.metaLineHeight = 20,
    this.nameFontSize = ComntoScale.textLabel,
    this.metaGap = ComntoScale.space1,
    this.bodyFontSize = ComntoScale.textBody,
    this.bodyLineHeight = ComntoScale.bodyLineHeight,
    this.bodyTop = ComntoScale.space2,
    this.paragraphSpacing = ComntoScale.space2,
    this.codeFontSize = ComntoScale.textSmall,
    this.imageMaxWidth = 400,
    this.imageMaxHeight = 400,
    this.imageRadius = ComntoScale.radiusField,
    this.imageSpacing = ComntoScale.space2,
    this.leadingImageOffset,
    this.actionsTop = ComntoScale.space2,
    this.actionHeight = 28,
    this.actionTapSize = ComntoScale.tap,
    this.actionPadding = ComntoScale.space2,
    this.actionGap = ComntoScale.space2,
    this.actionIconSize = ComntoScale.iconList,
    this.actionIconGap = ComntoScale.space1,
    this.actionFontSize = ComntoScale.textLabel,
    this.moreButtonSize = 32,
    // Off the scale: three small dots need it to read as a button.
    this.moreIconSize = 24,
    this.moreTapSize = ComntoScale.tap,
    this.minTouchWidth = ComntoScale.row,
    this.countFontSize = ComntoScale.textBody,
    this.countLineHeight = ComntoScale.bodyLineHeight,
    this.sortFontSize = ComntoScale.textLabel,
    this.sortIconSize = ComntoScale.iconList,
    this.sortPadding = ComntoScale.space2,
    this.accountNameWidth = 96,
    this.menuItemHeight = ComntoScale.row,
    this.menuItemPadding = ComntoScale.space3,
    this.menuPadding = ComntoScale.space1,
    this.menuFontSize = ComntoScale.textLabel,
    this.menuIconSize = ComntoScale.iconMenu,
    this.menuRadius = ComntoScale.radiusSmall,
    this.sheetRadius = ComntoScale.radiusSheet,
    this.sheetRowHeight = ComntoScale.row,
    this.sheetRowFontSize = ComntoScale.textBody,
    this.sheetRowIconSize = ComntoScale.iconMenu,
    this.sheetRowGap = ComntoScale.space4,
    this.sheetAvatar = ComntoScale.avatarComment,
    this.tagFontSize = ComntoScale.textSmall,
    this.footerFontSize = ComntoScale.textSmall,
    this.stateIconSize = 40,
    this.stateTitleSize = ComntoScale.textBody,
    this.buttonHeight = ComntoScale.tap,
    this.skeletonRadius = ComntoScale.radiusSmall,
    this.policyFontSize = ComntoScale.textLabel,
    this.policyLineHeight = 1.625,
    this.policyPadding = const EdgeInsets.symmetric(
      horizontal: ComntoScale.space4,
      vertical: ComntoScale.space3,
    ),
    this.policyRadius = ComntoScale.radiusSmall,
    this.policyGap = ComntoScale.space6,
    this.policyParagraphSpacing = ComntoScale.space2,
    this.policyLinesWide = 5,
    this.policyLinesNarrow = 8,
    this.policyWideWidth = 640,
    this.icons = const CommentsIcons(),
    this.bodyTextStyle,
    this.nameTextStyle,
    this.timeTextStyle,
    this.actionTextStyle,
    this.codeTextStyle,
    this.titleTextStyle,
    this.countTextStyle,
    this.sortTextStyle,
    this.menuTextStyle,
    this.sheetRowTextStyle,
    this.buttonTextStyle,
    this.placeholderTextStyle,
    this.toggleTextStyle,
    this.tagTextStyle,
    this.footerTextStyle,
    this.stateTextStyle,
    this.excerptTextStyle,
    this.fontFamily,
    this.fontFamilyFallback,
  }) : _hostLink = null,
       _hostFontFamily = null,
       _hostFontFamilyFallback = null;

  /// The web widget's light defaults. Any colour can be given; the rest keep
  /// their defaults. See the class for what follows what.
  const CommentsStyle.light({
    Color primary = const Color(0xFF374151),
    Color? primaryHover,
    Color onPrimary = _white,
    Color? link,
    Color? linkHover,
    Color success = const Color(0xFF16A34A),
    Color successHover = const Color(0xFF15803D),
    Color danger = const Color(0xFFDC2626),
    Color dangerHover = const Color(0xFFB91C1C),
    Color onDanger = _white,
    Color warning = const Color(0xFFF97316),
    Color warningHover = const Color(0xFFEA580C),
    Color surface = _white,
    Color? surfaceAlt,
    Color? surfaceAltSoft,
    Color? border,
    Color? borderSoft,
    Color text = const Color(0xFF111827),
    Color? textMuted,
    Color spoiler = const Color(0xFF9CA3AF),
    Color? memberAvatar,
    Color? onMemberAvatar,
    Color? focusTint,
    Color? focusFill,
    Color? onFocusFill,
    Color? focusBorder,
    CommentsIcons icons = const CommentsIcons(),
    TextStyle? bodyTextStyle,
    TextStyle? nameTextStyle,
    TextStyle? timeTextStyle,
    TextStyle? actionTextStyle,
    TextStyle? codeTextStyle,
    TextStyle? titleTextStyle,
    TextStyle? countTextStyle,
    TextStyle? sortTextStyle,
    TextStyle? menuTextStyle,
    TextStyle? sheetRowTextStyle,
    TextStyle? buttonTextStyle,
    TextStyle? placeholderTextStyle,
    TextStyle? toggleTextStyle,
    TextStyle? tagTextStyle,
    TextStyle? footerTextStyle,
    TextStyle? stateTextStyle,
    TextStyle? excerptTextStyle,
    String? fontFamily,
    List<String>? fontFamilyFallback,
    double imageMaxWidth = 400,
    double imageMaxHeight = 400,
    double sidePadding = ComntoScale.space3,
    double topPadding = ComntoScale.space3,
    double bottomPadding = ComntoScale.space4,
    double Function(BuildContext context)? sheetMaxHeight,
    double? buttonRadius,
    Color? sheetBarrierColor,
    bool sheetPassThrough = false,
  }) : this._(
         primary: primary,
         primaryHover: primaryHover,
         onPrimary: onPrimary,
         link: link,
         linkHover: linkHover,
         success: success,
         successHover: successHover,
         danger: danger,
         dangerHover: dangerHover,
         onDanger: onDanger,
         warning: warning,
         warningHover: warningHover,
         surface: surface,
         surfaceAlt: surfaceAlt,
         surfaceAltSoft: surfaceAltSoft,
         border: border,
         borderSoft: borderSoft,
         text: text,
         textMuted: textMuted,
         spoiler: spoiler,
         memberAvatar: memberAvatar,
         onMemberAvatar: onMemberAvatar,
         focusTint: focusTint,
         focusFill: focusFill,
         onFocusFill: onFocusFill,
         focusBorder: focusBorder,
         icons: icons,
         bodyTextStyle: bodyTextStyle,
         nameTextStyle: nameTextStyle,
         timeTextStyle: timeTextStyle,
         actionTextStyle: actionTextStyle,
         codeTextStyle: codeTextStyle,
         titleTextStyle: titleTextStyle,
         countTextStyle: countTextStyle,
         sortTextStyle: sortTextStyle,
         menuTextStyle: menuTextStyle,
         sheetRowTextStyle: sheetRowTextStyle,
         buttonTextStyle: buttonTextStyle,
         placeholderTextStyle: placeholderTextStyle,
         toggleTextStyle: toggleTextStyle,
         tagTextStyle: tagTextStyle,
         footerTextStyle: footerTextStyle,
         stateTextStyle: stateTextStyle,
         excerptTextStyle: excerptTextStyle,
         fontFamily: fontFamily,
         fontFamilyFallback: fontFamilyFallback,
         imageMaxWidth: imageMaxWidth,
         imageMaxHeight: imageMaxHeight,
         sidePadding: sidePadding,
         topPadding: topPadding,
         bottomPadding: bottomPadding,
         sheetMaxHeight: sheetMaxHeight,
         buttonRadius: buttonRadius,
         sheetBarrierColor: sheetBarrierColor,
         sheetPassThrough: sheetPassThrough,
       );

  /// The web widget's dark defaults; see [CommentsStyle.light].
  const CommentsStyle.dark({
    Color primary = const Color(0xFF4B5563),
    Color? primaryHover,
    Color onPrimary = _white,
    Color? link,
    Color? linkHover,
    Color success = const Color(0xFF22C55E),
    Color successHover = const Color(0xFF4ADE80),
    Color danger = const Color(0xFFF87171),
    Color dangerHover = const Color(0xFFEF4444),
    Color onDanger = const Color(0xFF0F172A),
    Color warning = const Color(0xFFFB923C),
    Color warningHover = const Color(0xFFF59E0B),
    Color surface = const Color(0xFF111827),
    Color? surfaceAlt,
    Color? surfaceAltSoft,
    Color? border,
    Color? borderSoft,
    Color text = const Color(0xFFE5E7EB),
    Color? textMuted,
    Color spoiler = const Color(0xFF6B7280),
    Color? memberAvatar,
    Color? onMemberAvatar,
    Color? focusTint,
    Color? focusFill,
    Color? onFocusFill,
    Color? focusBorder,
    CommentsIcons icons = const CommentsIcons(),
    TextStyle? bodyTextStyle,
    TextStyle? nameTextStyle,
    TextStyle? timeTextStyle,
    TextStyle? actionTextStyle,
    TextStyle? codeTextStyle,
    TextStyle? titleTextStyle,
    TextStyle? countTextStyle,
    TextStyle? sortTextStyle,
    TextStyle? menuTextStyle,
    TextStyle? sheetRowTextStyle,
    TextStyle? buttonTextStyle,
    TextStyle? placeholderTextStyle,
    TextStyle? toggleTextStyle,
    TextStyle? tagTextStyle,
    TextStyle? footerTextStyle,
    TextStyle? stateTextStyle,
    TextStyle? excerptTextStyle,
    String? fontFamily,
    List<String>? fontFamilyFallback,
    double imageMaxWidth = 400,
    double imageMaxHeight = 400,
    double sidePadding = ComntoScale.space3,
    double topPadding = ComntoScale.space3,
    double bottomPadding = ComntoScale.space4,
    double Function(BuildContext context)? sheetMaxHeight,
    double? buttonRadius,
    Color? sheetBarrierColor,
    bool sheetPassThrough = false,
  }) : this._(
         brightness: Brightness.dark,
         primary: primary,
         primaryHover: primaryHover,
         onPrimary: onPrimary,
         link: link,
         linkHover: linkHover,
         success: success,
         successHover: successHover,
         danger: danger,
         dangerHover: dangerHover,
         onDanger: onDanger,
         warning: warning,
         warningHover: warningHover,
         surface: surface,
         surfaceAlt: surfaceAlt,
         surfaceAltSoft: surfaceAltSoft,
         border: border,
         borderSoft: borderSoft,
         text: text,
         textMuted: textMuted,
         spoiler: spoiler,
         memberAvatar: memberAvatar,
         onMemberAvatar: onMemberAvatar,
         focusTint: focusTint,
         focusFill: focusFill,
         onFocusFill: onFocusFill,
         focusBorder: focusBorder,
         icons: icons,
         bodyTextStyle: bodyTextStyle,
         nameTextStyle: nameTextStyle,
         timeTextStyle: timeTextStyle,
         actionTextStyle: actionTextStyle,
         codeTextStyle: codeTextStyle,
         titleTextStyle: titleTextStyle,
         countTextStyle: countTextStyle,
         sortTextStyle: sortTextStyle,
         menuTextStyle: menuTextStyle,
         sheetRowTextStyle: sheetRowTextStyle,
         buttonTextStyle: buttonTextStyle,
         placeholderTextStyle: placeholderTextStyle,
         toggleTextStyle: toggleTextStyle,
         tagTextStyle: tagTextStyle,
         footerTextStyle: footerTextStyle,
         stateTextStyle: stateTextStyle,
         excerptTextStyle: excerptTextStyle,
         fontFamily: fontFamily,
         fontFamilyFallback: fontFamilyFallback,
         imageMaxWidth: imageMaxWidth,
         imageMaxHeight: imageMaxHeight,
         sidePadding: sidePadding,
         topPadding: topPadding,
         bottomPadding: bottomPadding,
         sheetMaxHeight: sheetMaxHeight,
         buttonRadius: buttonRadius,
         sheetBarrierColor: sheetBarrierColor,
         sheetPassThrough: sheetPassThrough,
       );

  /// Colours from a map in the web widget's theming format, the one a site's
  /// colour settings use: the same keys (`primary`, `primaryHover`,
  /// `onPrimary`, `link`, `linkHover`, `success`, `successHover`, `danger`,
  /// `dangerHover`, `onDanger`, `warning`, `warningHover`, `surface`, `surfaceAlt`,
  /// `border`, `text`, `textMuted`) with hex values: `#rgb`, `#rgba`,
  /// `#rrggbb` or `#rrggbbaa`. The package's own colour names
  /// (`surfaceAltSoft`, `borderSoft`, `spoiler`, `memberAvatar`,
  /// `onMemberAvatar`, `focusTint`, `focusFill`, `onFocusFill`, `focusBorder`)
  /// are read too.
  ///
  /// Anything not given keeps the default for [brightness]. Unknown keys are
  /// ignored, and so are `onSuccess` and `onWarning`, which
  /// nothing here is drawn with. A value that is not such a hex colour is
  /// ignored too (and printed in debug builds); nothing throws.
  ///
  /// As on the web, a [surface] given without a [text] colour gets a readable
  /// one: light text on a dark surface, dark text on a light one.
  ///
  /// One map is one palette: the web widget has no separate light and dark
  /// colours and applies a site's colours in both. For two palettes, build
  /// one style from each map:
  ///
  /// ```dart
  /// ComntoComments(
  ///   client: client,
  ///   topic: 'post-42',
  ///   style: CommentsStyle.fromMap(lightColors),
  ///   darkStyle: CommentsStyle.fromMap(
  ///     darkColors,
  ///     brightness: Brightness.dark,
  ///   ),
  /// )
  /// ```
  factory CommentsStyle.fromMap(
    Map<String, dynamic> colors, {
    Brightness brightness = Brightness.light,
  }) {
    final d = brightness == Brightness.dark
        ? const CommentsStyle.dark()
        : const CommentsStyle.light();
    Color? read(String key) {
      final raw = colors[key];
      if (raw == null || (raw is String && raw.trim().isEmpty)) return null;
      final color = raw is String ? parseHexColor(raw) : null;
      if (color == null && kDebugMode) {
        debugPrint(
          'Comnto: CommentsStyle.fromMap ignored "$key": $raw is not a hex '
          'colour such as #2563eb.',
        );
      }
      return color;
    }

    final surface = read('surface');
    // The web widget's rule (luminance under 0.2 is a dark surface).
    final text =
        read('text') ??
        switch (surface?.computeLuminance()) {
          null => null,
          < 0.2 => const Color(0xFFE5E7EB),
          _ => const Color(0xFF111827),
        };
    return CommentsStyle._(
      brightness: brightness,
      primary: read('primary') ?? d.primary,
      primaryHover: read('primaryHover'),
      onPrimary: read('onPrimary') ?? d.onPrimary,
      link: read('link'),
      linkHover: read('linkHover'),
      success: read('success') ?? d.success,
      successHover: read('successHover') ?? d.successHover,
      danger: read('danger') ?? d.danger,
      dangerHover: read('dangerHover') ?? d.dangerHover,
      onDanger: read('onDanger') ?? d.onDanger,
      warning: read('warning') ?? d.warning,
      warningHover: read('warningHover') ?? d.warningHover,
      surface: surface ?? d.surface,
      surfaceAlt: read('surfaceAlt'),
      surfaceAltSoft: read('surfaceAltSoft'),
      border: read('border'),
      borderSoft: read('borderSoft'),
      text: text ?? d.text,
      textMuted: read('textMuted'),
      spoiler: read('spoiler') ?? d.spoiler,
      memberAvatar: read('memberAvatar'),
      onMemberAvatar: read('onMemberAvatar'),
      focusTint: read('focusTint'),
      focusFill: read('focusFill'),
      onFocusFill: read('onFocusFill'),
      focusBorder: read('focusBorder'),
    );
  }

  /// The defaults for the theme's brightness, with [link] from its primary
  /// colour.
  factory CommentsStyle.fromTheme(ThemeData theme) => resolve(null, theme);

  /// The style for [theme]'s brightness, with what it leaves to the host
  /// filled in from [theme]: only [link], from `colorScheme.primary`.
  ///
  /// Picked as `MaterialApp` picks `theme` and `darkTheme`: in a dark theme
  /// [darkStyle], else [style]; in a light one [style]. Neither given: the
  /// defaults for the theme's brightness.
  static CommentsStyle resolve(
    CommentsStyle? style,
    ThemeData theme, {
    CommentsStyle? darkStyle,
  }) {
    final dark = theme.brightness == Brightness.dark;
    final s =
        (dark ? darkStyle ?? style : style) ??
        (dark ? const CommentsStyle.dark() : const CommentsStyle.light());
    final link = theme.colorScheme.primary;
    final font = theme.textTheme.bodyMedium;
    bool fits(CommentsStyle r) =>
        r._hostLink == link &&
        r._hostFontFamily == font?.fontFamily &&
        listEquals(r._hostFontFamilyFallback, font?.fontFamilyFallback);
    if (fits(s)) return s;
    // The same object for the same inputs, so that widgets comparing styles
    // (the comments' scope) don't rebuild the whole list on every host build.
    if (_resolvedFrom[s] case final cached? when fits(cached)) return cached;
    return _resolvedFrom[s] = CommentsStyle._resolved(
      s,
      link,
      font?.fontFamily,
      font?.fontFamilyFallback,
    );
  }

  static final _resolvedFrom = Expando<CommentsStyle>();

  CommentsStyle._resolved(
    CommentsStyle o,
    Color hostLink,
    String? hostFontFamily,
    List<String>? hostFontFamilyFallback,
  ) : _link = o._link,
      _hostLink = hostLink,
      _hostFontFamily = hostFontFamily,
      _hostFontFamilyFallback = hostFontFamilyFallback,
      brightness = o.brightness,
      primary = o.primary,
      _primaryHover = o._primaryHover,
      onPrimary = o.onPrimary,
      _linkHover = o._linkHover,
      success = o.success,
      successHover = o.successHover,
      danger = o.danger,
      dangerHover = o.dangerHover,
      onDanger = o.onDanger,
      warning = o.warning,
      warningHover = o.warningHover,
      surface = o.surface,
      _surfaceAlt = o._surfaceAlt,
      _surfaceAltSoft = o._surfaceAltSoft,
      _border = o._border,
      _borderSoft = o._borderSoft,
      text = o.text,
      _textMuted = o._textMuted,
      spoiler = o.spoiler,
      _memberAvatar = o._memberAvatar,
      _onMemberAvatar = o._onMemberAvatar,
      _focusTint = o._focusTint,
      _focusFill = o._focusFill,
      _onFocusFill = o._onFocusFill,
      _focusBorder = o._focusBorder,
      menuShadow = o.menuShadow,
      sidePadding = o.sidePadding,
      topPadding = o.topPadding,
      bottomPadding = o.bottomPadding,
      sheetMaxHeight = o.sheetMaxHeight,
      buttonRadius = o.buttonRadius,
      sheetBarrierColor = o.sheetBarrierColor,
      sheetPassThrough = o.sheetPassThrough,
      sectionGap = o.sectionGap,
      composerAvatar = o.composerAvatar,
      composerMinRowHeight = o.composerMinRowHeight,
      composerMinHeight = o.composerMinHeight,
      composerMaxHeight = o.composerMaxHeight,
      composerRadius = o.composerRadius,
      composerLabelSize = o.composerLabelSize,
      composerSpacing = o.composerSpacing,
      rootGap = o.rootGap,
      replyGap = o.replyGap,
      repliesTop = o.repliesTop,
      rootAvatar = o.rootAvatar,
      replyAvatar = o.replyAvatar,
      avatarGap = o.avatarGap,
      rootIndent = o.rootIndent,
      replyIndent = o.replyIndent,
      lineWidth = o.lineWidth,
      lineGap = o.lineGap,
      lineCurve = o.lineCurve,
      lineOvershoot = o.lineOvershoot,
      toggleHeight = o.toggleHeight,
      toggleTapHeight = o.toggleTapHeight,
      toggleTapPadding = o.toggleTapPadding,
      toggleFontSize = o.toggleFontSize,
      toggleIconSize = o.toggleIconSize,
      toggleIconGap = o.toggleIconGap,
      metaFontSize = o.metaFontSize,
      metaLineHeight = o.metaLineHeight,
      nameFontSize = o.nameFontSize,
      metaGap = o.metaGap,
      bodyFontSize = o.bodyFontSize,
      bodyLineHeight = o.bodyLineHeight,
      bodyTop = o.bodyTop,
      paragraphSpacing = o.paragraphSpacing,
      codeFontSize = o.codeFontSize,
      imageMaxWidth = o.imageMaxWidth,
      imageMaxHeight = o.imageMaxHeight,
      imageRadius = o.imageRadius,
      imageSpacing = o.imageSpacing,
      leadingImageOffset = o.leadingImageOffset,
      actionsTop = o.actionsTop,
      actionHeight = o.actionHeight,
      actionTapSize = o.actionTapSize,
      actionPadding = o.actionPadding,
      actionGap = o.actionGap,
      actionIconSize = o.actionIconSize,
      actionIconGap = o.actionIconGap,
      actionFontSize = o.actionFontSize,
      moreButtonSize = o.moreButtonSize,
      moreIconSize = o.moreIconSize,
      moreTapSize = o.moreTapSize,
      minTouchWidth = o.minTouchWidth,
      countFontSize = o.countFontSize,
      countLineHeight = o.countLineHeight,
      sortFontSize = o.sortFontSize,
      sortIconSize = o.sortIconSize,
      sortPadding = o.sortPadding,
      accountNameWidth = o.accountNameWidth,
      menuItemHeight = o.menuItemHeight,
      menuItemPadding = o.menuItemPadding,
      menuPadding = o.menuPadding,
      menuFontSize = o.menuFontSize,
      menuIconSize = o.menuIconSize,
      menuRadius = o.menuRadius,
      sheetRadius = o.sheetRadius,
      sheetRowHeight = o.sheetRowHeight,
      sheetRowFontSize = o.sheetRowFontSize,
      sheetRowIconSize = o.sheetRowIconSize,
      sheetRowGap = o.sheetRowGap,
      sheetAvatar = o.sheetAvatar,
      tagFontSize = o.tagFontSize,
      footerFontSize = o.footerFontSize,
      stateIconSize = o.stateIconSize,
      stateTitleSize = o.stateTitleSize,
      buttonHeight = o.buttonHeight,
      skeletonRadius = o.skeletonRadius,
      policyFontSize = o.policyFontSize,
      policyLineHeight = o.policyLineHeight,
      policyPadding = o.policyPadding,
      policyRadius = o.policyRadius,
      policyGap = o.policyGap,
      policyParagraphSpacing = o.policyParagraphSpacing,
      policyLinesWide = o.policyLinesWide,
      policyLinesNarrow = o.policyLinesNarrow,
      policyWideWidth = o.policyWideWidth,
      icons = o.icons,
      bodyTextStyle = o.bodyTextStyle,
      nameTextStyle = o.nameTextStyle,
      timeTextStyle = o.timeTextStyle,
      actionTextStyle = o.actionTextStyle,
      codeTextStyle = o.codeTextStyle,
      titleTextStyle = o.titleTextStyle,
      countTextStyle = o.countTextStyle,
      sortTextStyle = o.sortTextStyle,
      menuTextStyle = o.menuTextStyle,
      sheetRowTextStyle = o.sheetRowTextStyle,
      buttonTextStyle = o.buttonTextStyle,
      placeholderTextStyle = o.placeholderTextStyle,
      toggleTextStyle = o.toggleTextStyle,
      tagTextStyle = o.tagTextStyle,
      footerTextStyle = o.footerTextStyle,
      stateTextStyle = o.stateTextStyle,
      excerptTextStyle = o.excerptTextStyle,
      fontFamily = o.fontFamily,
      fontFamilyFallback = o.fontFamilyFallback;

  // Colours.

  /// Light or dark: which way [surfaceAlt] and [surfaceAltSoft] are derived.
  final Brightness brightness;

  /// Filled buttons: Send, and the main button of a sheet. A neutral grey by
  /// default, as in the web widget.
  final Color primary;
  final Color? _primaryHover;

  /// [primary] under a mouse pointer (web and desktop; touch has no hover).
  /// Derived as the web widget does: [primary] mixed in OKLab with 12% black
  /// in light, 15% white in dark.
  Color get primaryHover =>
      _primaryHover ??
      (brightness == Brightness.dark
          ? mixOklab(primary, _white, 85, 15)
          : mixOklab(primary, _black, 88, 12));
  final Color onPrimary;

  final Color? _link;
  final Color? _linkHover;
  final Color? _hostLink;

  /// The host's font family, for text drawn outside the ambient text style
  /// (the editor). Only the family: never the host's sizes.
  final String? _hostFontFamily;
  final List<String>? _hostFontFamilyFallback;

  /// Tappable text: links, mentions, "View replies", "Sign in", the check on
  /// the current choice of a menu. The host theme's `colorScheme.primary`
  /// unless given (before the comments resolve the style: the web widget's
  /// default, [primary] in light, [onPrimary] in dark).
  Color get link =>
      _link ??
      _hostLink ??
      (brightness == Brightness.dark ? onPrimary : primary);

  /// Links and mentions in comments under a mouse pointer. Derived from
  /// [link] as [primaryHover] is from [primary].
  Color get linkHover =>
      _linkHover ??
      (brightness == Brightness.dark
          ? mixOklab(link, _white, 85, 15)
          : mixOklab(link, _black, 88, 12));

  final Color success;

  /// The web widget's fixed default (not derived from [success]); nothing in
  /// the package is filled with [success], so it is not drawn yet.
  final Color successHover;

  /// Errors, destructive buttons, and the given like.
  final Color danger;

  /// Filled danger buttons under a mouse pointer. The web widget's fixed
  /// default (not derived from [danger]).
  final Color dangerHover;

  /// Text on filled danger buttons: white in light, near-black in dark,
  /// where [danger] is a light red.
  final Color onDanger;

  /// The counter near the limit.
  final Color warning;

  /// The web widget's fixed default; the web widget defines it but draws
  /// nothing with it, and neither does the package.
  final Color warningHover;

  /// Behind everything.
  final Color surface;

  final Color? _surfaceAlt;
  final Color? _surfaceAltSoft;
  final Color? _border;
  final Color? _borderSoft;
  final Color? _textMuted;

  /// Fields, chips, skeletons and other soft backgrounds. Derived from
  /// [surface] as the web widget does (5% black in light, 8% white in dark).
  Color get surfaceAlt =>
      _surfaceAlt ??
      (brightness == Brightness.dark
          ? mixOklab(surface, _white, 93, 8)
          : mixOklab(surface, _black, 93, 5));

  /// Code and revealed spoilers (the web widget's `surface-alt-soft`).
  Color get surfaceAltSoft =>
      _surfaceAltSoft ??
      (brightness == Brightness.dark
          ? mixOklab(surface, _white, 95, 5)
          : mixOklab(surface, _black, 95, 3));

  /// Dividers and outlines: [text] at 20%.
  Color get border => _border ?? text.withValues(alpha: 0.2);

  /// Thread lines: [text] at 12% (the web widget's `border-soft`).
  Color get borderSoft => _borderSoft ?? text.withValues(alpha: 0.12);

  final Color text;

  /// Times, counts and other secondary text: [text] at 70%.
  Color get textMuted => _textMuted ?? text.withValues(alpha: 0.7);

  final Color? _focusTint;
  final Color? _focusFill;
  final Color? _onFocusFill;
  final Color? _focusBorder;

  /// Behind a whole comment that has the focus, when the comments are moved
  /// through with a remote (`NavigationMode.directional`): [text] at 8%, so
  /// the comment's own colours (links, images) stay as they are.
  Color get focusTint => _focusTint ?? text.withValues(alpha: 0.12);

  /// Fills a button, menu row, link or spoiler that has the focus (remote or
  /// keyboard focus): [text].
  Color get focusFill => _focusFill ?? text;

  /// Text and icons on [focusFill]: [surface].
  Color get onFocusFill => _onFocusFill ?? surface;

  /// The ring around an image that has the remote's focus: [focusFill].
  /// Apart from it because a ring is a thin line on the comment's surface,
  /// where a fill colour chosen for behind text may not show.
  Color get focusBorder => _focusBorder ?? focusFill;

  /// A hidden spoiler (the web widget's gray-400 / gray-500).
  final Color spoiler;

  final Color? _memberAvatar;
  final Color? _onMemberAvatar;

  /// The circle behind a member's initial when they have no picture; [primary]
  /// unless given. Guests keep the plain [surfaceAlt] circle with the person
  /// icon, so the two never look alike.
  Color get memberAvatar => _memberAvatar ?? primary;

  /// The initial (or the person icon) on [memberAvatar]; [onPrimary] unless
  /// given.
  Color get onMemberAvatar => _onMemberAvatar ?? onPrimary;

  final Color menuShadow;

  /// The resolved palette.
  ComntoColors get colors => ComntoColors(
    brightness: brightness,
    primary: primary,
    primaryHover: primaryHover,
    onPrimary: onPrimary,
    link: link,
    linkHover: linkHover,
    success: success,
    danger: danger,
    warning: warning,
    surface: surface,
    surfaceAlt: surfaceAlt,
    surfaceAltSoft: surfaceAltSoft,
    border: border,
    borderSoft: borderSoft,
    text: text,
    textMuted: textMuted,
  );

  // Spacing.
  /// Space at the list's sides; the list's composers use it too.
  final double sidePadding;

  /// Space above the list's header.
  final double topPadding;

  /// Space below the list's last row.
  final double bottomPadding;

  // Sheets: they open over the whole app, so where they may reach and what
  // they cover depends on the host's screen.

  /// The tallest any of the comments' bottom sheets may be, for example to
  /// keep a video above them in view. Called with the sheet's context, so it
  /// can read the screen's size:
  ///
  /// ```dart
  /// sheetMaxHeight: (context) {
  ///   final size = MediaQuery.sizeOf(context);
  ///   return size.height - size.width * 9 / 16;
  /// },
  /// ```
  ///
  /// The height counts above the keyboard: a sheet with a field still rises
  /// with the keyboard. The profile and likes sheets take the whole height;
  /// the others stay as tall as their content, up to it. Null keeps the
  /// defaults: the profile and likes 85% of the screen, the others up to the
  /// full screen. Panels that open as dialogs (a wide window with a mouse on
  /// Flutter web) don't use it.
  final double Function(BuildContext context)? sheetMaxHeight;

  /// The corner radius of every button the comments draw: the sheets' and
  /// dialogs' buttons, Like, Dislike and Reply, the sort and sign-in buttons,
  /// "View replies", Retry and the rest, for a host whose own buttons are not
  /// pills. Null keeps pills. Round buttons holding only an icon (Send, the
  /// "⋯" menu) stay round.
  final double? buttonRadius;

  /// [buttonRadius] as a shape.
  OutlinedBorder get buttonShape => buttonShapeFor(buttonRadius);

  /// The host's shape for a link button, or null to leave the theme's.
  OutlinedBorder? get linkButtonShape =>
      buttonRadius == null ? null : buttonShape;

  /// The dimming behind the profile and likes sheets (and the dialogs that
  /// replace them in a wide window), the ones a viewer browses while the
  /// host's content (a video) stays in view. Transparent dims nothing. Every
  /// other sheet (composer, menus, forms, confirmations) keeps the default
  /// dimming, and so does a profile opened from the likes, so that the sheet
  /// on top stays in focus. Null keeps the host theme's
  /// (`bottomSheetTheme.modalBarrierColor`, and `dialogTheme.barrierColor`
  /// for dialogs), else Flutter's default.
  final Color? sheetBarrierColor;

  /// Whether taps outside the profile and likes sheets reach what is behind
  /// them (a video player, the list), instead of closing the sheet. The sheet
  /// then closes by dragging it down, its close button or Back. Every other
  /// sheet closes on a tap outside, and so does a profile opened from the
  /// likes. Use it with a transparent [sheetBarrierColor], so that what can be
  /// tapped is not dimmed.
  final bool sheetPassThrough;

  /// Between the header, the list and the footer.
  final double sectionGap;

  /// The user's avatar beside the composer.
  final double composerAvatar;

  /// The collapsed composer's row.
  final double composerMinRowHeight;

  /// The editor grows with its text between these, then it scrolls. The
  /// minimum is one line of body text with the field's padding around it.
  final double composerMinHeight;
  final double composerMaxHeight;
  final double composerRadius;

  /// "Commenting as", "Replying to" and the counter.
  final double composerLabelSize;
  final double composerSpacing;

  /// Between top-level comments.
  final double rootGap;

  /// Between replies.
  final double replyGap;

  /// From a comment to its first reply.
  final double repliesTop;

  // Avatars and indents.
  final double rootAvatar;
  final double replyAvatar;
  final double avatarGap;

  /// Indent of the replies of a top-level comment.
  final double rootIndent;

  /// Indent of the replies of a reply.
  final double replyIndent;

  // Thread lines.
  final double lineWidth;

  /// From the avatar to the line, and from the line's bend to the label.
  final double lineGap;

  /// Radius of the bend into "View replies" / "Hide replies". How far the
  /// bend reaches follows from the label's place ([lineBendLength]).
  final double lineCurve;

  /// How far a straight line runs past its thread (stops [lineGap] before
  /// the next reply's avatar: [replyGap] − [lineGap]).
  final double lineOvershoot;

  // "View N replies" / "Hide replies".

  /// The row the label is centred in.
  final double toggleHeight;

  /// Tap area: from the top of that row, running on below it into the gap to
  /// what follows, so it never reaches the actions above and adds no space over
  /// the label. [toggleTail] is what runs on, and the gap gives that much up.
  final double toggleTapHeight;

  /// Tap area beyond each end of the label and chevron.
  final double toggleTapPadding;
  final double toggleFontSize;
  final double toggleIconSize;
  final double toggleIconGap;

  // Name and time line.
  /// Time, "(edited)" and other small text.
  final double metaFontSize;

  /// Height of the name line.
  final double metaLineHeight;
  final double nameFontSize;
  final double metaGap;

  // Body.
  final double bodyFontSize;
  final double bodyLineHeight;
  final double bodyTop;
  final double paragraphSpacing;
  final double codeFontSize;

  /// Inline images fill the comment's width up to [imageMaxWidth] and
  /// keep their shape, up to [imageMaxHeight] high; never cropped. The list
  /// shows the medium size; the viewer loads the original.
  final double imageMaxWidth;
  final double imageMaxHeight;
  final double imageRadius;
  final double imageSpacing;

  /// Space above an image that starts a comment, so it sits as far below
  /// the name as the first line of text would. Null derives it from the
  /// body text: half its leading plus a fifth of its size (the room above
  /// capitals in most fonts).
  final double? leadingImageOffset;

  // Actions.
  final double actionsTop;
  final double actionHeight;
  final double actionTapSize;
  final double actionPadding;
  final double actionGap;
  final double actionIconSize;
  final double actionIconGap;
  final double actionFontSize;

  /// The ⋯ button: its pressed circle, its icon (drawn at the end of the
  /// name line, in the time colour) and its square tap area, which starts at
  /// the comment's top end corner and reaches over the start of the body
  /// (taps outside the comment's own box would not reach it).
  final double moreButtonSize;
  final double moreIconSize;
  final double moreTapSize;

  /// Narrowest tap target.
  final double minTouchWidth;

  // Header.
  final double countFontSize;
  final double countLineHeight;

  final double sortFontSize;
  final double sortIconSize;

  /// Horizontal padding of the sort chip, which has no background.
  final double sortPadding;

  /// Longest the signed-in user's name runs in the header.
  final double accountNameWidth;

  // Menus (as wide as their longest label), sheets, tags, footer, states.
  final double menuItemHeight;
  final double menuItemPadding;

  /// Above the first and below the last item.
  final double menuPadding;
  final double menuFontSize;
  final double menuIconSize;
  final double menuRadius;

  /// Top corners of the bottom sheets.
  final double sheetRadius;

  /// The rows of a menu shown as a sheet.
  final double sheetRowHeight;
  final double sheetRowFontSize;
  final double sheetRowIconSize;
  final double sheetRowGap;

  /// The people listed in a sheet.
  final double sheetAvatar;
  final double tagFontSize;
  final double footerFontSize;

  /// The icon of the empty and error states. Its line stays as thin as the
  /// smaller icons' at any size.
  final double stateIconSize;
  final double stateTitleSize;
  final double buttonHeight;
  final double skeletonRadius;

  // The site's commenting policy above the list.

  /// Text size, and line height as a multiple of it.
  final double policyFontSize;
  final double policyLineHeight;
  final EdgeInsets policyPadding;
  final double policyRadius;

  /// Between the policy box and what follows.
  final double policyGap;
  final double policyParagraphSpacing;

  /// Lines shown before "Show more": a list at least [policyWideWidth] wide
  /// gets [policyLinesWide], a narrower one [policyLinesNarrow].
  final int policyLinesWide;
  final int policyLinesNarrow;
  final double policyWideWidth;

  final CommentsIcons icons;

  // Text styles: one per role, merged over the defaults built from the sizes
  // and colours above (set only what should differ, e.g. a weight, a size
  // or a line height). Every text of a role takes it, in the list, its
  // sheets and menus, the composer and the summary widgets.

  /// Comment text, and the text of fields (default [bodyFontSize] /
  /// [bodyLineHeight], [text]).
  final TextStyle? bodyTextStyle;

  /// Authors' names (default [nameFontSize], semi-bold, [text]). Its weight
  /// is also the one for emphasis elsewhere: mentions, the count's number,
  /// the checked choice of a menu.
  final TextStyle? nameTextStyle;

  /// All small, muted text: times, "(edited)", "Commenting as", errors
  /// under a comment, counts in the topic teaser (default [metaFontSize],
  /// [textMuted]).
  final TextStyle? timeTextStyle;

  /// Vote counts and the Reply label (default [actionFontSize]); the
  /// colour is set per state.
  final TextStyle? actionTextStyle;

  /// Inline code and code blocks (default: the platform's monospace font
  /// at [codeFontSize]).
  final TextStyle? codeTextStyle;

  /// Sheet and dialog titles, and the teaser's "Comments" (default
  /// [ComntoScale.textTitle], semi-bold, [text]).
  final TextStyle? titleTextStyle;

  /// The "Comments (40)" header over the list and the teaser's "(40)" (default
  /// [countFontSize], [textMuted]).
  final TextStyle? countTextStyle;

  /// The header's buttons: the sort chip, "Sign in", the account (default
  /// [sortFontSize], medium).
  final TextStyle? sortTextStyle;

  /// The rows of a dropdown menu (default [menuFontSize], [text]).
  final TextStyle? menuTextStyle;

  /// The rows of a menu shown as a sheet, and of other sheets' lists
  /// (default [sheetRowFontSize], [text]).
  final TextStyle? sheetRowTextStyle;

  /// Button labels: Retry, Cancel, "View all comments", the sheets' buttons
  /// (default [ComntoScale.textLabel], medium).
  final TextStyle? buttonTextStyle;

  /// "Write a comment…" in the composer (default: the body text in
  /// [textMuted]).
  final TextStyle? placeholderTextStyle;

  /// "View N replies" / "Hide replies" (default [toggleFontSize], medium).
  final TextStyle? toggleTextStyle;

  /// The author's tags beside the name (default [tagFontSize], [text]).
  final TextStyle? tagTextStyle;

  /// "Powered by Comnto" and the privacy link (default [footerFontSize],
  /// [textMuted]).
  final TextStyle? footerTextStyle;

  /// The title of the empty and error states (default [stateTitleSize],
  /// semi-bold, [text]); their message is body text.
  final TextStyle? stateTextStyle;

  /// A comment's text in the topic teaser (default a step below the body
  /// text).
  final TextStyle? excerptTextStyle;

  /// A font for the comments only (list, menus, sheets, composer). Null uses
  /// the host app's font family, from its theme; the package bundles none.
  final String? fontFamily;
  final List<String>? fontFamilyFallback;

  double get toggleTail => toggleTapHeight - toggleHeight;

  /// How much of an action button's tap height sits above its [actionHeight]
  /// row (taken out of [actionsTop] so the body is not overlapped).
  double get actionTapTop {
    final extra = (actionTapSize - actionHeight).clamp(0.0, double.infinity);
    return extra / 2 <= actionsTop ? extra / 2 : actionsTop;
  }

  /// How much of an action button's tap height runs below its [actionHeight]
  /// row into the gap to whatever follows.
  double get actionTail =>
      (actionTapSize - actionHeight - actionTapTop).clamp(0.0, double.infinity);

  double avatarSize(int depth) => depth == 0 ? rootAvatar : replyAvatar;

  double indent(int depth) => depth == 0 ? rootIndent : replyIndent;

  /// Where a comment's name, body and actions start.
  double textStart(int depth) => avatarSize(depth) + avatarGap;

  /// Where the label of "View replies" / "Hide replies" starts: in line
  /// with the comment's text.
  double toggleStart(int depth) => textStart(depth);

  /// How far the thread line runs sideways, from under the avatar's centre
  /// to [lineGap] before the label.
  double lineBendLength(int depth) =>
      toggleStart(depth) - lineGap - avatarSize(depth) / 2;

  TextStyle get bodyText => TextStyle(
    fontSize: bodyFontSize,
    height: bodyLineHeight / bodyFontSize,
    color: text,
  ).merge(bodyTextStyle);

  TextStyle get nameText => TextStyle(
    fontSize: nameFontSize,
    height: metaLineHeight / nameFontSize,
    fontWeight: FontWeight.w600,
    color: text,
  ).merge(nameTextStyle);

  /// The weight of emphasis: the name's.
  FontWeight get strongWeight => nameText.fontWeight ?? FontWeight.w600;

  TextStyle get actionText => TextStyle(
    fontSize: actionFontSize,
    height: 1,
    color: text,
    fontFeatures: const [FontFeature.tabularFigures()],
  ).merge(actionTextStyle);

  TextStyle get menuText => TextStyle(
    fontSize: menuFontSize,
    height: 20 / menuFontSize,
    color: text,
  ).merge(menuTextStyle);

  TextStyle get sheetRowText => TextStyle(
    fontSize: sheetRowFontSize,
    height: 1.4,
    color: text,
  ).merge(sheetRowTextStyle);

  TextStyle get metaText => TextStyle(
    fontSize: metaFontSize,
    height: metaLineHeight / metaFontSize,
    color: textMuted,
  ).merge(timeTextStyle);

  /// Sheet and dialog titles.
  TextStyle get titleText => TextStyle(
    fontSize: ComntoScale.textTitle,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: text,
  ).merge(titleTextStyle);

  TextStyle get countText => TextStyle(
    fontSize: countFontSize,
    height: countLineHeight / countFontSize,
    color: textMuted,
  ).merge(countTextStyle);

  TextStyle get sortText => TextStyle(
    fontSize: sortFontSize,
    height: 1,
    fontWeight: FontWeight.w500,
    color: text,
  ).merge(sortTextStyle);

  /// The label of a text or filled button; its colour is the button's.
  TextStyle get buttonText => const TextStyle(
    fontSize: ComntoScale.textLabel,
    height: 1.4,
    fontWeight: FontWeight.w500,
  ).merge(buttonTextStyle);

  TextStyle get placeholderText =>
      bodyText.copyWith(color: textMuted).merge(placeholderTextStyle);

  TextStyle get toggleText => TextStyle(
    fontSize: toggleFontSize,
    height: 1,
    fontWeight: FontWeight.w500,
  ).merge(toggleTextStyle);

  TextStyle get tagText => TextStyle(
    fontSize: tagFontSize,
    height: 1.3,
    color: text,
  ).merge(tagTextStyle);

  TextStyle get footerText => TextStyle(
    fontSize: footerFontSize,
    color: textMuted,
  ).merge(footerTextStyle);

  TextStyle get stateText => TextStyle(
    fontSize: stateTitleSize,
    height: bodyLineHeight / stateTitleSize,
    fontWeight: FontWeight.w600,
    color: text,
  ).merge(stateTextStyle);

  /// A step below the list's body text: a teaser is glanced at, not read.
  TextStyle get excerptText => bodyText
      .copyWith(
        fontSize: bodyFontSize - 1,
        height: (bodyLineHeight - 2) / (bodyFontSize - 1),
      )
      .merge(excerptTextStyle);

  /// The text theme Material widgets inside the comments read (fields,
  /// buttons, tabs, tooltips): the scale's, with the roles above.
  TextTheme get materialTextTheme {
    final base = comntoTextTheme(colors);
    final title = base.titleLarge!.merge(titleTextStyle);
    final label = base.labelLarge!.merge(buttonTextStyle);
    final body = base.bodyMedium!.merge(bodyTextStyle);
    final small = base.bodySmall!.merge(timeTextStyle);
    return base.copyWith(
      displayLarge: title,
      displayMedium: title,
      displaySmall: title,
      headlineLarge: title,
      headlineMedium: title,
      headlineSmall: title,
      titleLarge: title,
      titleMedium: base.titleMedium!.copyWith(fontWeight: strongWeight),
      titleSmall: label,
      bodyLarge: body,
      bodyMedium: body,
      bodySmall: small,
      labelLarge: label,
      labelMedium: base.labelMedium!.merge(buttonTextStyle),
      labelSmall: base.labelSmall!.merge(timeTextStyle),
    );
  }

  ComntoSheetStyle get sheetStyle => ComntoSheetStyle(
    colors: colors,
    background: surface,
    handleColor: border,
    dragHandleColor: textMuted.withValues(alpha: 0.45),
    titleStyle: titleText,
    textTheme: materialTextTheme,
    iconColor: textMuted,
    primary: primary,
    primaryHover: primaryHover,
    onPrimary: onPrimary,
    danger: danger,
    dangerHover: dangerHover,
    onDanger: onDanger,
    radius: sheetRadius,
    closeIcon: icons.close,
    maxHeight: sheetMaxHeight,
    barrierColor: sheetBarrierColor,
    passThrough: sheetPassThrough,
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    focusFill: focusFill,
    onFocusFill: onFocusFill,
    buttonRadius: buttonRadius,
  );

  TextStyle get _codeText => TextStyle(
    fontFamily: 'monospace',
    // iOS has no font named "monospace".
    fontFamilyFallback: const ['Menlo', 'Courier New', 'Courier'],
    fontSize: codeFontSize,
  ).merge(codeTextStyle);

  /// The composer, drawn with the same tokens, type and font.
  ComposerStyle composerStyle() {
    final body = bodyText.copyWith(
      fontFamily: fontFamily ?? _hostFontFamily,
      fontFamilyFallback: fontFamilyFallback ?? _hostFontFamilyFallback,
    );
    final label = TextStyle(
      fontSize: composerLabelSize,
      height: 1.4,
      color: textMuted,
    ).merge(timeTextStyle);
    return ComposerStyle(
      textStyle: body,
      placeholderStyle: placeholderText.copyWith(
        fontFamily: fontFamily ?? _hostFontFamily,
        fontFamilyFallback: fontFamilyFallback ?? _hostFontFamilyFallback,
      ),
      linkColor: link,
      codeTextStyle: _codeText,
      codeBackground: surfaceAltSoft,
      codeBlockRadius: BorderRadius.circular(ComntoScale.radiusSmall),
      lineSpacing: paragraphSpacing,
      // One body line centred in the field's starting height.
      editorPadding: EdgeInsetsDirectional.symmetric(
        horizontal: ComntoScale.space3,
        vertical: (composerMinHeight - bodyLineHeight) / 2,
      ),
      editorMinHeight: composerMinHeight,
      editorMaxHeight: composerMaxHeight,
      background: surface,
      editorBackground: surfaceAlt,
      borderColor: border,
      borderRadius: BorderRadius.circular(composerRadius),
      imageSize: 72,
      imagePlaceholderColor: surfaceAlt,
      toolbarIconColor: textMuted,
      toolbarActiveColor: text,
      toolbarActiveBackground: surfaceAlt,
      toolbarDisabledColor: textMuted.withValues(alpha: 0.38),
      toolbarIconSize: ComntoScale.iconTool,
      toolbarButtonSize: ComntoScale.tap,
      leadingSize: composerAvatar,
      labelStyle: label,
      counterStyle: label,
      warningColor: warning,
      errorColor: danger,
      spacing: composerSpacing,
      sendColor: primary,
      sendHoverColor: primaryHover,
      onSendColor: onPrimary,
      actionColor: link,
      sendDisabledColor: surfaceAlt,
      onSendDisabledColor: textMuted,
      spoilerBackground: spoiler.withValues(alpha: 0.36),
      icons: icons,
      sheet: sheetStyle,
      colors: colors,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      buttonTextStyle: buttonTextStyle,
      strongWeight: strongWeight,
    );
  }

  /// How the site's policy reads: smaller than a comment, links underlined.
  CommentBodyStyle policyBodyStyle() => bodyStyle().copyWith(
    textStyle: bodyText.copyWith(
      fontSize: policyFontSize,
      height: policyLineHeight,
    ),
    paragraphSpacing: policyParagraphSpacing,
    underlineLinks: true,
  );

  CommentBodyStyle bodyStyle() => CommentBodyStyle(
    textStyle: bodyText,
    linkColor: link,
    mentionColor: link,
    linkHoverColor: linkHover,
    codeTextStyle: _codeText,
    codeBackground: surfaceAltSoft,
    codeBlockPadding: const EdgeInsets.all(ComntoScale.space2),
    codeBlockRadius: BorderRadius.circular(ComntoScale.radiusSmall),
    spoilerColor: spoiler,
    spoilerRevealedBackground: surfaceAltSoft,
    paragraphSpacing: paragraphSpacing,
    imageMaxWidth: imageMaxWidth,
    imageMaxHeight: imageMaxHeight,
    imageRadius: BorderRadius.circular(imageRadius),
    imageSpacing: imageSpacing,
    imagePlaceholderColor: surfaceAlt,
    imageIconColor: textMuted,
    underlineLinks: false,
    icons: icons,
    leadingImageOffset:
        leadingImageOffset ??
        (bodyLineHeight - bodyFontSize) / 2 + bodyFontSize * 0.2,
    mentionWeight: strongWeight,
  );
}

/// [CommentsStyle.buttonText] in the font of the text around [context]: a
/// button's text style replaces the inherited one, family included.
TextStyle buttonTextIn(BuildContext context, CommentsStyle s) {
  final around = DefaultTextStyle.of(context).style;
  return TextStyle(
    fontFamily: around.fontFamily,
    fontFamilyFallback: around.fontFamilyFallback,
  ).merge(s.buttonText);
}
