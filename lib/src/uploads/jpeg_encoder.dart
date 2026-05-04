// Encodes opaque RGBA pixels as JPEG, off the UI thread; internal.
// ignore_for_file: public_member_api_docs

export 'jpeg_encoder_io.dart'
    if (dart.library.js_interop) 'jpeg_encoder_web.dart';
