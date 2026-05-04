// The composer's state: draft, guest fields, sending and errors; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show TextSelection;

import '../auth/callbacks.dart';
import '../auth/guest_details.dart';
import '../data/client.dart';
import '../data/errors.dart';
import '../data/models.dart';
import '../editor/body_codec.dart';
import '../editor/composer_images.dart';
import '../editor/editor_controller.dart';
import '../editor/mention_picker.dart';
import '../editor/quill_codec.dart';
import '../rendering/comment_body.dart' show CommentTextDirection;
import '../strings/strings.dart';
import '../uploads/comment_uploads.dart';
import 'mentions.dart';
import 'sign_in_flow.dart';

/// The comment a reply answers.
@immutable
final class ComposerReplyTarget {
  const ComposerReplyTarget({
    required this.commentId,
    required this.authorName,
  });

  final String commentId;
  final String authorName;

  @override
  bool operator ==(Object other) =>
      other is ComposerReplyTarget &&
      other.commentId == commentId &&
      other.authorName == authorName;

  @override
  int get hashCode => Object.hash(commentId, authorName);
}

/// Why the last Post failed.
@immutable
final class ComposerError {
  const ComposerError(this.code, {this.serverCode, this.retryAfter});

  final ComntoErrorCode code;
  final String? serverCode;
  final Duration? retryAfter;
}

/// The guest fields a server error can point at.
const _nameField = 'author_name';
const _emailField = 'author_email';

class ComposerController extends ChangeNotifier {
  ComposerController({
    required this.client,
    required this.topic,
    this._settings,
    CommentTextDirection direction = CommentTextDirection.auto,
    this._replyTo,
    this.pageTitle,
    this.pageUrl,
    this.pageDescription,
    this.onCreated,
    this.editing,
    String? initialHtml,
    this.onTopicClosed,
    this.holdWhilePosting,
    this._hostDisabledTools = const {},
    this.allowImages = true,
  }) {
    editor = CommentEditorController(
      document: initialHtml == null ? null : codec.decode(initialHtml),
      direction: direction,
      disabledTools: disabledTools,
    );
    if (initialHtml != null) _original = body.html;
    images = ComposerImages(editor);
    uploads = CommentImageUploader(
      client: client,
      images: images,
      settingsOf: () => settings,
    );
    editor.addListener(_changed);
    images.addListener(_changed);
    uploads.addListener(_changed);
    client.currentUser.addListener(_changed);
    clientIdentity(client).addListener(_changed);
    guest.addListener(_changed);
  }

  final ComntoClient client;
  final String topic;
  final String? pageTitle;
  final String? pageUrl;
  final String? pageDescription;

  /// The created comment, before [submit] returns; the edited one when
  /// [editing].
  final ValueChanged<Comment>? onCreated;

  /// The id of the comment this draft edits (it starts with that comment's
  /// body); null for a new comment or a reply.
  final String? editing;

  /// The body the draft started with, when [editing].
  String? _original;

  /// The server says the topic is closed.
  final VoidCallback? onTopicClosed;

  /// Runs the post and [onCreated] together, for a list that must not reload
  /// in between (a sign-in during the post asks it to).
  final Future<Comment> Function(Future<Comment> Function() post)?
  holdWhilePosting;

  late final CommentEditorController editor;

  /// The images in the draft.
  late final ComposerImages images;

  /// Picks images and uploads them into [images].
  late final CommentImageUploader uploads;
  final codec = const QuillBodyCodec();

  SiteSettings? _settings;

  /// Given ones, else the client's last loaded ones, else the defaults.
  SiteSettings get settings =>
      _settings ?? client.siteSettings ?? const SiteSettings();
  set settings(SiteSettings value) {
    _settings = value;
    editor.configure(disabledTools: disabledTools);
    notifyListeners();
  }

  Set<EditorTool> _hostDisabledTools;

  /// Tools the host app turns off, on top of the site's. There is no way to
  /// turn on a tool the site has off: this only ever adds to [disabledTools].
  set hostDisabledTools(Set<EditorTool> value) {
    if (setEquals(value, _hostDisabledTools)) return;
    _hostDisabledTools = value;
    editor.configure(disabledTools: disabledTools);
    notifyListeners();
  }

