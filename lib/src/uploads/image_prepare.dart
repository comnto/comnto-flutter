// Getting a picked image ready for the upload route; internal.
// ignore_for_file: public_member_api_docs

import 'dart:typed_data';
import 'dart:ui' as ui;

import '../data/errors.dart';
import 'jpeg_encoder.dart';
import 'strip_metadata.dart';

/// The longest edge of an uploaded image.
const maxImageEdge = 2048;

const _qualities = [85, 75, 65, 55, 45];

/// Smaller sizes to try when even the lowest quality is over the limit.
const _fallbackEdges = [1536, 1024, 768];

/// Re-encodes [source] at most [maxEdge] on its longest edge and
/// [maxBytes] in size, which also applies its EXIF rotation and drops its
/// metadata, GPS included: the server keeps originals byte for byte and links
/// to them publicly.
///
/// An image with transparency becomes a PNG, so it keeps it; any other, a
/// JPEG. A JPEG lowers its quality, then its size, until it fits; a PNG, its
/// size. A transparent image too large as a PNG even at the smallest size
/// becomes a JPEG on white rather than fail. (WebP would be smaller, but the
/// browser that encodes it on the web is not Safari, which writes a PNG when
/// asked for WebP.)
///
/// Whatever the device can decode is accepted, HEIC included where the system
/// reads it. Animated GIF, WebP and PNG keep their frames as they are, since
/// the server stores those unchanged and re-encoding would stop them moving;
/// only their metadata chunks are dropped ([stripAnimatedMetadata]).
///
/// Throws [ComntoErrorCode.unsupportedImage] when it cannot be decoded, and
/// [ComntoErrorCode.imageTooLarge] when an animated image is over [maxBytes].
Future<Uint8List> prepareCommentImage(
  Uint8List source, {
  required int maxBytes,
  int maxEdge = maxImageEdge,
}) async {
  final edges = [maxEdge, ..._fallbackEdges.where((e) => e < maxEdge)];
  var transparent = false;
  for (final edge in edges) {
    final decoded = await _decode(source, edge);
    if (decoded.animated && _keepsAnimation(source)) {
      decoded.image.dispose();
      final stripped = stripAnimatedMetadata(source);
      if (stripped.length > maxBytes) {
        throw const ComntoException(ComntoErrorCode.imageTooLarge);
      }
      return stripped;
    }
    final image = decoded.image;
    if (edge == maxEdge) {
      transparent = _hasTransparency(await _pixels(image));
    }
    if (!transparent) {
      image.dispose();
      break;
    }
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (png == null) {
      throw const ComntoException(ComntoErrorCode.unsupportedImage);
    }
    if (png.lengthInBytes <= maxBytes) {
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    }
  }
  for (final edge in edges) {
    final decoded = await _decode(source, edge);
    final image = await _onWhite(decoded.image);
    final (width, height) = (image.width, image.height);
    final rgba = await _pixels(image);
    image.dispose();
    for (final quality in _qualities) {
      final jpeg = await encodeJpeg(rgba, width, height, quality);
      if (jpeg.length <= maxBytes) return jpeg;
    }
  }
  throw const ComntoException(ComntoErrorCode.imageTooLarge);
}

Future<Uint8List> _pixels(ui.Image image) async {
  final data = await image.toByteData();
  if (data == null) {
    throw const ComntoException(ComntoErrorCode.unsupportedImage);
  }
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// Whether any pixel of [rgba] is not fully opaque.
bool _hasTransparency(Uint8List rgba) {
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] != 0xFF) return true;
  }
  return false;
}

Future<({ui.Image image, bool animated})> _decode(
  Uint8List source,
  int edge,
) async {
  final ui.Codec codec;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(source);
    codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final longest = width > height ? width : height;
        if (longest <= edge) return const ui.TargetImageSize();
        return width > height
            ? ui.TargetImageSize(width: edge)
            : ui.TargetImageSize(height: edge);
      },
    );
    final animated = codec.frameCount > 1;
    final frame = await codec.getNextFrame();
    codec.dispose();
    return (image: frame.image, animated: animated);
  } on Object {
    throw const ComntoException(ComntoErrorCode.unsupportedImage);
  }
}

/// JPEG has no transparency, and what shows under it would be whatever the
/// pixels hold.
Future<ui.Image> _onWhite(ui.Image image) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src)
    ..drawImage(image, ui.Offset.zero, ui.Paint());
  final picture = recorder.endRecording();
  final flat = await picture.toImage(image.width, image.height);
  picture.dispose();
  image.dispose();
  return flat;
}

/// The animated types the server stores unchanged.
bool _keepsAnimation(Uint8List bytes) {
  bool starts(List<int> magic, [int at = 0]) {
    if (bytes.length < at + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[at + i] != magic[i]) return false;
    }
    return true;
  }

  return starts(const [0x47, 0x49, 0x46, 0x38]) ||
      starts(const [0x89, 0x50, 0x4E, 0x47]) ||
      (starts(const [0x52, 0x49, 0x46, 0x46]) &&
          starts(const [0x57, 0x45, 0x42, 0x50], 8));
}
