import 'dart:ui' show TextDirection;

/// A comment or a reply.
final class Comment {
  /// Creates a comment.
  const Comment({
    required this.id,
    required this.parentId,
    required this.author,
    required this.bodyHtml,
    required this.status,
    required this.repliesCount,
    required this.votes,
    required this.isPinned,
    required this.isEdited,
    required this.isDeleted,
    required this.createdAt,
    this.replies = const [],
  });

  /// The comment's id.
  final String id;

  /// The id of the comment this one replies to, or null for a top-level
  /// comment.
  ///
  /// The server may attach a reply to a higher comment than the one it was
  /// sent to (nesting depth is limited per site), so place a new reply by this
  /// value, not by the id it was sent with.
  final String? parentId;

  /// Who wrote the comment.
  final CommentAuthor author;

  /// The body as sanitised HTML, or null when the comment is deleted.
  final String? bodyHtml;

  /// The moderation status, as the current user is allowed to see it.
  final CommentStatus status;

  /// The number of direct replies.
  final int repliesCount;

  /// Vote counts and the current user's vote.
  final CommentVotes votes;

  /// Whether a moderator pinned the comment. Pinned comments sort first.
  final bool isPinned;

  /// Whether the comment was edited after it was posted.
  final bool isEdited;

  /// Whether the comment was deleted. A deleted comment may still be listed
  /// so its replies keep their place.
  final bool isDeleted;

  /// When the comment was posted.
  final DateTime createdAt;

  /// Replies delivered with the comment: when fetching a single comment, or
  /// the chain down to a comment a list was asked to preload. Empty
  /// otherwise; load replies page by page instead.
  final List<Comment> replies;
}

/// The signed-in user.
final class ComntoUser {
  /// Creates a user.
  const ComntoUser({
    required this.id,
    required this.name,
    required this.username,
    required this.email,
    required this.isModerator,
    this.smallAvatarUrl,
    this.mediumAvatarUrl,
  });

  /// The user's id, the one [MemberAuthor.id] carries on their comments.
  final String? id;

  /// The display name, if any.
  final String? name;

  /// The username, if any.
  final String? username;

  /// The user's email address.
  final String email;

  /// Whether the user moderates this site.
  final bool isModerator;

  /// A small avatar image, if the user has one.
  final String? smallAvatarUrl;

  /// A medium avatar image, if the user has one.
  final String? mediumAvatarUrl;
}

/// A user's public profile.
final class UserProfile {
  /// Creates a profile.
  const UserProfile({
    required this.id,
    required this.name,
    required this.username,
    required this.isModerator,
    required this.commentsCount,
    this.smallAvatarUrl,
    this.mediumAvatarUrl,
  });

  /// The user's id, the one [MemberAuthor.id] carries on their comments.
  final String? id;

  /// The display name, if any.
  final String? name;

  /// The username, if any.
  final String? username;

  /// Whether the user moderates this site.
  final bool isModerator;

  /// How many of the user's comments on this site the current viewer may see.
  final int commentsCount;

  /// A small avatar image, if the user has one.
  final String? smallAvatarUrl;

  /// A medium avatar image, if the user has one.
  final String? mediumAvatarUrl;
}

/// The topic a comment in a user's history belongs to, as the server knows it.
final class CommentTopicInfo {
  /// Creates topic information.
  const CommentTopicInfo({
    required this.identifier,
    this.title,
    this.url,
    this.commentUrl,
  });

  /// The identifier the site uses for the topic's page.
  final String identifier;

  /// The page title the topic was created with, if any.
  final String? title;

  /// The page address the topic was created with, if any.
  final String? url;

  /// [url] with this comment's anchor, if the topic has a [url].
  final String? commentUrl;
}

/// One comment of a user's history. The comment's [Comment.repliesCount] is
/// always 0 here: the server leaves it out.
final class ProfileComment {
  /// Creates a history row.
  const ProfileComment({required this.comment, required this.topic});

  /// The comment. Its body is null when it is deleted.
  final Comment comment;

  /// Its topic; null when the server does not say.
  final CommentTopicInfo? topic;
}

/// A page of a user's comment history, with their profile.
final class UserProfilePage {
  /// Creates a page.
  const UserProfilePage({
    required this.user,
    required this.comments,
    required this.nextCursor,
    required this.hasMore,
  });

  /// The user.
  final UserProfile user;

  /// The comments, latest first, as the current viewer may see them.
  final List<ProfileComment> comments;

