import 'dart:convert';

import 'package:comnto/src/generated/api.dart';
import 'package:comnto/src/generated/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late http.Request sent;

  ComntoRawApi api(int status, Object body) => ComntoRawApi(
    client: MockClient((request) async {
      sent = request;
      return http.Response(
        body is String ? body : jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
      );
    }),
    baseUrl: Uri.parse('https://api.example.com/'),
  );

  test('topic summary repeats the topic parameter', () async {
    final response = await api(200, {
      'success': true,
      'data': [
        {
          'identifier': 'a',
          'comments_count': 3,
          'root_comments_count': 2,
          'previews': [
            {
              'uuid': '8b91b006-dc05-411d-88f4-0f5024209731',
              'author': {'type': 'guest', 'name': null},
              'created_at': '2026-10-31T07:30:00.000Z',
              'votes': {'upvotes_count': 1, 'downvotes_count': 0},
              'replies_count': 0,
              'excerpt': 'Hi',
              'has_spoiler': false,
              'image_url': null,
              'images_only': false,
            },
          ],
        },
      ],
    }).getTopicSummary(siteSlug: 'my site', topic: ['a', 'b/c'], previews: 2);

    expect(sent.method, 'GET');
    expect(sent.url.path, '/app/v1/my%20site/topics/summary');
    expect(sent.url.query, 'topic=a&topic=b%2Fc&previews=2');
    expect(sent.url.queryParametersAll['topic'], ['a', 'b/c']);
    expect(sent.headers.containsKey('Authorization'), isFalse);

    final preview = response.data.single.previews!.single;
    expect(preview.author.type, CommentPreviewAuthorType.guest);
    expect(preview.votes.upvotesCount, 1);
  });

  test('omitted query parameters are not sent; bearer and enums are', () async {
    await api(200, {
      'success': true,
      'data': <Object?>[],
      'meta': {'next_cursor': null, 'has_more': false},
    }).getCommentList(
      siteSlug: 's',
      topicIdentifier: 't',
      sortBy: SortOrder.latest,
      bearer: 'jwt',
    );

    expect(sent.url.query, 'sort_by=latest');
    expect(sent.headers['Authorization'], 'Bearer jwt');
  });

  test('errors carry status, code, message and wait time', () async {
    final call = api(429, {
      'success': false,
      'error': 'errors.commentThrottled',
      'code': 'comment_throttled',
      'wait_seconds': 42,
    }).getCommentList(siteSlug: 's', topicIdentifier: 't');

    await expectLater(
      call,
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'status', 429)
            .having((e) => e.code, 'code', 'comment_throttled')
            .having((e) => e.error, 'error', 'errors.commentThrottled')
            .having((e) => e.waitSeconds, 'wait', 42),
      ),
    );
  });

  test('a success body of the wrong shape is a format error', () async {
    await expectLater(
      api(200, {
        'success': true,
      }).getCommentList(siteSlug: 's', topicIdentifier: 't'),
      throwsA(isA<ApiFormatException>()),
    );
  });
}
