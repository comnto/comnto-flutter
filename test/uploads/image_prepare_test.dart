// The real decode and encode: also run with `--platform chrome`, where the
// browser's encoder does the JPEG.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:comnto/src/data/errors.dart';
import 'package:comnto/src/uploads/image_prepare.dart';
import 'package:comnto/src/uploads/strip_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> png(int width, int height, {bool noisy = false}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint();
  if (noisy) {
    // Compresses badly, so the size limit has something to do.
    var seed = 7;
    for (var y = 0; y < height; y += 8) {
      for (var x = 0; x < width; x += 8) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        paint.color = ui.Color(0xFF000000 | (seed & 0xFFFFFF));
        canvas.drawRect(ui.Rect.fromLTWH(x * 1.0, y * 1.0, 8, 8), paint);
      }
    }
  }
  // Leaves part of it transparent.
  paint.color = const ui.Color(0xFF204060);
  canvas.drawRect(ui.Rect.fromLTWH(0, 0, width / 2, height * 1.0), paint);
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Random pixels, which no format compresses: opaque, or with a transparent
/// [hole] in the top left corner.
Future<Uint8List> noise(int width, int height, {bool hole = false}) async {
  final rgba = Uint8List(width * height * 4);
  // Not a hand-written generator: its products pass 2^53 in JavaScript.
  final random = math.Random(11);
  for (var i = 0; i < rgba.length; i++) {
    rgba[i] = random.nextInt(256);
  }
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      rgba[(y * width + x) * 4 + 3] = hole && x < 16 && y < 16 ? 0 : 0xFF;
    }
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: width,
    height: height,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final image =
      (await (await descriptor.instantiateCodec()).getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

bool isPng(Uint8List b) =>
    b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;

Future<ui.Image> decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

bool isJpeg(Uint8List b) => b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;

/// A JPEG segment of [marker] in the header.
bool hasSegment(Uint8List b, int marker) {
  var at = 2;
  while (at + 4 < b.length && b[at] == 0xFF) {
    if (b[at + 1] == marker) return true;
    if (b[at + 1] == 0xDA) return false;
    at += 2 + (b[at + 2] << 8 | b[at + 3]);
  }
  return false;
}

/// [jpeg] with an EXIF segment saying "rotate 90°" and carrying a GPS pointer.
Uint8List withExif(Uint8List jpeg) {
  const tiff = <int>[
    0x4D, 0x4D, 0x00, 0x2A, 0, 0, 0, 8, // big-endian, first IFD at 8
    0, 2, // two entries
    0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, 6, 0, 0, // orientation = 6
    0x88, 0x25, 0, 4, 0, 0, 0, 1, 0, 0, 0, 38, // GPS IFD at 38
    0, 0, 0, 0, // no next IFD
    0, 0, // empty GPS IFD
  ];
  final body = [0x45, 0x78, 0x69, 0x66, 0, 0, ...tiff]; // "Exif\0\0"
  final length = body.length + 2;
  return Uint8List.fromList([
    0xFF,
    0xD8,
    0xFF,
    0xE1,
    length >> 8,
    length & 0xFF,
    ...body,
    ...jpeg.sublist(2),
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const roomy = 2 * 1024 * 1024;

  test('an image with transparency stays a PNG, and keeps it', () async {
    final out = await prepareCommentImage(await png(64, 64), maxBytes: roomy);
    expect(isPng(out), isTrue);
    final image = await decode(out);
    expect((image.width, image.height), (64, 64));
    final pixels = (await image.toByteData())!;
    // Top right: transparent. Top left: the colour drawn.
    expect(pixels.getUint8((10 * 64 + 54) * 4 + 3), 0);
    expect(pixels.getUint8((10 * 64 + 4) * 4 + 3), 0xFF);
  });

  test('an opaque PNG becomes a JPEG', () async {
    final out = await prepareCommentImage(
      await png(64, 64, noisy: true),
      maxBytes: roomy,
    );
    expect(isJpeg(out), isTrue);
  });

  test('a transparent PNG too large comes down in size, still a PNG', () async {
    // Incompressible: about 4 MB at 1024, 2.3 MB at 768.
    final out = await prepareCommentImage(
      await noise(1024, 1024, hole: true),
      maxBytes: 3 * 1024 * 1024,
    );
    expect(isPng(out), isTrue);
    expect((await decode(out)).width, 768);
  });

  test(
    'too large as a PNG at every size: a JPEG rather than nothing',
    () async {
      const limit = 1536 * 1024;
      final out = await prepareCommentImage(
        await noise(1024, 1024, hole: true),
        maxBytes: limit,
      );
      expect(isJpeg(out), isTrue);
      expect(out.length, lessThanOrEqualTo(limit));
    },
  );

  test('the longest edge comes down to 2048, keeping the shape', () async {
    final out = await prepareCommentImage(
      await png(3000, 1500),
      maxBytes: roomy,
    );
    final image = await decode(out);
    expect((image.width, image.height), (2048, 1024));
  });

  test('a small image is not enlarged', () async {
    final image = await decode(
      await prepareCommentImage(await png(100, 200), maxBytes: roomy),
    );
    expect((image.width, image.height), (100, 200));
  });

  test('quality, then size, drop until it fits', () async {
    const limit = 200 * 1024;
    final out = await prepareCommentImage(
      await png(1600, 1600, noisy: true),
      maxBytes: limit,
    );
    expect(out.length, lessThanOrEqualTo(limit));
    expect(isJpeg(out), isTrue);
  });

  test('too large even at its smallest: says so', () async {
    await expectLater(
      prepareCommentImage(await png(1600, 1600, noisy: true), maxBytes: 300),
      throwsA(
        isA<ComntoException>().having(
          (e) => e.code,
          'code',
          ComntoErrorCode.imageTooLarge,
        ),
      ),
    );
  });

  test('not an image: unsupported', () async {
    await expectLater(
      prepareCommentImage(
        Uint8List.fromList(List.filled(64, 0x41)),
        maxBytes: roomy,
      ),
      throwsA(
        isA<ComntoException>().having(
          (e) => e.code,
          'code',
          ComntoErrorCode.unsupportedImage,
        ),
      ),
    );
  });

  test('EXIF is applied, then dropped with the location', () async {
    final plain = await prepareCommentImage(
      await png(40, 20, noisy: true),
      maxBytes: roomy,
    );
    expect(isJpeg(plain), isTrue);
    final tagged = withExif(plain);
    expect(hasSegment(tagged, 0xE1), isTrue);

    final out = await prepareCommentImage(tagged, maxBytes: roomy);
    expect(hasSegment(out, 0xE1), isFalse);
    // Orientation 6 stands the 40×20 image up.
    final image = await decode(out);
    expect((image.width, image.height), (20, 40));
  });

  test('an animated GIF stays as it is, within the limit', () async {
    // Two 1×1 frames.
    final gif = Uint8List.fromList(const [
      0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 1, 0, 1, 0, 0x80, 0, 0, //
      0, 0, 0, 0xFF, 0xFF, 0xFF, //
      0x21, 0xF9, 4, 0, 10, 0, 0, 0, //
      0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 1, 0, //
      0x21, 0xF9, 4, 0, 10, 0, 0, 0, //
      0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x4C, 1, 0, //
      0x3B,
    ]);
    expect(await prepareCommentImage(gif, maxBytes: roomy), same(gif));
    await expectLater(
      prepareCommentImage(gif, maxBytes: 10),
      throwsA(
        isA<ComntoException>().having(
          (e) => e.code,
          'code',
          ComntoErrorCode.imageTooLarge,
        ),
      ),
    );
  });

  group('metadata of animated images', () {
    test('a GIF loses comment and XMP blocks, keeps looping and frames', () {
      const header = [
        0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 1, 0, 1, 0, 0x80, 0, 0, //
        0, 0, 0, 0xFF, 0xFF, 0xFF, //
      ];
      final loop = [0x21, 0xFF, 11, ...'NETSCAPE2.0'.codeUnits, 3, 1, 0, 0, 0];
      const frame = [
        0x21, 0xF9, 4, 0, 10, 0, 0, 0, //
        0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 1, 0, //
      ];
      final comment = [0x21, 0xFE, 3, ...'GPS'.codeUnits, 0];
      final xmp = [0x21, 0xFF, 11, ...'XMP DataXMP'.codeUnits, 2, 1, 2, 0];
      final gif = Uint8List.fromList([
        ...header, ...loop, ...comment, ...frame, ...xmp, ...frame, 0x3B, //
      ]);

      expect(stripAnimatedMetadata(gif), [
        ...header, ...loop, ...frame, ...frame, 0x3B, //
      ]);
    });

    test('a PNG loses its text and EXIF chunks', () async {
      final plain = await png(4, 4);
      List<int> chunk(String type, List<int> data) => [
        ...(ByteData(4)..setUint32(0, data.length)).buffer.asUint8List(),
        ...type.codeUnits,
        ...data,
        0, 0, 0, 0, // CRC, not checked here
      ];
      // After the signature and IHDR (8 + 25 bytes).
      final tagged = Uint8List.fromList([
        ...plain.sublist(0, 33),
        ...chunk('tEXt', 'Comment\u0000secret'.codeUnits),
        ...chunk('eXIf', const [1, 2, 3]),
        ...plain.sublist(33),
      ]);

      expect(stripAnimatedMetadata(tagged), plain);
      expect(stripAnimatedMetadata(plain), same(plain));
    });

    test('a WebP loses EXIF and XMP and their header flags', () {
      List<int> chunk(String type, List<int> data) => [
        ...type.codeUnits,
        ...(ByteData(
          4,
        )..setUint32(0, data.length, Endian.little)).buffer.asUint8List(),
        ...data,
        if (data.length.isOdd) 0,
      ];
      Uint8List riff(List<int> body) => Uint8List.fromList([
        ...'RIFF'.codeUnits,
        ...(ByteData(
          4,
        )..setUint32(0, body.length + 4, Endian.little)).buffer.asUint8List(),
        ...'WEBP'.codeUnits,
        ...body,
      ]);
      final anim = chunk('ANIM', const [0, 0, 0, 0, 0, 0]);
      final frame = chunk('ANMF', List.filled(17, 7));
      final tagged = riff([
        ...chunk('VP8X', const [0x0E, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        ...anim,
        ...frame,
        ...chunk('EXIF', const [1, 2, 3]),
        ...chunk('XMP ', const [4, 5]),
      ]);

      expect(
        stripAnimatedMetadata(tagged),
        riff([
          ...chunk('VP8X', const [0x02, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
          ...anim,
          ...frame,
        ]),
      );
    });

    test('a file it cannot walk is left as it is', () {
      final broken = Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
      expect(stripAnimatedMetadata(broken), same(broken));
    });
  });
}
