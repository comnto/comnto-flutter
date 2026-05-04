// URL rules for comment bodies; internal, not exported.
// ignore_for_file: public_member_api_docs

/// The schemes a link may use: the server's own allowlist.
const linkSchemes = {'http', 'https', 'mailto'};

/// The link target for an `href`, or null when it must render as plain text:
/// an absolute http(s) URL with a host, or a mailto URL.
Uri? safeLinkUri(String? href) {
  final uri = _parse(href);
  if (uri == null || !linkSchemes.contains(uri.scheme)) return null;
  if (uri.scheme != 'mailto' && uri.host.isEmpty) return null;
  if (uri.scheme == 'mailto' && uri.path.isEmpty) return null;
  return uri;
}

/// The image address for a `src`, or null: absolute http(s) only.
Uri? safeImageUri(String? src) {
  final uri = _parse(src);
  if (uri == null || !isWebUri(uri)) return null;
  return uri;
}

bool isWebUri(Uri uri) =>
    (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;

/// The full-size image for the viewer. An uploaded image is linked to its
/// original on the same host; any other link around an image is not loaded
/// (it may be a page, or a third-party address that would see the reader).
Uri originalImageUri(Uri src, Uri? link) {
  if (link == null || !isWebUri(link)) return src;
  return link.host == src.host ? link : src;
}

Uri? _parse(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme) return null;
  return uri;
}
