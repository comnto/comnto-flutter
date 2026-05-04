// Android and iOS: the original goes to the system share sheet, which
// offers "Save image" among its actions. No storage permission needed.
// ignore_for_file: public_member_api_docs

import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import 'image_saver.dart';

const downloads = false;

Future<ImageSaveResult> saveImage(Uri url, {Rect? origin}) async {
  try {
    final image = await fetchImage(url);
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            image.bytes,
            mimeType: image.mimeType,
            name: image.fileName,
          ),
        ],
        sharePositionOrigin: origin,
      ),
    );
    return result.status == ShareResultStatus.dismissed
        ? ImageSaveResult.dismissed
        : ImageSaveResult.done;
  } on Object catch (e) {
    if (kDebugMode) debugPrint('Comnto: the image was not shared ($e).');
    return ImageSaveResult.failed;
  }
}
