// Dropping metadata from animated images without re-encoding them; internal.
// ignore_for_file: public_member_api_docs

import 'dart:typed_data';

/// [bytes] without the metadata an animated GIF, PNG or WebP may carry
/// (EXIF, XMP, text and comments), its frames untouched: whole chunks or
/// blocks are left out, nothing is decoded. Returns [bytes] itself when there
/// is nothing to drop, and also when the file can't be walked, so an
/// unexpected layout never breaks an upload.
Uint8List stripAnimatedMetadata(Uint8List bytes) {
  try {
    if (_starts(bytes, const [0x47, 0x49, 0x46, 0x38])) return _gif(bytes);
    if (_starts(bytes, const [0x89, 0x50, 0x4E, 0x47])) return _png(bytes);
    if (_starts(bytes, const [0x52, 0x49, 0x46, 0x46]) &&
        _starts(bytes, const [0x57, 0x45, 0x42, 0x50], 8)) {
      return _webp(bytes);
    }
  } on RangeError {
    // Truncated or malformed: left as it is.
  }
  return bytes;
}

bool _starts(Uint8List bytes, List<int> magic, [int at = 0]) {
  if (bytes.length < at + magic.length) return false;
  for (var i = 0; i < magic.length; i++) {
    if (bytes[at + i] != magic[i]) return false;
  }
  return true;
}

String _ascii(Uint8List bytes, int at, int length) =>
    String.fromCharCodes(bytes, at, at + length);

/// Keeps every chunk but text, EXIF and time ones.
Uint8List _png(Uint8List bytes) {
  const dropped = {'tEXt', 'zTXt', 'iTXt', 'eXIf', 'tIME'};
  final view = ByteData.sublistView(bytes);
  final out = BytesBuilder(copy: false)..add(bytes.sublist(0, 8));
  var at = 8;
  var changed = false;
  while (at < bytes.length) {
    final length = view.getUint32(at);
    final end = at + 12 + length;
    if (end > bytes.length) throw RangeError.range(end, 0, bytes.length);
    final type = _ascii(bytes, at + 4, 4);
    if (dropped.contains(type)) {
      changed = true;
    } else {
      out.add(Uint8List.sublistView(bytes, at, end));
    }
    at = end;
    if (type == 'IEND') break;
  }
  return changed ? out.takeBytes() : bytes;
}

/// Leaves out the EXIF and XMP chunks and clears their flags in the
/// extended header.
Uint8List _webp(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  final riffEnd = 8 + view.getUint32(4, Endian.little);
  if (riffEnd > bytes.length) throw RangeError.range(riffEnd, 0, bytes.length);
  final chunks = <Uint8List>[];
  var at = 12;
  var changed = false;
  while (at + 8 <= riffEnd) {
    final size = view.getUint32(at + 4, Endian.little);
    final end = at + 8 + size + (size & 1);
    if (end > riffEnd) throw RangeError.range(end, 0, riffEnd);
    final type = _ascii(bytes, at, 4);
    if (type == 'EXIF' || type == 'XMP ') {
      changed = true;
    } else if (type == 'VP8X') {
      final chunk = Uint8List.fromList(bytes.sublist(at, end));
      // Bit 3 says there is EXIF, bit 2 XMP.
      chunk[8] &= ~0x0C;
      chunks.add(chunk);
    } else {
      chunks.add(Uint8List.sublistView(bytes, at, end));
    }
    at = end;
  }
  if (!changed) return bytes;
  final body = chunks.fold<int>(0, (n, c) => n + c.length);
  final header = ByteData(12)
    ..setUint32(0, 0x52494646)
    ..setUint32(4, 4 + body, Endian.little)
    ..setUint32(8, 0x57454250);
  final out = BytesBuilder(copy: false)..add(header.buffer.asUint8List());
  chunks.forEach(out.add);
  return out.takeBytes();
}

/// Leaves out comment blocks and application blocks other than the looping
/// ones (XMP lives in one).
Uint8List _gif(Uint8List bytes) {
  const kept = {'NETSCAPE2.0', 'ANIMEXTS1.0'};
  final out = BytesBuilder(copy: false);
  var at = 13;
  final flags = bytes[10];
  if (flags & 0x80 != 0) at += 3 * (1 << ((flags & 0x07) + 1));
  out.add(bytes.sublist(0, at));
  var changed = false;

  // The end of the data sub-blocks starting at [from].
  int subBlocks(int from) {
    var i = from;
    while (bytes[i] != 0) {
      i += bytes[i] + 1;
    }
    return i + 1;
  }

  while (true) {
    final start = at;
    switch (bytes[at]) {
      case 0x3B:
        out.add(Uint8List.sublistView(bytes, at, at + 1));
        return changed ? out.takeBytes() : bytes;
      case 0x2C:
        final local = bytes[at + 9];
        at += 10;
        if (local & 0x80 != 0) at += 3 * (1 << ((local & 0x07) + 1));
        at = subBlocks(at + 1);
        out.add(Uint8List.sublistView(bytes, start, at));
      case 0x21:
        final label = bytes[at + 1];
        at = subBlocks(at + 2);
        final drop =
            label == 0xFE ||
            (label == 0xFF &&
                !(bytes[start + 2] == 11 &&
                    kept.contains(_ascii(bytes, start + 3, 11))));
        if (drop) {
          changed = true;
        } else {
          out.add(Uint8List.sublistView(bytes, start, at));
        }
      default:
        throw RangeError('Unexpected GIF block');
    }
  }
}