  /// Pass to get the next page; null on the last one.
  final String? nextCursor;

  /// Whether another page exists.
  final bool hasMore;
}

/// Why a username cannot be used.
enum UsernameRefusal {
  /// It has no usable characters after normalising.
  invalid,

  /// Shorter than 3 characters after normalising.
  tooShort,

  /// Someone else has it.
  taken,

  /// A reason this package does not know yet.
  unknown,
}

/// The answer to `ComntoClient.checkUsername`.
final class UsernameCheck {
  /// Creates a check result.
  const UsernameCheck({
    required this.available,
    required this.normalized,
    required this.refusal,
  });

  /// Whether the username can be used.
  final bool available;

  /// The username as it would be stored, if it can be stored at all.
  final String? normalized;

  /// Why it cannot be used; null when [available].
  final UsernameRefusal? refusal;
}

/// A user who voted on a comment.
final class CommentVoter {
  /// Creates a voter.
  const CommentVoter({
    required this.id,
    required this.name,
    required this.username,
    required this.isModerator,
    this.smallAvatarUrl,
    this.mediumAvatarUrl,
  });

  /// The user's id, the one [MemberAuthor.id] carries on their comments.
  final String? id;

  /// The display name, if any.
  final String? name;

  /// The username, if any.
  final String? username;

  /// Whether the user moderates this site.
  final bool isModerator;

  /// A small avatar image, if the user has one.
  final String? smallAvatarUrl;

  /// A medium avatar image, if the user has one.
  final String? mediumAvatarUrl;
}

/// A page of a comment's voters.
final class VoterPage {
  /// Creates a page.
  const VoterPage({
    required this.voters,
    required this.nextCursor,
    required this.hasMore,
  });

  /// The voters on this page, latest vote first. Guests' votes are counted
  /// but have no account to list, so a page can hold fewer voters than asked,
  /// even none, with more to come.
  final List<CommentVoter> voters;

  /// The cursor for the next page, or null when this is the last page.
  final String? nextCursor;

  /// Whether another page exists.
  final bool hasMore;
}

/// Who wrote a comment: a member, a guest, or an author type this version of
/// the package does not know.
sealed class CommentAuthor {
  const CommentAuthor();

  /// The display name, or null when there is none (for example an anonymous
  /// guest).
  String? get name;
}

/// A signed-in member.
final class MemberAuthor extends CommentAuthor {
  /// Creates a member author.
  const MemberAuthor({
    required this.id,
    required this.name,
    required this.username,
    required this.isModerator,
    this.smallAvatarUrl,
    this.mediumAvatarUrl,
  });

  /// The member's id, or null when it is not provided (in comment previews).
  final String? id;

  @override
  final String? name;

  /// The member's username, or null when there is none or it is not provided.
  final String? username;

  /// Whether the member moderates this site. Always false in comment
  /// previews.
  final bool isModerator;

  /// A small avatar image, if the member has one.
  final String? smallAvatarUrl;

  /// A medium avatar image, if the member has one.
  final String? mediumAvatarUrl;
}

/// A guest who posted without an account.
final class GuestAuthor extends CommentAuthor {
  /// Creates a guest author.
  const GuestAuthor({required this.name});

  @override
  final String? name;
}

/// An author the server describes in a way this version of the package does
/// not know, or a missing author.
final class UnknownAuthor extends CommentAuthor {
  /// Creates an unknown author.
  const UnknownAuthor({this.name});

  @override
  final String? name;
}

/// The moderation status of a comment.
enum CommentStatus {
  /// Visible to everyone.
  approved,

  /// Waiting for moderation; visible only to its author and moderators.
  pending,

  /// Rejected by moderation; visible only to moderators.
  rejected,

  /// Hidden by moderation; visible only to moderators.
  hidden,

  /// A status this version of the package does not know.
  unknown,
}

/// A vote on a comment.
enum Vote {
  /// An upvote.
  up,

  /// A downvote.
  down,
}

/// Vote counts on a comment, and the current user's vote.
final class CommentVotes {
  /// Creates vote counts.
  const CommentVotes({
    required this.upvotes,
    required this.downvotes,
    this.userVote,
  });

  /// The number of upvotes.
  final int upvotes;

  /// The number of downvotes.
  final int downvotes;

  /// The current user's vote, or null when they have not voted or are not
  /// signed in.
  final Vote? userVote;
}

