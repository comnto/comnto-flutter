// JPEG encoding on Android and iOS: pure Dart, in another isolate; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

Future<Uint8List> encodeJpeg(
  Uint8List rgba,
  int width,
  int height,
  int quality,
) => compute(_encode, (rgba, width, height, quality));

Uint8List _encode((Uint8List, int, int, int) job) {
  final (rgba, width, height, quality) = job;
  return img.encodeJpg(
    img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      bytesOffset: rgba.offsetInBytes,
      numChannels: 4,
    ),
    quality: quality,
  );
}
