// Web: the original is fetched and handed to the browser as a download.
// The fetch needs CORS on the image host; without it the image opens in a
// new tab instead, where the reader can save it.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:js_interop';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:web/web.dart' as web;

import 'image_saver.dart';

const downloads = true;

Future<ImageSaveResult> saveImage(Uri url, {Rect? origin}) async {
  try {
    final image = await fetchImage(url);
    final blob = web.Blob(
      [image.bytes.toJS].toJS,
      web.BlobPropertyBag(type: image.mimeType ?? ''),
    );
    final href = web.URL.createObjectURL(blob);
    final link = web.HTMLAnchorElement()
      ..href = href
      ..download = image.fileName;
    web.document.body?.append(link);
    link.click();
    link.remove();
    // The browser has started the download by then.
    Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(href));
    return ImageSaveResult.done;
  } on Object catch (e) {
    if (kDebugMode) debugPrint('Comnto: download failed, opening a tab ($e).');
    try {
      final opened = await launchUrl(url, webOnlyWindowName: '_blank');
      return opened ? ImageSaveResult.openedInBrowser : ImageSaveResult.failed;
    } on Object {
      return ImageSaveResult.failed;
    }
  }
}