/// The order of a comment list.
enum CommentSort {
  /// Highest score first.
  popular,

  /// Newest first.
  latest,

  /// Oldest first.
  oldest,

  /// An order this version of the package does not know. Sent as no order,
  /// so the site's default applies.
  unknown,
}

/// Why a comment is reported.
enum ReportReason {
  /// Spam or advertising.
  spam,

  /// Harassment or abuse.
  abuse,

  /// Hate speech.
  hate,

  /// Inappropriate content.
  inappropriate,

  /// False or misleading information.
  misinformation,

  /// Off topic.
  offTopic,

  /// Pretending to be someone else.
  impersonation,

  /// Private information about someone.
  privacy,

  /// Copyright infringement.
  copyright,

  /// Self-harm or suicide.
  selfHarm,

  /// Illegal content.
  illegal,

  /// Child sexual exploitation.
  childExploitation,

  /// Another reason; details are required.
  other,
}

/// A formatting tool of the comment editor. Sites can disable tools.
enum EditorTool {
  /// Bold text.
  bold,

  /// Italic text.
  italic,

  /// Underlined text.
  underline,

  /// Struck-through text.
  strike,

  /// Text hidden until the reader reveals it.
  spoiler,

  /// Inline code.
  code,

  /// A code block.
  codeBlock,

  /// Links.
  link,

  /// A tool this version of the package does not know.
  unknown,
}

/// A page of comments or replies.
///
/// Pages are cursor-based: pass [nextCursor] to the same list call, with the
/// same sort order, to get the next page. A cursor is only valid for the sort
/// order it came from; start again without a cursor when the order changes.
final class CommentPage {
  /// Creates a page.
  const CommentPage({
    required this.comments,
    required this.nextCursor,
    required this.hasMore,
    this.total,
    this.topic,
    this.site,
  });

  /// The comments on this page, in the requested order.
  final List<Comment> comments;

  /// The cursor for the next page, or null when this is the last page.
  final String? nextCursor;

  /// Whether more pages follow.
  final bool hasMore;

  /// The topic's public comment count, on the first page of a topic's
  /// comments. Null on later pages and on reply pages.
  final int? total;

  /// The topic, on the first page of a topic's comments. Null on later
  /// pages, on reply pages, and when the topic has no comments yet (the first
  /// comment creates it).
  final Topic? topic;

  /// The site's settings, when they were requested.
  final SiteSettings? site;
}

/// A topic: the comment thread of one page of the site.
final class Topic {
  /// Creates a topic.
  const Topic({
    required this.identifier,
    required this.title,
    required this.isClosed,
    this.commentsCount,
  });

  /// The identifier the site uses for this page.
  final String identifier;

  /// The page title the topic was created with, if any.
  final String? title;

  /// Whether new comments are refused.
  final bool isClosed;

  /// The public comment count, if the server sent it.
  final int? commentsCount;
}

/// The site settings the package needs.
///
/// Settings are read leniently: a setting the server leaves out, or sends in a
/// form this package cannot read, takes a conservative default (features off,
/// the server's documented limits) instead of failing the page. Display
/// settings that depend on the site's plan are already resolved here.
final class SiteSettings {
  /// Creates site settings. The defaults are the ones used for settings the
  /// server does not send.
  const SiteSettings({
    this.primaryDomain,
    this.imagesAllowed = false,
    this.maxImagesPerComment = 1,
    this.maxMentionsPerComment = 5,
    this.maxImageBytes = 2 * 1024 * 1024,
    this.maxCommentLength = 1000,
    this.disabledEditorTools = const {},
    this.defaultSort = CommentSort.popular,
    this.guestCommentsAllowed = false,
    this.guestReportsAllowed = false,
    this.ssoEnabled = false,
    this.ssoOnly = false,
    this.profilesEnabled = false,
    this.brandingHidden = false,
    this.canHideBranding = false,
    this.language = 'en',
    this.direction,
    this.colors = const {},
    this.customStrings = const {},
    this.commentingPolicyHtml,
    this.reportingPolicyHtml,
  });

  /// The site's primary domain, for example `example.com`, or null when the
  /// server did not send one.
  final String? primaryDomain;

  /// Whether comments may contain images. False when the site allows no
  /// images per comment.
  final bool imagesAllowed;

  /// The most images one comment may contain.
  final int maxImagesPerComment;

  /// The most @mentions one comment may contain; 0 turns mentions off.
  final int maxMentionsPerComment;

