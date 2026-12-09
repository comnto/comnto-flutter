// Internal conversions from the generated types; not exported.
// ignore_for_file: public_member_api_docs

import '../generated/models.dart' as api;
import '../generated/operations.dart' as api;
import '../realtime/decision.dart';
import 'models.dart';
import 'site_settings_parser.dart';

/// Removes bidi embedding, override and isolate controls (U+202A–U+202E,
/// U+2066–U+2069) from a user-chosen name, so it cannot reorder or flip the
/// text drawn after it (the date, a reply's "@name").
String? plainName(String? name) => name?.replaceAll(_bidiControls, '');

final _bidiControls = RegExp('[\u202A-\u202E\u2066-\u2069]');

Comment commentFrom(api.Comment c, {List<api.Comment>? replies}) => Comment(
  id: c.uuid,
  parentId: c.parent,
  author: authorFrom(c.user),
  bodyHtml: c.body,
  status: switch (c.status) {
    api.CommentStatus.approved => CommentStatus.approved,
    api.CommentStatus.pending => CommentStatus.pending,
    api.CommentStatus.rejected => CommentStatus.rejected,
    api.CommentStatus.hidden => CommentStatus.hidden,
    api.CommentStatus.unknown => CommentStatus.unknown,
  },
  repliesCount: c.repliesCount ?? 0,
  votes: votesFrom(c.votes),
  isPinned: c.isPinned,
  isEdited: c.isEdited,
  isDeleted: c.isDeleted,
  createdAt: c.createdAt,
  replies: [
    for (final r in replies ?? const <api.Comment>[])
      commentFrom(r, replies: r is api.PreloadedComment ? r.replies : null),
  ],
);

CommentAuthor authorFrom(api.CommentAuthor? a) => switch (a) {
  api.MemberUser() => MemberAuthor(
    id: a.uuid,
    name: plainName(a.name),
    username: plainName(a.username),
    isModerator: a.isModerator,
    smallAvatarUrl: a.avatarSmallUrl,
    mediumAvatarUrl: a.avatarMediumUrl,
  ),
  api.GuestUser() => GuestAuthor(name: a.name),
  api.UnknownCommentAuthor(:final json) => UnknownAuthor(
    name: json['name'] is String ? plainName(json['name']! as String) : null,
  ),
  null => const UnknownAuthor(),
};

CommentVotes votesFrom(api.Votes v) => CommentVotes(
  upvotes: v.upvotesCount,
  downvotes: v.downvotesCount,
  userVote: switch (v.userVote) {
    1 => Vote.up,
    -1 => Vote.down,
    _ => null,
  },
);

CommentSort sortFrom(api.SortOrder s) => switch (s) {
  api.SortOrder.popular => CommentSort.popular,
  api.SortOrder.latest => CommentSort.latest,
  api.SortOrder.oldest => CommentSort.oldest,
  api.SortOrder.unknown => CommentSort.unknown,
};

/// Null for [CommentSort.unknown], so the server applies the site default.
api.SortOrder? sortTo(CommentSort? s) => switch (s) {
  CommentSort.popular => api.SortOrder.popular,
  CommentSort.latest => api.SortOrder.latest,
  CommentSort.oldest => api.SortOrder.oldest,
  CommentSort.unknown || null => null,
};

EditorTool editorToolFrom(api.EditorTool t) => switch (t) {
  api.EditorTool.bold => EditorTool.bold,
  api.EditorTool.italic => EditorTool.italic,
  api.EditorTool.underline => EditorTool.underline,
  api.EditorTool.strike => EditorTool.strike,
  api.EditorTool.spoiler => EditorTool.spoiler,
  api.EditorTool.code => EditorTool.code,
  api.EditorTool.codeBlock => EditorTool.codeBlock,
  api.EditorTool.link => EditorTool.link,
  api.EditorTool.unknown => EditorTool.unknown,
};

api.PostReportCreateBodyReason reportReasonTo(ReportReason r) => switch (r) {
  ReportReason.spam => api.PostReportCreateBodyReason.spam,
  ReportReason.abuse => api.PostReportCreateBodyReason.abuse,
  ReportReason.hate => api.PostReportCreateBodyReason.hate,
  ReportReason.inappropriate => api.PostReportCreateBodyReason.inappropriate,
  ReportReason.misinformation => api.PostReportCreateBodyReason.misinfo,
  ReportReason.offTopic => api.PostReportCreateBodyReason.offtopic,
  ReportReason.impersonation => api.PostReportCreateBodyReason.impersonation,
  ReportReason.privacy => api.PostReportCreateBodyReason.privacy,
  ReportReason.copyright => api.PostReportCreateBodyReason.copyright,
  ReportReason.selfHarm => api.PostReportCreateBodyReason.selfharm,
  ReportReason.illegal => api.PostReportCreateBodyReason.illegal,
  ReportReason.childExploitation => api.PostReportCreateBodyReason.cse,
  ReportReason.other => api.PostReportCreateBodyReason.other,
};

Topic topicFrom(api.Topic t) {
  final topic = Topic(
    identifier: t.identifier,
    title: t.title,
    isClosed: t.isClosed,
    commentsCount: t.commentsCount,
  );
  topicCountsReplies[topic] = _countsReplies(t);
  return topic;
}

