// The package's own strings; internal, not exported.
//
// The texts live in lib/src/strings/locales/ (generated). Keys are the web
// widget's.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../auth/callbacks.dart';
import '../data/models.dart';
import 'locales/bundled.dart';
import 'plurals.dart';

/// The most links and images one comment may hold together (the server's
/// limit, the same on every site).
const maxLinksAndImages = 50;

/// The host's strings never replace this one.
const _lockedKeys = {'footer.poweredBy'};

class ComntoStrings {
  ComntoStrings._(this._tags, this._source, this._overrides);

  /// Strings for a locale tag (`ar`, `en`, `pt-BR`, `zh_TW`, `zh-Hant-HK` …)
  /// with [overrides] on top (see [ComntoStrings.forLocale]).
  factory ComntoStrings.forLanguage(
    String? tag, {
    Map<String, Map<String, String>> overrides = const {},
  }) {
    final parts = (tag ?? '').split(RegExp('[-_]'));
    String? script;
    String? region;
    for (final part in parts.skip(1)) {
      if (part.length == 4) script ??= part;
      if (part.length == 2 || part.length == 3) region ??= part;
    }
    return ComntoStrings._fromParts(parts.first, script, region, overrides);
  }

  /// Strings for [locale], with [overrides] on top.
  ///
  /// Each key is looked up in turn under the locale's language and region
  /// (`pt-BR`), its language (`pt`), then English; at each step the host's
  /// [overrides] (locale code → key → text) come before the bundled texts.
  /// Chinese written in traditional characters (script `Hant`, or Taiwan,
  /// Hong Kong, Macau) reads `zh-TW` before `zh`.
  factory ComntoStrings.forLocale(
    Locale? locale, {
    Map<String, Map<String, String>> overrides = const {},
  }) => ComntoStrings._fromParts(
    locale?.languageCode ?? '',
    locale?.scriptCode,
    locale?.countryCode,
    overrides,
  );

  /// Strings for the ambient locale.
  factory ComntoStrings.of(
    BuildContext context, {
    Map<String, Map<String, String>> overrides = const {},
  }) => ComntoStrings.forLocale(
    Localizations.maybeLocaleOf(context),
    overrides: overrides,
  );

  factory ComntoStrings._fromParts(
    String language,
    String? script,
    String? region,
    Map<String, Map<String, String>> overrides,
  ) {
    final lang = language.toLowerCase();
    final tags = <String>[
      if (region != null && region.isNotEmpty) '$lang-${region.toLowerCase()}',
      if (script != null && script.isNotEmpty) '$lang-${script.toLowerCase()}',
      if (lang == 'zh' &&
          (script?.toLowerCase() == 'hant' ||
              const {'tw', 'hk', 'mo'}.contains(region?.toLowerCase())))
        'zh-tw',
      if (lang.isNotEmpty) lang,
      'en',
    ];
    assert(_checkOverrides(overrides));
    return ComntoStrings._(
      [
        for (final (i, tag) in tags.indexed)
          if (tags.indexOf(tag) == i) tag,
      ],
      overrides,
      {
        for (final MapEntry(:key, :value) in overrides.entries)
          key.replaceAll('_', '-').toLowerCase(): {
            for (final entry in value.entries)
              if (!_lockedKeys.contains(entry.key)) entry.key: entry.value,
          },
      },
    );
  }

  static bool _checkOverrides(Map<String, Map<String, String>> overrides) {
    final english = bundledStrings['en']!;
    for (final MapEntry(key: locale, value: strings) in overrides.entries) {
      for (final key in strings.keys) {
        if (!english.containsKey(key)) {
          throw AssertionError(
            'Unknown Comnto string key "$key" (in "$locale"). The keys are '
            "the web widget's, such as actions.reply.",
          );
        }
        if (_lockedKeys.contains(key)) {
          throw AssertionError('The Comnto string "$key" cannot be replaced.');
        }
      }
    }
    return true;
  }

  /// Lower-case locale codes to look in, most specific first, English last.
  final List<String> _tags;
  final Map<String, Map<String, String>> _source;
  final Map<String, Map<String, String>> _overrides;