  /// Whether comments may mention users.
  bool get mentionsAllowed => maxMentionsPerComment > 0;

  /// The largest image upload, in bytes.
  final int maxImageBytes;

  /// The longest comment, counted as visible text in Unicode code points.
  final int maxCommentLength;

  /// Editor tools the site turned off.
  final Set<EditorTool> disabledEditorTools;

  /// The sort order used when none is requested.
  final CommentSort defaultSort;

  /// Whether guests may post comments.
  final bool guestCommentsAllowed;

  /// Whether guests may report comments.
  final bool guestReportsAllowed;

  /// Whether the site accepts sign-in through its own accounts (SSO).
  final bool ssoEnabled;

  /// Whether members' profiles are open to readers on this site. The site's
  /// owner decides; the ready-made comments follow it.
  final bool profilesEnabled;

  /// Whether only the site's own sign-in (SSO) is accepted. Comnto's own
  /// sign-in (email and password, Google) is then not offered.
  final bool ssoOnly;

  /// Whether the Comnto branding should be hidden. True only when the site
  /// hides it and its plan allows that.
  final bool brandingHidden;

  /// Whether the site's plan allows hiding the Comnto branding (in the
  /// dashboard for every client, or by a host in its own app).
  final bool canHideBranding;

  /// The site's language, as a locale code such as `en` or `pt-BR`.
  final String language;

  /// The text direction the site set for its comments, or null to follow the
  /// language.
  final TextDirection? direction;

  /// The site's colours by name (for example `primary`, `surface`, `text`),
  /// as CSS colour values. Empty unless the site set colours and its plan
  /// allows custom colours.
  final Map<String, String> colors;

  /// The site's own wording for the interface: messages by locale code,
  /// nested by key. Empty unless the site set some and its plan allows it.
  final Map<String, Map<String, Object?>> customStrings;

  /// The site's commenting policy as sanitised HTML, if it shows one.
  final String? commentingPolicyHtml;

  /// The site's reporting policy as sanitised HTML, if it shows one.
  final String? reportingPolicyHtml;
}

/// The comment count of a topic, and optionally a preview of its first
/// comments.
final class TopicSummary {
  /// Creates a topic summary.
  const TopicSummary({
    required this.identifier,
    required this.commentsCount,
    this.rootCommentsCount = 0,
    this.previews = const [],
  });

  /// The topic identifier, as requested.
  final String identifier;

  /// The public comment count, with or without replies as the site counts
  /// them. Zero for a topic that does not exist yet.
  final int commentsCount;

  /// The approved top-level comments, whatever the site counts in
  /// [commentsCount].
  final int rootCommentsCount;

  /// The first top-level comments in popular order, pinned first. Empty when
  /// previews were not requested.
  final List<CommentPreview> previews;
}

/// A short, plain-text preview of a top-level comment.
final class CommentPreview {
  /// Creates a comment preview.
  const CommentPreview({
    required this.id,
    required this.author,
    required this.createdAt,
    required this.upvotes,
    required this.downvotes,
    required this.repliesCount,
    required this.excerpt,
    required this.hasSpoiler,
    required this.imageUrl,
    required this.imagesOnly,
  });

  /// The comment's id.
  final String id;

  /// Who wrote the comment.
  final CommentAuthor author;

  /// When the comment was posted.
  final DateTime createdAt;

  /// The number of upvotes.
  final int upvotes;

  /// The number of downvotes.
  final int downvotes;

  /// The number of direct replies.
  final int repliesCount;

  /// The start of the comment as plain text, with spoiler text masked.
  final String excerpt;

  /// Whether the comment contains a spoiler.
  final bool hasSpoiler;

  /// The first image outside a spoiler, if any.
  final String? imageUrl;

  /// Whether the comment has images and no text.
  final bool imagesOnly;
}

/// An uploaded image, ready to be placed in a comment.
final class UploadedImage {
  /// Creates an uploaded image.
  const UploadedImage({
    required this.originalUrl,
    this.mediumUrl,
    this.smallUrl,
  });

  /// The image as uploaded.
  final String originalUrl;

  /// A medium-size copy, when the server made one.
  final String? mediumUrl;

  /// A small copy, when the server made one.
  final String? smallUrl;

  /// The best URL to show inside a comment: medium, else small, else the
  /// original.
  String get displayUrl => mediumUrl ?? smallUrl ?? originalUrl;
}
