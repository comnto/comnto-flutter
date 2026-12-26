import 'dart:async';
import 'dart:typed_data';

import 'package:comnto/src/data/client.dart';
import 'package:comnto/src/data/errors.dart';
import 'package:comnto/src/data/upload_cancel_token.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fixtures.dart';

/// Takes the first body chunk, then waits forever unless aborted.
class StallingClient extends http.BaseClient {
  StallingClient({required this.supportsAbort});

  final bool supportsAbort;
  final received = Completer<void>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await request.finalize().first;
    received.complete();
    final trigger = (request as http.Abortable).abortTrigger;
    if (supportsAbort && trigger != null) {
      await trigger;
      throw http.RequestAbortedException(request.url);
    }
    return Completer<http.StreamedResponse>().future;
  }
}

Map<String, Object?> imageJson() => {
  'success': true,
  'data': {
    'original': {'url': 'https://img.example.com/a/original.jpg', 'size': 9},
    'medium': {'url': 'https://img.example.com/a/medium.webp', 'size': 5},
  },
};

Matcher throwsCode(ComntoErrorCode code) =>
    throwsA(isA<ComntoException>().having((e) => e.code, 'code', code));

void main() {
  test(
    'sends raw bytes with the trusted domain, no token, and progress',
    () async {
      late http.Request sent;
      final client = ComntoClient(
        siteSlug: 'demo',
        tokenStore: MemoryTokenStore.of('jwt'),
        trustedDomain: 'example.com',
        httpClient: MockClient((request) async {
          sent = request;
          return json(200, imageJson());
        }),
      );
      final bytes = Uint8List.fromList(
        List.generate(150 * 1024, (i) => i % 251),
      );
      final progress = <int>[];

      final image = await client.uploadImage(
        bytes,
        onProgress: (sent, total) {
          expect(total, bytes.length);
          progress.add(sent);
        },
      );

      expect(sent.method, 'POST');
      expect(sent.url.path, '/app/v1/demo/upload');
      expect(sent.url.queryParameters, {'parent': 'https://example.com'});
      expect(sent.headers.containsKey('Authorization'), isFalse);
      expect(sent.headers['Content-Type'], 'application/octet-stream');
      expect(sent.contentLength, bytes.length);
      expect(sent.bodyBytes, bytes);
      expect(progress, [65536, 131072, 153600]);
      expect(image.displayUrl, 'https://img.example.com/a/medium.webp');
    },
  );

  test('site limits are checked before sending', () async {
    var requests = 0;
    Future<ComntoClient> loaded({required bool imagesAllowed}) async {
      final site = siteJson();
      (site['config']! as Map<String, Object?>)['images_allowed'] =
          imagesAllowed;
      final client = ComntoClient(
        siteSlug: 'demo',
        httpClient: MockClient((request) async {
          requests++;
          return json(200, listJson(site: site));
        }),
      );
      await client.listComments('t', includeSite: true);
      return client;
    }

    final open = await loaded(imagesAllowed: true);
    final closed = await loaded(imagesAllowed: false);
    requests = 0;

    // The fixture's limit is 1000 bytes.
    await expectLater(
      open.uploadImage(Uint8List(1001)),
      throwsCode(ComntoErrorCode.imageTooLarge),
    );
    await expectLater(
      closed.uploadImage(Uint8List(10)),
      throwsCode(ComntoErrorCode.imagesNotAllowed),
    );
    expect(requests, 0);
  });

  for (final supportsAbort in [true, false]) {
    test('cancel ends the upload (client aborts: $supportsAbort)', () async {
      final stalling = StallingClient(supportsAbort: supportsAbort);
      final token = UploadCancelToken();
      final client = ComntoClient(
        siteSlug: 'demo',
        trustedDomain: 'example.com',
        httpClient: stalling,
      );

      final upload = client.uploadImage(
        Uint8List(200 * 1024),
        cancelToken: token,
      );
      await stalling.received.future;
      token.cancel();

      await expectLater(upload, throwsCode(ComntoErrorCode.cancelled));
    });
  }

  test('a token cancelled before the call sends nothing', () async {
    var requests = 0;
    final client = ComntoClient(
      siteSlug: 'demo',
      trustedDomain: 'example.com',
      httpClient: MockClient((_) async {
        requests++;
        return json(200, imageJson());
      }),
    );

    await expectLater(
      client.uploadImage(
        Uint8List(10),
        cancelToken: UploadCancelToken()..cancel(),
      ),
      throwsCode(ComntoErrorCode.cancelled),
    );
    expect(requests, 0);
  });
}
