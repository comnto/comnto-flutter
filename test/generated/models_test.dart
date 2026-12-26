import 'package:comnto/src/generated/models.dart';
import 'package:comnto/src/generated/operations.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> comment({Object? status = 'approved', Object? user}) => {
  'uuid': '8b91b006-dc05-411d-88f4-0f5024209731',
  'body': null,
  'status': status,
  'user': ?user,
  'parent': null,
  'votes': {'upvotes_count': 2, 'downvotes_count': 0, 'user_vote': null},
  'is_pinned': false,
  'is_edited': false,
  'is_deleted': true,
  'created_at': '2026-10-31T07:30:00.000Z',
};

void main() {
  test('required-nullable fields are kept as null, optional ones omitted', () {
    final parsed = Comment.fromJson(comment());

    expect(parsed.body, isNull);
    expect(parsed.user, isNull);
    expect(parsed.repliesCount, isNull);
    expect(parsed.createdAt, DateTime.utc(2026, 10, 31, 7, 30));

    final json = parsed.toJson();
    expect(json.containsKey('body'), isTrue);
    expect(json['body'], isNull);
    expect(json.containsKey('replies_count'), isFalse);
    expect(json.containsKey('user'), isFalse);
    expect(json['created_at'], '2026-10-31T07:30:00.000Z');
  });

  test('a missing required field fails to parse', () {
    expect(
      () => Comment.fromJson(comment()..remove('is_pinned')),
      throwsA(isA<TypeError>()),
    );
  });

  test('unknown enum values fall back to unknown', () {
    expect(CommentStatus.fromJson('pending'), CommentStatus.pending);
    expect(
      Comment.fromJson(comment(status: 'archived')).status,
      CommentStatus.unknown,
    );
    expect(Comment.fromJson(comment(status: 3)).status, CommentStatus.unknown);
  });

  test('comment authors are told apart by type, unknown types kept', () {
    final member = Comment.fromJson(
      comment(
        user: {
          'type': 'member',
          'uuid': null,
          'name': 'A',
          'username': null,
          'is_moderator': true,
        },
      ),
    ).user;
    expect(member, isA<MemberUser>().having((u) => u.isModerator, 'mod', true));
    expect(member!.toJson()['type'], 'member');

    final guest = CommentAuthor.fromJson({'type': 'guest', 'name': null});
    expect(guest, isA<GuestUser>().having((u) => u.name, 'name', isNull));

    final bot = {'type': 'bot', 'name': 'B'};
    final unknown = CommentAuthor.fromJson(bot);
    expect(unknown, isA<UnknownCommentAuthor>());
    expect(unknown.toJson(), bot);
  });

  test('a vote is 1, -1 or null', () {
    Votes votes(Object? value) => Votes.fromJson({
      'upvotes_count': 0,
      'downvotes_count': 0,
      'user_vote': value,
    });
    expect(votes(-1).userVote, -1);
    expect(votes(1).userVote, 1);
    expect(votes(null).userVote, isNull);
  });

  test('a comment with replies is a Comment', () {
    final response = GetCommentListResponse.fromJson({
      'success': true,
      'data': [
        {
          ...comment(),
          'replies': [comment()],
        },
      ],
      'meta': {'next_cursor': null, 'has_more': false},
    });

    final item = response.data.single;
    expect(item, isA<Comment>());
    expect(item.replies, hasLength(1));
    expect(item.toJson()['replies'], hasLength(1));
    expect(item.toJson()['uuid'], comment()['uuid']);
    expect(response.topic, isNull);
    expect(response.meta.total, isNull);
  });
}