  /// What the site's dashboard and the host app have turned off together.
  Set<EditorTool> get disabledTools => {
    ...settings.disabledEditorTools,
    ..._hostDisabledTools,
  };

  /// False when the host app turns images off. The site's own settings still
  /// decide when it is true.
  bool allowImages;

  /// Whether images may be added at all.
  bool get imagesOffered => allowImages && settings.imagesAllowed;

  ComposerReplyTarget? _replyTo;
  ComposerReplyTarget? get replyTo => _replyTo;
  set replyTo(ComposerReplyTarget? value) {
    if (value == _replyTo) return;
    _replyTo = value;
    notifyListeners();
  }

  EncodedBody? _body;

  /// The draft as it would be sent.
  EncodedBody get body => _body ??= codec.encode(editor.document);
  int get length => body.visibleLength;
  int get maxLength => settings.maxCommentLength;
  bool get overLimit => length > maxLength;

  /// Within the last tenth of the limit.
  bool get nearLimit => length * 10 >= maxLength * 9;

  /// The counter shows only past nine tenths of the limit.
  bool get showCounter => length * 10 > maxLength * 9;

  bool _sending = false;
  bool get sending => _sending;

  ComposerError? _error;
  ComposerError? get error => _error;

  /// The server's messages about the guest's name and e-mail, for the guest
  /// details sheet.
  String? nameError;
  String? emailError;

  /// How a guest is asked to sign in before posting (set by the composer
  /// widget). Null leaves it to the client's flow and the host's
  /// `onSignInRequired`.
  SignInPrompt? signInPrompt;

  /// A restored session has tokens before it knows its user.
  bool get signedIn =>
      client.currentUser.value != null || clientHasSession(client);

  /// Nobody is signed in and the site takes guest comments. Otherwise a
  /// guest's Post goes through the client's sign-in flow (the host's
  /// sign-in callback, then one retry).
  bool get guestMode =>
      editing == null && !signedIn && settings.guestCommentsAllowed;

  /// What a guest posts as, shared by every composer of the client and kept
  /// between app runs.
  GuestDetails get guest => clientGuestDetails(client);

  /// A guest who has not said what to post as yet: Post asks first.
  bool get needsGuestDetails => guestMode && guest.saved == null;

  /// No text, no image and no upload; a reply's own mention of its author,
  /// untouched, counts as nothing. An edit is blank while unchanged.
  bool get isBlank => _original != null
      ? body.html == _original
      : (body.isEmpty || body.html == _prefill) && images.count == 0;

  /// The body as [prefillMention] left it.
  String? _prefill;

  /// Who can be mentioned in this topic (shared by the topic's composers).
  late final MentionDirectory mentions = retainMentionDirectory(client, topic);

  /// Whether the site lets comments mention users.
  bool get mentionsOffered => settings.mentionsAllowed;

  /// Replaces the `@query` with a mention of [who], then a space, as picking
  /// from the web editor's list does.
  void insertMention(MentionQuery query, MentionCandidate who) {
    editor
      ..replaceText(
        query.at,
        query.end - query.at,
        mentionEmbedFor(who.label, id: who.id),
        TextSelection.collapsed(offset: query.at + 1),
      )
      ..replaceText(
        query.at + 1,
        0,
        ' ',
        TextSelection.collapsed(offset: query.at + 2),
      );
  }

  /// Types `@` at the caret (over a selection), after a space when the
  /// character before it is not whitespace or a line start, so that the picker
  /// opens as it does for a typed `@`.
  void startMention() {
    final selection = editor.selection;
    final start = selection.isValid
        ? selection.start
        : editor.document.length - 1;
    final length = selection.isValid ? selection.end - start : 0;
    final before = start == 0
        ? '\n'
        : editor.document.getPlainText(start - 1, 1);
    final text = before.trim().isEmpty ? '@' : ' @';
    editor.replaceText(
      start,
      length,
      text,
      TextSelection.collapsed(offset: start + text.length),
    );
  }

