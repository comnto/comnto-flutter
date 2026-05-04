// Saving an image from the viewer: the system share sheet on Android and
// iOS, a browser download on the web; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:http/http.dart' as http;

import 'image_saver_io.dart'
    if (dart.library.js_interop) 'image_saver_web.dart'
    as platform;

enum ImageSaveResult {
  /// Shared or downloaded.
  done,

  /// The user closed the share sheet without choosing anything.
  dismissed,

  /// The download was not possible (web, image host without CORS), so the
  /// image was opened in a new tab instead.
  openedInBrowser,
  failed,
}

/// Saves the image at `url`; `origin` is where the share sheet points from
/// on iPad.
typedef CommentImageSaver =
    Future<ImageSaveResult> Function(Uri url, {Rect? origin});

/// Whether this platform downloads (web) rather than shares.
const imageSaveDownloads = platform.downloads;

/// The platform's default: share on Android and iOS, download on the web.
Future<ImageSaveResult> saveCommentImage(Uri url, {Rect? origin}) =>
    platform.saveImage(url, origin: origin);

class FetchedImage {
  const FetchedImage(this.bytes, this.mimeType, this.fileName);

  final Uint8List bytes;
  final String? mimeType;
  final String fileName;
}

/// Downloads the image. Throws on any failure (on the web also when the
/// image host sends no CORS headers).
Future<FetchedImage> fetchImage(Uri url, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final response = await c.get(url).timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', url);
    }
    final type = response.headers['content-type']?.split(';').first.trim();
    return FetchedImage(response.bodyBytes, type, imageFileName(url, type));
  } finally {
    if (client == null) c.close();
  }
}

const _extensions = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/gif': 'gif',
  'image/webp': 'webp',
  'image/avif': 'avif',
  'image/heic': 'heic',
};

/// Uploaded images live at `…/<id>/original.<ext>`, so a generic last
/// segment takes its folder's name. The extension comes from the URL, else
/// from the content type.
String imageFileName(Uri url, String? mimeType) {
  final segments = url.pathSegments.where((s) => s.isNotEmpty).toList();
  var base = 'image';
  String? ext;
  if (segments.isNotEmpty) {
    final last = segments.last;
    final dot = last.lastIndexOf('.');
    base = dot > 0 ? last.substring(0, dot) : last;
    if (dot > 0 && dot < last.length - 1) {
      ext = last.substring(dot + 1).toLowerCase();
    }
    const generic = {'original', 'medium', 'small', 'large', 'image'};
    if (generic.contains(base.toLowerCase()) && segments.length > 1) {
      base = segments[segments.length - 2];
    }
  }
  base = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  if (base.length > 40) base = base.substring(0, 40);
  if (base.isEmpty || base.startsWith('.')) base = 'image$base';
  if (ext == null || !RegExp(r'^[a-z0-9]{1,5}$').hasMatch(ext)) {
    ext = _extensions[mimeType] ?? 'jpg';
  }
  return '$base.$ext';
}
