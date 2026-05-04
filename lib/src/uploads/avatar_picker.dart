// Choosing an image for the user's avatar; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../data/errors.dart';
import 'image_prepare.dart';

/// Replaces the system picker in tests.
@visibleForTesting
Future<Uint8List?> Function()? debugAvatarPicker;

/// The longest edge of an uploaded avatar.
const maxAvatarEdge = 1024;

/// The user's choice from the gallery (the browser's file dialog on the web),
/// or null if they cancelled. Re-encoded as a comment image is, at most
/// [maxAvatarEdge] and [maxBytes]: that drops its metadata (GPS included),
/// which the picker's own resizing keeps on some platforms.
///
/// Throws [ComntoException] as `prepareCommentImage` does.
Future<Uint8List?> pickAvatarImage({required int maxBytes}) async {
  final override = debugAvatarPicker;
  if (override != null) return override();
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null) return null;
  return prepareCommentImage(
    await file.readAsBytes(),
    maxBytes: maxBytes,
    maxEdge: maxAvatarEdge,
  );
}

/// Whether [bytes] start like a JPEG, PNG, WebP, GIF or BMP, the types the web
/// widget accepts for an avatar. The bytes decide because a picker does not
/// always know the type, and they are what the server decodes.
bool isAcceptedAvatarImage(Uint8List bytes) {
  bool starts(List<int> magic, [int at = 0]) {
    if (bytes.length < at + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[at + i] != magic[i]) return false;
    }
    return true;
  }

  return starts(const [0xFF, 0xD8, 0xFF]) ||
      starts(const [0x89, 0x50, 0x4E, 0x47]) ||
      starts(const [0x47, 0x49, 0x46, 0x38]) ||
      starts(const [0x42, 0x4D]) ||
      (starts(const [0x52, 0x49, 0x46, 0x46]) &&
          starts(const [0x57, 0x45, 0x42, 0x50], 8));
}