  /// Starts a reply with a mention of the author it answers and a space, as
  /// the web editor does: [id] null for a guest, who is mentioned by name
  /// only. Nothing when the site takes no mentions or there is no name.
  void prefillMention({required String label, String? id}) {
    if (!mentionsOffered || label.trim().isEmpty) return;
    editor
      ..replaceText(
        0,
        0,
        mentionEmbedFor(label, id: id),
        const TextSelection.collapsed(offset: 1),
      )
      ..replaceText(1, 0, ' ', const TextSelection.collapsed(offset: 2));
    _prefill = body.html;
  }

  /// Nothing written, by the web editor's rule: no text outside mentions
  /// (whitespace aside) and no image, uploads included. A reply holding only
  /// the mention it starts with is empty.
  bool get isEmpty => !body.hasContent && images.count == 0;

  bool get canPost => !_sending && !isEmpty && !overLimit && !images.blocksPost;

  /// Post takes taps: an empty comment's tap says why nothing is sent
  /// ([rejectIfEmpty]) instead of doing nothing.
  bool get canTapPost => !_sending && !overLimit && !images.blocksPost;

  /// When [isEmpty], shows "Please enter a comment" in place of sending,
  /// until something is written. True if it did.
  bool rejectIfEmpty() {
    if (!isEmpty) return false;
    _error = const ComposerError(ComntoErrorCode.commentEmpty);
    notifyListeners();
    return true;
  }

