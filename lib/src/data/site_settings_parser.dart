// Lenient reading of the `site` block; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:convert';
import 'dart:ui' show TextDirection;

import '../generated/models.dart' as api;
import 'mapping.dart';
import 'models.dart';

const _defaults = SiteSettings();

// The colour names the web widget reads from a site's colours.
const _colorKeys = [
  'primary',
  'primaryHover',
  'onPrimary',
  'link',
  'linkHover',
  'success',
  'successHover',
  'onSuccess',
  'danger',
  'dangerHover',
  'onDanger',
  'warning',
  'warningHover',
  'onWarning',
  'surface',
  'surfaceAlt',
  'border',
  'text',
  'textMuted',
];

final _localeKey = RegExp(
  r'^[a-z]{2,}(?:[-_][a-z0-9]{2,})?$',
  caseSensitive: false,
);

/// Reads the `site` block of a comment list. Never throws: anything missing
/// or of the wrong type takes the default from [SiteSettings.new].
SiteSettings siteSettingsFromJson(Object? site) {
  final s = _object(site);
  final c = _object(s['config']);

  final images = _bool(c['images_allowed']) ?? _defaults.imagesAllowed;
  final maxImages =
      _count(c['max_images_per_comment']) ?? _defaults.maxImagesPerComment;
  final maxLength = _count(c['max_comment_length']);
  final imageBytes = _count(c['max_image_bytes']);
  final language = _normalizeLocale(
    _string(s['language']) ?? _string(c['language']) ?? _defaults.language,
  );

  return SiteSettings(
    primaryDomain: _string(s['domain']),
    // Zero images per comment turns images off, as images_allowed: false does.
    imagesAllowed: images && maxImages > 0,
    maxImagesPerComment: maxImages,
    // The server's default when it is not set, as the web widget reads it.
    maxMentionsPerComment:
        _count(c['max_mentions_per_comment']) ??
        _defaults.maxMentionsPerComment,
    maxImageBytes: imageBytes != null && imageBytes > 0
        ? imageBytes
        : _defaults.maxImageBytes,
    // The server resolves 0, and anything under its floor of 100, to 1000.
    maxCommentLength: maxLength != null && maxLength >= 100
        ? maxLength
        : _defaults.maxCommentLength,
    disabledEditorTools: {
      for (final t in _list(_object(c['editor'])['disabled_tools']))
        if (api.EditorTool.fromJson(t) case final tool
            when tool != api.EditorTool.unknown)
          editorToolFrom(tool),
    },
    defaultSort: switch (c['default_sorting']) {
      final String value => sortFrom(api.SortOrder.fromJson(value)),
      _ => _defaults.defaultSort,
    },
    guestCommentsAllowed:
        _bool(c['guest_comments_allowed']) ?? _defaults.guestCommentsAllowed,
    guestReportsAllowed:
        _bool(c['guest_reports_allowed']) ?? _defaults.guestReportsAllowed,
    ssoEnabled: _bool(c['sso_enabled']) ?? _defaults.ssoEnabled,
    profilesEnabled: _bool(c['profiles_enabled']) ?? _defaults.profilesEnabled,
    // As the web widget reads it: SSO only counts while SSO is on (a missing
    // `sso_enabled` counts as on there).
    ssoOnly:
        (_bool(c['sso_only']) ?? _defaults.ssoOnly) &&
        (_bool(c['sso_enabled']) ?? true),
    // The plan flags below are enforced only by clients, as the web widget
    // does: stored values apply only where the plan allows them.
    brandingHidden:
        c['can_hide_branding'] == true && c['branding_is_hidden'] == true,
    canHideBranding: c['can_hide_branding'] == true,
    language: language,
    direction: switch (_string(c['direction'])?.trim().toLowerCase()) {
      'rtl' => TextDirection.rtl,
      'ltr' => TextDirection.ltr,
      _ => null,
    },
    colors: c['can_update_colors'] == true
        ? _colors(c['colors'])
        : _defaults.colors,
    customStrings: c['can_update_localization'] == true
        ? _customStrings(c['localization'], language)
        : _defaults.customStrings,
    commentingPolicyHtml: _string(c['commenting_policy']),
    reportingPolicyHtml: _string(c['reporting_policy']),
  );
}

Map<String, Object?> _object(Object? value) =>
    value is Map<String, Object?> ? value : const {};

List<Object?> _list(Object? value) => value is List<Object?> ? value : const [];

bool? _bool(Object? value) => value is bool ? value : null;

String? _string(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// A whole, non-negative number.
int? _count(Object? value) => switch (value) {
  final int v when v >= 0 => v,
  final double v when v.isFinite && v >= 0 && v == v.truncateToDouble() =>
    v.toInt(),
  _ => null,
};

String _normalizeLocale(String code) => code.replaceFirst('_', '-');

/// The web widget's reading of site colours: an object (or its JSON text)
/// with known names; blank values are skipped.
Map<String, String> _colors(Object? value) {
  var source = value;
  if (source is String) {
    try {
      source = jsonDecode(source);
    } on FormatException {
      return const {};
    }
  }
  if (source is! Map<String, Object?>) return const {};
  return Map.unmodifiable({
    for (final key in _colorKeys)
      if (source[key] case final Object v when '$v'.trim().isNotEmpty)
        key: '$v'.trim(),
  });
}

/// The web widget's reading of site wording: either bundles by locale, or
/// one bundle for the site's language. The "powered by" line cannot be
/// replaced.
Map<String, Map<String, Object?>> _customStrings(
  Object? value,
  String language,
) {
  if (value is! Map<String, Object?> || value.isEmpty) return const {};
  final keys = [for (final k in value.keys) _normalizeLocale(k)];
  final byLocale = keys.every(_localeKey.hasMatch)
      ? {
          for (final (i, bundle) in value.values.indexed)
            keys[i]: _copyMessages(bundle),
        }
      : {language: _copyMessages(value)};
  for (final bundle in byLocale.values) {
    if (bundle['footer'] case final Map<String, Object?> footer) {
      footer.remove('poweredBy');
    }
  }
  return Map.unmodifiable(byLocale);
}

Map<String, Object?> _copyMessages(Object? value) => {
  if (value is Map<String, Object?>)
    for (final MapEntry(:key, value: v) in value.entries)
      key: v is Map<String, Object?> ? _copyMessages(v) : v,
};