/// Whether a topic's `commentsCount` includes replies (the site's
/// `comment_count_includes_replies`, which the API does not send); null when
/// its counters can't tell, as while it has no replies.
final topicCountsReplies = Expando<bool>();

bool? _countsReplies(api.Topic t) {
  final (count, roots, all) = (
    t.commentsCount,
    t.approvedRootCommentsCount,
    t.approvedCommentsCount,
  );
  if (count == null || roots == null || all == null || all == roots) {
    return null;
  }
  return count != roots;
}

CommentPage commentListPageFrom(api.GetCommentListResponse r) => CommentPage(
  comments: [for (final c in r.data) commentFrom(c, replies: c.replies)],
  nextCursor: r.meta.nextCursor,
  hasMore: r.meta.hasMore,
  total: r.meta.total ?? r.topic?.commentsCount,
  topic: r.topic == null ? null : topicFrom(r.topic!),
  site: r.site == null ? null : siteSettingsFromJson(r.site),
);

CommentPage repliesPageFrom(api.GetCommentRepliesListResponse r) => CommentPage(
  comments: [for (final c in r.data) commentFrom(c)],
  nextCursor: r.meta.nextCursor,
  hasMore: r.meta.hasMore,
);

VoterPage voterPageFrom(api.GetVoteListResponse r) => VoterPage(
  voters: [
    for (final u in r.data)
      CommentVoter(
        id: u.uuid,
        name: plainName(u.name),
        username: plainName(u.username),
        isModerator: u.isModerator,
        smallAvatarUrl: u.avatarSmallUrl,
        mediumAvatarUrl: u.avatarMediumUrl,
      ),
  ],
  nextCursor: r.meta.nextCursor,
  hasMore: r.meta.hasMore,
);

TopicSummary topicSummaryFrom(api.TopicSummary s) => TopicSummary(
  identifier: s.identifier,
  commentsCount: s.commentsCount,
  rootCommentsCount: s.rootCommentsCount,
  previews: [
    for (final p in s.previews ?? const <api.CommentPreview>[])
      CommentPreview(
        id: p.uuid,
        author: switch (p.author.type) {
          api.CommentPreviewAuthorType.member => MemberAuthor(
            id: null,
            name: plainName(p.author.name),
            username: null,
            isModerator: false,
            smallAvatarUrl: p.author.avatarSmallUrl,
          ),
          api.CommentPreviewAuthorType.guest => GuestAuthor(
            name: plainName(p.author.name),
          ),
          api.CommentPreviewAuthorType.unknown => UnknownAuthor(
            name: plainName(p.author.name),
          ),
        },
        createdAt: p.createdAt,
        upvotes: p.votes.upvotesCount,
        downvotes: p.votes.downvotesCount,
        repliesCount: p.repliesCount,
        excerpt: p.excerpt,
        hasSpoiler: p.hasSpoiler,
        imageUrl: p.imageUrl,
        imagesOnly: p.imagesOnly,
      ),
  ],
);

UploadedImage uploadedImageFrom(api.Image i) => UploadedImage(
  originalUrl: i.original.url,
  mediumUrl: i.medium?.url,
  smallUrl: i.small?.url,
);

UserProfilePage userProfilePageFrom(api.GetUserCommentsListResponse r) {
  final u = r.data.user;
  return UserProfilePage(
    user: UserProfile(
      id: u.uuid,
      name: plainName(u.name),
      username: plainName(u.username),
      isModerator: u.isModerator,
      commentsCount: u.commentsCount,
      smallAvatarUrl: u.avatarSmallUrl,
      mediumAvatarUrl: u.avatarMediumUrl,
    ),
    comments: [
      for (final c in r.data.comments)
        ProfileComment(
          comment: commentFrom(c),
          topic: switch (c.topic) {
            final t? when t.identifier != null => CommentTopicInfo(
              identifier: t.identifier!,
              title: t.title,
              url: t.url,
              commentUrl: c.url,
            ),
            _ => null,
          },
        ),
    ],
    nextCursor: r.meta.nextCursor,
    hasMore: r.meta.hasMore,
  );
}

UsernameCheck usernameCheckFrom(api.GetProfileUsernameCheckResponse r) =>
    UsernameCheck(
      available: r.available,
      normalized: r.normalized,
      refusal: r.available
          ? null
          : switch (r.reason) {
              'invalid' => UsernameRefusal.invalid,
              'too_short' => UsernameRefusal.tooShort,
              'taken' => UsernameRefusal.taken,
              _ => UsernameRefusal.unknown,
            },
    );

ComntoUser userFrom(api.SelfUser u) => ComntoUser(
  id: u.uuid,
  name: plainName(u.name),
  username: plainName(u.username),
  email: u.email,
  isModerator: u.isModerator,
  smallAvatarUrl: u.avatarSmallUrl,
  mediumAvatarUrl: u.avatarMediumUrl,
);

/// The realtime decision on a first page; null when the server sent none.
RealtimeDecision? realtimeDecisionFrom(api.GetCommentListResponse r) {
  final realtime = r.realtime;
  if (realtime == null) return null;
  return RealtimeDecision(
    socket: realtime.mode == api.GetCommentListResponseRealtimeMode.websocket,
    pollInterval: Duration(milliseconds: realtime.pollIntervalMs),
    ticket: realtime.ticket,
    topicId: r.topic?.uuid,
  );
}