  @override
  bool operator ==(Object other) =>
      other is ComntoStrings &&
      listEquals(other._tags, _tags) &&
      identical(other._source, _source);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(_tags), identityHashCode(_source));

  /// The text for [key] and the language it was found in.
  (String, String) _find(String key) {
    for (final tag in _tags) {
      final text = _overrides[tag]?[key] ?? bundledStrings[tag]?[key];
      if (text != null) return (text, tag.split('-').first);
    }
    throw ArgumentError.value(key, 'key', 'not a Comnto string');
  }

  String _t(String key, [Map<String, Object> params = const {}]) =>
      _fill(_find(key).$1, params);

  /// The form of a plural string for [n]; [n] is also `{count}` (or what
  /// [name] says) in the text.
  String _plural(
    String key,
    int n, {
    String name = 'count',
    Map<String, Object> params = const {},
  }) {
    final (text, language) = _find(key);
    return _fill(pluralForm(text, language, n), {...params, name: n});
  }

  static String _fill(String text, Map<String, Object> params) {
    if (params.isEmpty) return text;
    return text.replaceAllMapped(
      RegExp(r'\{(\w+)\}'),
      (m) => params[m[1]]?.toString() ?? m[0]!,
    );
  }

  /// At most 60 characters of a link, for a message that names it.
  static String _linkForMessage(String link) =>
      link.length > 60 ? '${link.substring(0, 59)}…' : link;

  static int _seconds(Duration wait) => wait.inSeconds < 1 ? 1 : wait.inSeconds;

  String get spoilerHidden => _t('comment.spoilerHidden');
  String get image => _t('comment.image');
  String get imageFailed => _t('comment.imageFailed');
  String get close => _t('actions.close');
  String get viewerPrevious => _t('viewer.previous');
  String get viewerNext => _t('viewer.next');
  String get share => _t('actions.share');
  String get viewerDownload => _t('viewer.download');
  String get viewerShareFailed => _t('viewer.shareFailed');
  String get viewerDownloadFailed => _t('viewer.downloadFailed');
  String viewerPosition(int index, int count) =>
      _t('viewer.position', {'index': index, 'count': count});

  String get toolbar => _t('editor.toolbar');
  String get toolBold => _t('editor.tools.bold');
  String get toolItalic => _t('editor.tools.italic');
  String get toolUnderline => _t('editor.tools.underline');
  String get toolStrike => _t('editor.tools.strike');
  String get toolSpoiler => _t('editor.tools.spoiler');
  String get toolCode => _t('editor.tools.code');
  String get toolCodeBlock => _t('editor.tools.codeBlock');
  String get toolLink => _t('editor.tools.link');
  String get toolImage => _t('editor.tools.image');
  String get toolMention => _t('editor.tools.mention');

  String get linkAdd => _t('editor.link.add');
  String get linkEdit => _t('editor.link.edit');
  String get linkUrl => _t('input.url');
  String get linkText => _t('input.title');
  String get linkTextHint => _t('editor.link.textHint');
  String get save => _t('actions.save');
  String get remove => _t('actions.remove');
  String get cancel => _t('actions.cancel');

  /// [link] is what was typed.
  String linkInvalid(String link) =>
      _t('editor.invalidLink', {'link': _linkForMessage(link)});
  String linkTooLong(String link, int max) =>
      _t('editor.linkTooLong', {'link': _linkForMessage(link), 'max': max});

  String get composerPlaceholder => _t('editor.placeholder');
  String get composerReplyPlaceholder => _t('editor.replyPlaceholder');
  String get composerPost => _t('actions.postComment');
  String get reply => _t('actions.reply');
  String get composerSending => _t('editor.posting');
  String composerReplyingTo(String name) =>
      _t('editor.replyingTo', {'name': name});
  String get composerReplyAsComment => _t('editor.replyAsComment');
  String get composerEditing => _t('editor.editing');
  String composerCommentingAs(String name) =>
      _t('editor.commentingAs', {'name': name});
  String composerCounter(int count, int max) =>
      _t('editor.counter', {'count': count, 'max': max});
  String composerCounterLabel(int count, int max) =>
      _t('editor.counterLabel', {'count': count, 'max': max});
  String get guestName => _t('guest.name');
  String get guestEmail => _t('guest.email');
  String get guestNameRequired => _t('guest.nameRequired');
  String get guestAnonymous => _t('guest.postAnonymously');
  String get guestTitle => _t('guest.title');
  String get invalidEmail => _t('profile.invalidEmail');
  String guestPostingAs(String name) => _t('guest.postingAs', {'name': name});

  /// Short, beside Post: "As {name}".
  String guestPostingAsShort(String name) =>
      _t('guest.postingAsShort', {'name': name});
  String get guestChange => _t('actions.change');
  String get uploadPending => _t('editor.uploadPending');
  String get uploadFailed => _t('editor.uploadFailed');
  String get uploadRemove => _t('editor.removeImage');
  String get uploadRetry => _t('editor.retryUpload');
  String get uploadUnsupported => _t('editor.unsupportedImage');
  String get uploadPickFailed => _t('editor.pickImagesFailed');
  String uploadProgress(int percent) =>
      _t('editor.uploadProgress', {'percent': percent});
  String uploadLimitReached(int max) =>
      _t('editor.imagesLimitReached', {'max': max});

  /// [maxBytes] in whole megabytes when it is a round number, as in "2".
  String uploadTooLarge(int maxBytes) {
    final mb = maxBytes / (1024 * 1024);
    return _t('editor.imageTooLarge', {
      'max': mb == mb.roundToDouble() ? '${mb.round()}' : mb.toStringAsFixed(1),
    });
  }

  String errorRateLimited(Duration? wait) => wait == null
      ? _t('errors.commentThrottledSoon')
      : _t('errors.commentThrottled', {'seconds': _seconds(wait)});
  String errorTooLong(int max) => _t('editor.tooLong', {'max': max});
  String get errorMarkupTooLarge => _t('errors.commentMarkupTooLarge');
  String get errorEmpty => _t('editor.empty');
  String get errorDuplicate => _t('errors.duplicateComment');
  String get errorTopicClosed => _t('errors.topicClosed');
  String get errorBanned => _t('errors.banned');
  String get errorInvalidContent => _t('errors.invalidContent');
  String get errorTooManyLinks =>
      _t('editor.tooManyLinks', {'max': maxLinksAndImages});
  String get errorLinkTooLong => _t('errors.linkTooLong');
  String errorTooManyMentions(int max) =>
      _t('editor.tooManyMentions', {'max': max});
  String get errorImagesNotAllowed => _t('errors.imagesNotAllowed');
  String errorTooManyImages(int max) =>
      _t('editor.tooManyImages', {'max': max});
  String get errorSignIn => _t('editor.loginRequired');
  String get errorAccountNotAvailable => _t('errors.accountNotAvailable');
  String get errorReplyGone => _t('errors.replyGone');
  String get errorUnavailable => _t('errors.siteUsageExceeded');
  String get errorNetwork => _t('errors.network');
  String get errorFields => _t('errors.checkFields');
  String get errorGeneric => _t('errors.http.generic');

  // Comment list.
  /// "Comments", the list header and the teaser title.
  String get commentsTitle => _t('heading.title');

  /// "128 comments", on a profile.
  String commentsCount(int n) => _plural('userProfile.commentsCount', n);

  /// "12 comments" beside a page, in a topic summary.
  String summaryCount(int n) => _plural('summary.commentsCount', n);
  String get summaryViewAll => _t('summary.viewAll');

  /// "3 new comments", the button over the list when comments arrive live.
  String newComments(int n) => _plural('live.newComments', n);

  String get sortLabel => _t('sorting.label');
  String get sortSheetTitle => _t('sorting.title');
  String get sortPopular => _t('sorting.popular');
  String get sortLatest => _t('sorting.latest');
  String get sortOldest => _t('sorting.oldest');
  String repliesView(int n) => _plural('replies.view', n);
  String repliesMore(int n) => _plural('replies.viewMore', n);
  String get repliesMoreUnknown => _t('replies.viewMoreUnknown');

  /// With a remote, the title over an opened comment and its replies.
  String get repliesTitle => _t('replies.title');

  /// With a remote, the title over an opened reply: whom it answers.
  String repliesReplyTo(String name) => _t('replies.replyTo', {'name': name});
  String get repliesHide => _t('replies.hide');
  String get repliesFailed => _t('replies.loadFailed');
  String get replyingTo => _t('replies.replyingTo');
  String get actionLike => _t('actions.like');
  String get actionDislike => _t('actions.dislike');
  String get actionMore => _t('actions.more');
  String get commentActionsTitle => _t('actions.title');
  String get report => _t('actions.report');
  String get edit => _t('actions.edit');
  String get delete => _t('actions.delete');
  String get confirmSure => _t('confirm.areYouSure');
  String get actionLinkCopied => _t('actions.copied');
  String get actionCopyText => _t('actions.copyText');
  String get actionTextCopied => _t('actions.textCopied');

  /// Stands for a spoiler in copied text.
  String get copiedSpoiler => _t('actions.copiedSpoiler');
  String actionAuthorProfile(String name) =>
      _t('userProfile.ofAuthor', {'name': name});
  String get commentDeleted => _t('comment.deleted');
  String get commentPending => _t('comment.pending');
  String get commentAnonymous => _t('comment.anonymous');
  String get commentModerator => _t('comment.moderator');
  String get commentEdited => _t('comment.edited');
  String get commentPinned => _t('tooltip.pinned');
  String get listEmptyTitle => _t('noComments.title');
  String get listEmptyText => _t('noComments.subtitle');
  String get listEmptyAction => _t('noComments.action');
  String get listErrorTitle => _t('errors.loadCommentsFailed');
  String get listErrorNetwork => _t('errors.networkHint');
  String get retry => _t('actions.retry');
  String get listMoreFailed => _t('errors.loadMoreFailed');
  String get policyShowMore => _t('actions.showMore');

  /// "Powered by Comnto": the brand follows the text, as on the web.
  String get footerPoweredBy => '${_t('footer.poweredBy')} Comnto';
  String get footerPrivacy => _t('footer.privacy');

  /// After a vote, a sign-in or an account change was refused for going too
  /// fast.
  String actionRateLimited(Duration? wait) => wait == null
      ? _t('errors.retrySoon')
      : _t('errors.retryAfter', {'seconds': _seconds(wait)});
  String reportRateLimited(Duration? wait) => wait == null
      ? _t('errors.retrySoon')
      : _t('errors.reportThrottled', {'seconds': _seconds(wait)});
  String get reportTitle => _t('report.reasonTitle');
  String reportReason(ReportReason reason) =>
      _t('report.reasons.${_reasonKey(reason)}.label');
  String reportReasonText(ReportReason reason) =>
      _t('report.reasons.${_reasonKey(reason)}.desc');

  static String _reasonKey(ReportReason reason) => switch (reason) {
    ReportReason.misinformation => 'misinfo',
    ReportReason.offTopic => 'offtopic',
    ReportReason.selfHarm => 'selfharm',
    ReportReason.childExploitation => 'cse',
    _ => reason.name,
  };
  String get reportDetails => _t('report.describePlaceholder');
  String get reportDetailsRequired => _t('report.detailsRequired');
  String get reportDetailsTooLong => _t('report.detailsTooLong');
  String get reportChooseReason => _t('report.chooseReason');
  String get reportThanks => _t('report.thanks');
  String get reportForbidden => _t('report.forbidden');

  // Who voted on a comment.
  String get votesTitle => _t('reactions.title');
  String get votesUp => _t('reactions.upvotes');
  String get votesDown => _t('reactions.downvotes');
  String get votesEmpty => _t('reactions.empty');
  String get votesErrorTitle => _t('reactions.loadFailed');
  String get votesMoreFailed => _t('reactions.loadMoreFailed');

  // The signed-in user.
  String get accountTitle => _t('heading.account');
  String accountLabel(String name) =>
      _t('heading.accountLabel', {'name': name});
  String get accountSignOut => _t('auth.logout');
  String get accountSettings => _t('heading.profileEdit');
  String get profileTitle => _t('heading.profile');
  String get profileView => _t('heading.viewProfile');
  String profileOpen(String name) => _t('userProfile.open', {'name': name});
  String get profileRecentComments => _t('userProfile.recentComments');
  String get profileEmpty => _t('userProfile.empty');
  String get profileGone => _t('userProfile.gone');
  String get profileViewComment => _t('userProfile.viewComment');
  String get profileDeletedComment => _t('userProfile.deletedComment');
  String get profileErrorTitle => _t('userProfile.loadFailed');
  String get accountChangeAvatar => _t('profile.changeAvatar');
  String get accountUploading => _t('profile.uploading');
  String get accountDeleteAvatar => _t('profile.deleteAvatar');
  String get accountDeletingAvatar => _t('profile.deletingAvatar');
  String get accountAvatarUnsupported => _t('profile.avatarUnsupported');
  String accountAvatarTooLarge(String megabytes) =>
      _t('profile.avatarTooLarge', {'mb': megabytes});
  String get accountAvatarFailed => _t('profile.avatarFailed');
  String get accountNamePlaceholder => _t('auth.namePlaceholder');
  String get accountUsername => _t('profile.username');
  String get accountUsernamePlaceholder => _t('profile.usernamePlaceholder');
  String get accountUsernameInvalid => _t('profile.usernameInvalid');
  String get accountUsernameTooShort => _t('profile.usernameTooShort');
  String get accountUsernameTaken => _t('profile.usernameTaken');
  String get accountUsernameAvailable => _t('profile.usernameAvailable');
  String get accountUsernameChecking => _t('profile.usernameChecking');
  String get accountUsernameCheckFailed => _t('profile.usernameCheckFailed');
  String get accountPasswordSection => _t('profile.passwordSection');
  String get accountNewPassword => _t('profile.newPassword');
  String get accountNewPasswordConfirm => _t('profile.newPasswordConfirm');
  String get accountCurrentPassword => _t('profile.currentPassword');
  String get accountCurrentPasswordHint => _t('profile.currentPasswordHint');
  String get accountCurrentPasswordRequired =>
      _t('profile.currentPasswordRequired');
  String get accountCurrentPasswordIncorrect =>
      _t('profile.currentPasswordIncorrect');
  String get accountNameTooShort => _t('profile.nameTooShort');
  String get accountEmailTaken => _t('profile.emailTaken');
  String get accountPasswordTooShort => _t('profile.passwordTooShort');
  String get accountPasswordMismatch => _t('profile.passwordMismatch');
  String get accountSave => _t('profile.save');
  String get accountUpdated => _t('profile.updated');
  String get accountFailed => _t('profile.failed');

  // Sign-in.
  /// The sign-in sheet's title and the header's "Sign in" button.
  String get signInTitle => _t('heading.login');
  String get signUpTitle => _t('heading.register');
  String get signInButton => _t('auth.loginSubmit');
  String get signUpButton => _t('auth.registerSubmit');
  String get signInName => _t('auth.name');
  String get signInEmail => _t('auth.email');
  String get signInPassword => _t('auth.password');
  String get signInForgot => _t('auth.forgotPassword');
  String get signInGoogle => _t('auth.continueWithGoogle');
  String get signInToSignUp => _t('auth.toSignUp');
  String get signInToSignIn => _t('auth.toSignIn');
  String get signInWrongPassword => _t('auth.invalidCredentials');
  String get signInEmailTaken => _t('auth.emailTaken');
  String get signInFailed => _t('auth.loginFailed');

  /// Why the sign-in sheet opened; null for the "Sign in" button.
  String? signInReason(CommentsAuthAction action) => switch (action) {
    CommentsAuthAction.like => _t('auth.reasons.like'),
    CommentsAuthAction.dislike => _t('auth.reasons.dislike'),
    CommentsAuthAction.reply => _t('auth.reasons.reply'),
    CommentsAuthAction.report => _t('auth.reasons.report'),
    CommentsAuthAction.comment => _t('editor.loginRequired'),
    CommentsAuthAction.signInButton => null,
  };

  /// An action needs an account and this site's sign-in belongs to the host
  /// app, which offers none here.
  String get signInNeeded => _t('errors.http.401');

  /// Relative times. Numbers use Western digits in every language.
  String get timeNow => _t('time.lessThanMinute');
  String timeMinutes(int n) => _plural('time.minutesAgo', n, name: 'n');
  String timeHours(int n) => _plural('time.hoursAgo', n, name: 'n');
  String get timeYesterday => _t('time.yesterday');
  String timeDays(int n) => _plural('time.daysAgo', n, name: 'n');
  String timeWeeks(int n) => _plural('time.weeksAgo', n, name: 'n');
  String timeMonths(int n) => _plural('time.monthsAgo', n, name: 'n');
  String timeYears(int n) => _plural('time.yearsAgo', n, name: 'n');
}
