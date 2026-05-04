// JPEG encoding in the browser: its own encoder, through a canvas, because
// isolates do not exist there and encoding in Dart would freeze the page;
// internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<Uint8List> encodeJpeg(
  Uint8List rgba,
  int width,
  int height,
  int quality,
) async {
  final canvas = web.HTMLCanvasElement()
    ..width = width
    ..height = height;
  final context = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
  context.putImageData(
    web.ImageData(Uint8ClampedList.sublistView(rgba).toJS, width, height.toJS),
    0,
    0,
  );
  final done = Completer<web.Blob?>();
  canvas.toBlob(
    ((web.Blob? blob) {
      done.complete(blob);
    }).toJS,
    'image/jpeg',
    (quality / 100).toJS,
  );
  final blob = await done.future;
  if (blob == null) throw StateError('The browser did not encode the image');
  final buffer = await blob.arrayBuffer().toDart;
  return buffer.toDart.asUint8List();
}