  /// Posts the draft. Returns the created comment, or null when it was not
  /// posted (see [error], [nameError], [emailError]). The draft is cleared
  /// only on success, so it survives a failed attempt and a sign-in.
  Future<Comment?> submit(ComntoStrings strings) async {
    if (_sending || images.blocksPost) return null;
    final body = this.body;
    nameError = null;
    emailError = null;
    _error = null;
    uploads.clearNotices();
    if (isEmpty) {
      _error = const ComposerError(ComntoErrorCode.commentEmpty);
    } else if (overLimit) {
      _error = const ComposerError(ComntoErrorCode.commentTooLong);
    } else if (body.imageCount > settings.maxImagesPerComment) {
      _error = const ComposerError(ComntoErrorCode.tooManyImages);
    }
    final identity = guestMode ? guest.saved : null;
    final named = identity != null && !identity.anonymous;
    final name = identity?.name.trim() ?? '';
    final email = identity?.email.trim() ?? '';
    if (_error != null) {
      notifyListeners();
      return null;
    }

    _sending = true;
    notifyListeners();
    var promptShown = true;
    try {
      Future<Comment> post() async {
        final comment = await runWithSignIn(
          client: client,
          action: CommentsAuthAction.comment,
          prompt: signInPrompt,
          onNotShown: () => promptShown = false,
          body: () => switch (editing) {
            final id? => client.editComment(id, body.html),
            null => client.createComment(
              topic,
              body.html,
              parentId: _replyTo?.commentId,
              guestName: named && name.isNotEmpty ? name : null,
              guestEmail: named && email.isNotEmpty ? email : null,
              pageTitle: pageTitle,
              pageUrl: pageUrl,
              pageDescription: pageDescription,
            ),
          },
        );
        onCreated?.call(comment);
        return comment;
      }

      final hold = holdWhilePosting;
      final comment = await (hold == null ? post() : hold(post));
      // The composer may have closed while it was posting.
      if (!_disposed) editor.clear();
      return comment;
    } on ComntoException catch (e) {
      if (e.code == ComntoErrorCode.cancelled) return null;
      if (e.code == ComntoErrorCode.topicClosed) onTopicClosed?.call();
      // The sign-in prompt has already told the user.
      if (e.code == ComntoErrorCode.signInRequired &&
          signInPrompt != null &&
          promptShown) {
        return null;
      }
      nameError = e.fieldErrors[_nameField]?.join(' ');
      emailError = e.fieldErrors[_emailField]?.join(' ');
      _error = ComposerError(
        e.code,
        serverCode: e.serverCode,
        retryAfter: e.retryAfter,
      );
      if (kDebugMode && e.code == ComntoErrorCode.configuration) {
        debugPrint('Comnto: the comment was refused ($e).');
      }
      return null;
    } on Object catch (e) {
      // For example no trusted domain known yet (a StateError).
      if (kDebugMode) debugPrint('Comnto: the comment was not posted ($e).');
      _error = const ComposerError(ComntoErrorCode.unknown);
      return null;
    } finally {
      _sending = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// The message for [error], in [strings]; null for none. Server text is
  /// never shown here (only under the guest fields).
  String? errorText(ComntoStrings strings) {
    final e = _error;
    if (e == null) return null;
    return switch (e.code) {
      ComntoErrorCode.rateLimited => strings.errorRateLimited(e.retryAfter),
      ComntoErrorCode.commentTooLong =>
        e.serverCode == 'comment_markup_too_large'
            ? strings.errorMarkupTooLarge
            : strings.errorTooLong(maxLength),
      ComntoErrorCode.commentEmpty => strings.errorEmpty,
      ComntoErrorCode.duplicateComment => strings.errorDuplicate,
      ComntoErrorCode.topicClosed => strings.errorTopicClosed,
      ComntoErrorCode.banned => strings.errorBanned,
      ComntoErrorCode.invalidContent => switch (e.serverCode) {
        'link_too_long' => strings.errorLinkTooLong,
        'too_many_links' => strings.errorTooManyLinks,
        'mentions_disabled' || 'too_many_mentions' =>
          strings.errorTooManyMentions(settings.maxMentionsPerComment),
        _ => strings.errorInvalidContent,
      },
      ComntoErrorCode.imagesNotAllowed => strings.errorImagesNotAllowed,
      ComntoErrorCode.tooManyImages => strings.errorTooManyImages(
        settings.maxImagesPerComment,
      ),
      ComntoErrorCode.signInRequired => strings.errorSignIn,
      ComntoErrorCode.accountNotAvailable => strings.errorAccountNotAvailable,
      ComntoErrorCode.notFound when _replyTo != null => strings.errorReplyGone,
      ComntoErrorCode.siteUsageExceeded => strings.errorUnavailable,
      ComntoErrorCode.network => strings.errorNetwork,
      ComntoErrorCode.validationFailed =>
        nameError != null || emailError != null
            ? strings.errorFields
            : strings.errorInvalidContent,
      _ => strings.errorGeneric,
    };
  }

  /// What to say about the images, besides [errorText]; null for nothing.
  String? imagesNote(ComntoStrings strings) {
    if (uploads.limitReached) {
      return strings.uploadLimitReached(settings.maxImagesPerComment);
    }
    if (uploads.pickFailed) return strings.uploadPickFailed;
    final failed = uploads.firstFailed;
    if (failed != null) {
      final error = failed.error;
      return switch (error?.code) {
        ComntoErrorCode.imageTooLarge => strings.uploadTooLarge(
          settings.maxImageBytes,
        ),
        ComntoErrorCode.unsupportedImage => strings.uploadUnsupported,
        ComntoErrorCode.imagesNotAllowed => strings.errorImagesNotAllowed,
        ComntoErrorCode.rateLimited => strings.errorRateLimited(
          error?.retryAfter,
        ),
        ComntoErrorCode.siteUsageExceeded => strings.errorUnavailable,
        ComntoErrorCode.network => strings.errorNetwork,
        _ => strings.uploadFailed,
      };
    }
    return images.blocksPost ? strings.uploadPending : null;
  }

  /// Whether [imagesNote] is bad news rather than a note.
  bool get imagesNoteIsError =>
      uploads.limitReached || uploads.pickFailed || images.hasFailed;

  /// Throws the draft away: the text and any image. A guest's details stay
  /// for the next comment, as they do after posting.
  void discard() {
    editor.clear();
    uploads.clearNotices();
    nameError = null;
    emailError = null;
    _error = null;
    _body = null;
    notifyListeners();
  }

  void _changed() {
    _body = null;
    if (_error?.code == ComntoErrorCode.commentEmpty && !isEmpty) _error = null;
    notifyListeners();
  }

  bool _disposed = false;
  bool get isDisposed => _disposed;

  @override
  void dispose() {
    _disposed = true;
    releaseMentionDirectory(client, topic, mentions);
    client.currentUser.removeListener(_changed);
    clientIdentity(client).removeListener(_changed);
    guest.removeListener(_changed);
    uploads.dispose();
    images.dispose();
    editor.dispose();
    super.dispose();
  }
}
