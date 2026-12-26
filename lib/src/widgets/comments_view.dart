// The ready-made comment list. `ComntoComments` and `SliverComntoComments`
// are exported; the types of some of their parameters are internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../auth/callbacks.dart';
import '../data/client.dart';
import '../data/models.dart';
import '../rendering/comment_body.dart';
import '../rendering/image_viewer.dart';
import '../rendering/link_opener.dart';
import '../state/comments_controller.dart';
import '../strings/strings.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import 'comment_thread.dart';
import 'comment_tile.dart' show authorName;
import 'comments_scope.dart';
import 'comments_style.dart';
import 'list_composer.dart';
import 'list_parts.dart';
import 'new_comments_button.dart';
import 'remote_comments.dart';
import 'sign_in.dart';
import 'site_policy.dart';

/// Where [ComntoComments] puts the composer for new comments
/// ([ComntoComments.composerPosition]; [above] by default).
///
/// For [ComntoComments] only. [SliverComntoComments] lives inside the host's
/// scroll view, where nothing can be pinned under it: it has the composer
/// above the list or none ([SliverComntoComments.showComposer]).
enum CommentsComposerPosition {
  /// Above the list, under the header, collapsed until tapped.
  above,

  /// Pinned under the list, above the keyboard. For a bottom sheet or a full
  /// page of comments. Tapping it opens it in place, on every platform, never
  /// in a sheet of its own; replies are written there too ("Replying to …"
  /// above the field). A new comment posted from it scrolls the list to where
  /// the comment appears; the composer then closes and the keyboard goes.
  ///
  /// It rises with the keyboard by itself (it pads by
  /// `MediaQuery.viewInsets.bottom`): the host must not add the keyboard's
  /// height around it, or it is counted twice. A `Scaffold` that resizes for
  /// the keyboard is fine, as the inset it consumes is gone below it.
  bottom,
}

/// How the pinned composer ([CommentsComposerPosition.bottom]) opens when
/// tapped ([ComntoComments.pinnedComposerOpens]).
enum PinnedComposerOpens {
  /// In place, inside the pinned bar, which grows into the composer.
  inPlace,

  /// In the composer sheet over the comments, on every screen; replies open
  /// there too. The pinned bar stays as it is under the list.
  sheet,
}

/// A topic's comments in a scroll view of their own: header with count and
/// sort, the threads, infinite scroll, loading/empty/error states.
///
/// Pass [scrollController] to drive or follow the scrolling. To place the
/// comments inside another scroll view, use [SliverComntoComments].
class ComntoComments extends StatefulWidget {
  const ComntoComments({
    super.key,
    required this.client,
    required this.topic,
    this.controller,
    this.scrollController,
    this.direction = CommentTextDirection.auto,
    this.style,
    this.darkStyle,
    this.strings = const {},
    this.top,
    this.bottom,
    this.composerPosition = CommentsComposerPosition.above,
    this.pinnedComposerOpens = PinnedComposerOpens.inPlace,
    this.showFooter = true,
    this.disabledEditorTools = const {},
    this.allowImages = true,
    this.readOnly = false,
    this.replyComposerBuilder,
    this.onOpenLink,
    this.onOpenImage,
    this.onSignInRequested,
    this.showSignInButton,
    this.accountButton = CommentsAccountButton.avatarAndName,
    this.onOpenComment,
    this.initialCommentId,
    this.topicUrl,
    this.topicTitle,
    this.topicDescription,
    this.now,
  });

  final ComntoClient client;
  final String topic;
  final CommentsController? controller;
  final ScrollController? scrollController;

  /// The direction of the comments' text; see [CommentTextDirection].
  final CommentTextDirection direction;

  /// The look of the comments in a light theme, and in a dark one when
  /// [darkStyle] is null. Null: [CommentsStyle.light] or [CommentsStyle.dark]
  /// by the brightness of the ambient [Theme].
  final CommentsStyle? style;

  /// The look of the comments when the ambient [Theme] is dark.
  final CommentsStyle? darkStyle;

  /// Texts that replace the package's own, by locale and then by key; also
  /// how to add a language the package does not ship.
  ///
  /// Locales are language codes, with a region where needed (`en`, `ar`,
  /// `pt-BR`, `zh-TW`; `_` works too). Keys are the Comnto web widget's
  /// (`actions.reply`, `editor.placeholder`, `replies.view` …); the bundled
  /// English texts list them all. For each key the comments look, in turn,
  /// under the app locale's language and region, its language, then
  /// English, and at each step a text given here comes before the bundled
  /// one. So a locale the package does not ship shows English for every key
  /// it leaves out.
  ///
  /// `{name}`-style placeholders work as in the bundled text. A text with
  /// plural forms lists them separated by `" | "`, in CLDR order for the
  /// language (English: one | other; Polish: one | few | many |
  /// other); one form serves every number.
  ///
  /// An unknown key fails an assertion in debug builds and is ignored in
  /// release builds. `footer.poweredBy` cannot be replaced.
  ///
  /// ```dart
  /// ComntoComments(
  ///   client: client,
  ///   topic: 'post-42',
  ///   strings: const {
  ///     'en': {'editor.placeholder': 'Share your take…'},
  ///     'fr': {'editor.placeholder': 'Donnez votre avis…'},
  ///     // A language the package does not ship.
  ///     'fi': {
  ///       'actions.reply': 'Vastaa',
  ///       'replies.view': 'Näytä {count} vastaus | Näytä {count} vastausta',
  ///     },
  ///   },
  /// )
  /// ```
  ///
  /// Pass a constant or a map kept between builds: a new map on every build
  /// rebuilds every comment.
  final Map<String, Map<String, String>> strings;

  /// Shown between the header and the list, under the composer when it sits
  /// there.
  final Widget? top;

  /// Pinned under the scroll view, above the composer when it sits there.
  final Widget? bottom;

  /// Where the composer for new comments goes: above the list (the default),
  /// collapsed until tapped, or pinned under it, above the keyboard. Above
  /// the list, a reply's composer opens under the comment it answers (in a
  /// sheet on touch screens); pinned, replies open in the pinned composer.
  final CommentsComposerPosition composerPosition;

  /// How the pinned composer opens: in place (the default) or in a sheet.
  /// Only with [CommentsComposerPosition.bottom].
  final PinnedComposerOpens pinnedComposerOpens;

  /// False leaves out the footer ("Powered by Comnto" and the privacy link)
  /// in this widget only, when the site's plan allows hiding the branding.
  /// Without that plan it is ignored and the footer shows. True leaves it to
  /// the site's dashboard, which can hide it everywhere.
  final bool showFooter;

  /// Editor tools to hide in the composer, on top of those the site's dashboard
  /// turned off. This can only take tools away: a tool the dashboard turned off
  /// stays off whatever is passed here, and the server enforces that anyway.
  final Set<EditorTool> disabledEditorTools;

  /// False hides the composer's image button. True leaves it to the site's
  /// settings, which also decide how many images a comment can hold.
  final bool allowImages;

  /// True leaves out every way to write: the composer, Reply, Edit and the
  /// empty list's "Add a comment". Voting, reporting and deleting stay. For a
  /// screen where typing makes no sense (a TV) or a page that is only read.
  final bool readOnly;
  final ReplyComposerBuilder? replyComposerBuilder;
  final CommentLinkHandler? onOpenLink;
  final CommentImageHandler? onOpenImage;

  /// The host's sign-in, for a site that accepts only its own accounts
  /// (SSO only).
  ///
  /// Every action that needs a signed-in user (like, dislike, reply,
  /// report, posting, the "Sign in" button) asks the same way, by the
  /// site's sign-in setting:
  /// - SSO off, or SSO alongside Comnto sign-in: the package's sign-in
  ///   sheet (email and password, Google on Android and iOS), with a line
  ///   saying why. This callback is not used.
  /// - SSO only, with this callback: the comments show a "Sign in" button,
  ///   and it and every such action call it with what the user was doing.
  ///   Open your own sign-in, then hand over the SSO token as usual
  ///   (`ssoToken`, `ComntoClient.signInWithSso`); an action is retried once
  ///   if the returned future completes after that.
  /// - SSO only, without it: no "Sign in" button, and those actions show a
  ///   short "You need to sign in to do this" message.
  ///
  /// When the host app's user is already signed in, the SSO exchange runs
  /// first and nothing is shown. `ComntoClient.onSignInRequired` is not
  /// called for these actions.
  final CommentsSignInRequestedCallback? onSignInRequested;

  /// The "Sign in" button shown to guests in the header.
  ///
  /// Null (the default) follows the site: shown when the site offers Comnto
  /// sign-in, or is SSO only and the host gave [onSignInRequested]. True always
  /// shows it, once the site's settings are known (without them it cannot tell
  /// how to ask). False always hides it.
  ///
  /// Only the button changes: an action that needs an account (like, reply,
  /// report and so on) still asks the user to sign in. Once signed in the
  /// header shows the user instead, whatever this says; see
  /// [accountButton].
  final bool? showSignInButton;

  /// What the header shows for the signed-in user: their avatar and name (the
  /// default), their avatar alone, or nothing.
  ///
  /// For a Comnto account it opens a menu with their profile (where the site
  /// has profiles), account settings and "Sign out"; an SSO user manages their
  /// account and signs out in the host app, so theirs opens their profile
  /// directly. [CommentsAccountButton.hidden] leaves the user signed in; the
  /// host can then offer the same from its own UI with
  /// `showComntoAccountMenu` or `showComntoProfile`.
  final CommentsAccountButton accountButton;

  /// See [CommentsOpenCommentCallback].
  final CommentsOpenCommentCallback? onOpenComment;

  /// A comment to open the list on, such as the one tapped in a
  /// `ComntoTopicTeaser` (`CommentPreview.id`) or passed to [onOpenComment].
  ///
  /// The first page then starts with it; for a reply, with its top-level
  /// comment and the replies down to it, opened. It is scrolled into view if
  /// needed, and not marked. A comment that was deleted or
  /// that the reader may not see opens the list as usual. Read when the
  /// widget makes its controller: changing it later, or a new sort, does not
  /// bring it back. A host that passes its own `controller` gives it there
  /// instead.
  final String? initialCommentId;

  /// The address of the page the comments belong to, on one of the site's
  /// trusted domains. Enables "Share" in the comment menu, with a link to the
  /// comment at this address; without it there is no "Share". Sent like
  /// [topicTitle] and [topicDescription], and with the first page of comments.
  final String? topicUrl;

  /// The page's title, kept by the server when the first comment creates the
  /// topic (see `ComntoClient.describeTopic`). A topic that already exists
  /// keeps what it has.
  final String? topicTitle;

  /// The page's description, as [topicTitle].
  final String? topicDescription;
  final DateTime Function()? now;

  @override
  State<ComntoComments> createState() => _ComntoCommentsState();
}

class _ComntoCommentsState extends State<ComntoComments> {
  CommentsController? _own;
  final _sliverKey = GlobalKey();

  CommentsController get _controller => widget.controller ?? _own!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _own = _create();
    _wire(null);
  }

  /// Replies go to the pinned composer: in place, or in its sheet.
  void _wire(CommentsController? previous) {
    if (previous != null && previous != _controller) {
      previous
        ..composerPinned = false
        ..composerInSheet = false;
    }
    final pinned = widget.composerPosition == CommentsComposerPosition.bottom;
    final sheet = widget.pinnedComposerOpens == PinnedComposerOpens.sheet;
    _controller
      ..composerPinned = pinned && !sheet
      ..composerInSheet = pinned && sheet;
  }

  CommentsController _create() => CommentsController(
    client: widget.client,
    topic: widget.topic,
    initialCommentId: widget.initialCommentId,
  );

  @override
  void didUpdateWidget(ComntoComments old) {
    super.didUpdateWidget(old);
    final replaced =
        widget.controller == null &&
        (old.controller != null ||
            old.client != widget.client ||
            old.topic != widget.topic);
    final before = old.controller ?? _own;
    if (replaced || widget.controller != null) {
      final previous = _own;
      _own = replaced ? _create() : null;
      // The list below lets go of it in this same build.
      if (previous != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
      }
    }
    _wire(before);
  }

  @override
  void dispose() {
    _scrolledAway.dispose();
    if (widget.controller != null) {
      _controller
        ..composerPinned = false
        ..composerInSheet = false;
    }
    _own?.dispose();
    super.dispose();
  }

  /// Whether the list has scrolled far enough that its own "new comments"
  /// button is out of sight, so a copy floats over the list instead.
  final _scrolledAway = ValueNotifier<bool>(false);

  bool _scrolled(Notification notification) {
    final metrics = switch (notification) {
      ScrollMetricsNotification(:final metrics) => metrics,
      ScrollUpdateNotification(:final metrics) => metrics,
      _ => null,
    };
    if (metrics != null && metrics.axis == Axis.vertical) {
      _scrolledAway.value = metrics.pixels > metrics.minScrollExtent + 240;
    }
    return false;
  }

  Widget _floatingNewComments(BuildContext context, CommentsStyle s) =>
      ListenableBuilder(
        listenable: Listenable.merge([_controller.newComments, _scrolledAway]),
        builder: (context, _) {
          final count = _controller.newComments.value;
          final show = count > 0 && _scrolledAway.value;
          return PositionedDirectional(
            top: ComntoScale.space3,
            start: ComntoScale.space4,
            end: ComntoScale.space4,
            child: IgnorePointer(
              ignoring: !show,
              child: AnimatedOpacity(
                opacity: show ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: count == 0
                    ? const SizedBox.shrink()
                    : NewCommentsButton(
                        count: count,
                        style: s,
                        strings: ComntoStrings.of(
                          context,
                          overrides: widget.strings,
                        ),
                        floating: true,
                        onTap: () {
                          _controller.showNewComments();
                          final list = _sliverKey.currentContext;
                          if (list != null) revealListTop(list);
                        },
                      ),
              ),
            ),
          );
        },
      );

  /// A new comment joins the top of the list (the end when reading oldest
  /// first), which may be far from a composer pinned under it.
  void _showPosted(Comment comment) {
    final context = _sliverKey.currentContext;
    if (context == null) return;
    final oldest = _controller.postsGoLast;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final position = Scrollable.maybeOf(context)?.position;
      if (position == null) return;
      unawaited(
        position.animateTo(
          oldest ? position.maxScrollExtent : position.minScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final s = CommentsStyle.resolve(
      w.style,
      Theme.of(context),
      darkStyle: w.darkStyle,
    );
    final bottom = w.bottom;
    final pinned = w.composerPosition == CommentsComposerPosition.bottom;
    return Material(
      color: s.surface,
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  NotificationListener<ScrollMetricsNotification>(
                    onNotification: _scrolled,
                    child: NotificationListener<ScrollUpdateNotification>(
                      onNotification: _scrolled,
                      child: CustomScrollView(
                        controller: w.scrollController,
                        slivers: [
                          SliverComntoComments(
                            key: _sliverKey,
                            client: w.client,
                            topic: w.topic,
                            controller: _controller,
                            loadsController: _own != null,
                            direction: w.direction,
                            style: s,
                            strings: w.strings,
                            top: w.top,
                            showComposer: !pinned,
                            showFooter: w.showFooter,
                            disabledEditorTools: w.disabledEditorTools,
                            allowImages: w.allowImages,
                            readOnly: w.readOnly,
                            replyComposerBuilder: w.replyComposerBuilder,
                            onOpenLink: w.onOpenLink,
                            onOpenImage: w.onOpenImage,
                            onSignInRequested: w.onSignInRequested,
                            showSignInButton: w.showSignInButton,
                            accountButton: w.accountButton,
                            onOpenComment: w.onOpenComment,
                            topicUrl: w.topicUrl,
                            topicTitle: w.topicTitle,
                            topicDescription: w.topicDescription,
                            now: w.now,
                          ),
                        ],
                      ),
                    ),
                  ),
                  _floatingNewComments(context, s),
                ],
              ),
            ),
            ?bottom,
            if (pinned && !w.readOnly)
              ListenableBuilder(
                listenable: _controller,
                builder: (context, _) =>
                    _controller.status == CommentsStatus.ready
                    ? _pinnedComposer(context, s, constraints.maxHeight)
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pinnedComposer(BuildContext context, CommentsStyle s, double height) {
    final w = widget;
    return CommentsScope(
      controller: _controller,
      style: s,
      bodyStyle: s.bodyStyle(),
      strings: ComntoStrings.of(context, overrides: w.strings),
      now: w.now ?? DateTime.now,
      direction: w.direction,
      disabledEditorTools: w.disabledEditorTools,
      allowImages: w.allowImages,
      child: ComntoThemeScope(
        colors: s.colors,
        textTheme: s.materialTextTheme,
        fontFamily: s.fontFamily,
        fontFamilyFallback: s.fontFamilyFallback,
        child: PinnedComposerFrame(
          style: s,
          maxHeight: height * 0.7,
          child: TopComposer(pinned: true, onPosted: _showPosted),
        ),
      ),
    );
  }
}

/// [ComntoComments] as a sliver, for a host's [CustomScrollView] (for
/// example under a video, scrolling with the page). Comments load as the
/// reader nears the end. Needs a [Material] ancestor.
class SliverComntoComments extends StatefulWidget {
  const SliverComntoComments({
    super.key,
    required this.client,
    required this.topic,
    this.controller,
    this.direction = CommentTextDirection.auto,
    this.style,
    this.darkStyle,
    this.strings = const {},
    this.top,
    this.showComposer = true,
    this.showFooter = true,
    this.disabledEditorTools = const {},
    this.allowImages = true,
    this.readOnly = false,
    this.replyComposerBuilder,
    this.onOpenLink,
    this.onOpenImage,
    this.onSignInRequested,
    this.showSignInButton,
    this.accountButton = CommentsAccountButton.avatarAndName,
    this.onOpenComment,
    this.initialCommentId,
    this.topicUrl,
    this.topicTitle,
    this.topicDescription,
    this.now,
    this.loadsController = false,
  });

  final ComntoClient client;
  final String topic;

  /// Made (and disposed) by the widget when null.
  final CommentsController? controller;

  /// Loads the given [controller] too, after telling the client about the
  /// topic's page; for [ComntoComments], which owns it to reach it from a
  /// pinned composer.
  final bool loadsController;

  /// The composer for new comments above the list. A sliver cannot pin one
  /// under itself: a host that wants that uses [ComntoComments].
  final bool showComposer;

  /// See [ComntoComments.showFooter].
  final bool showFooter;

  /// See [ComntoComments.disabledEditorTools].
  final Set<EditorTool> disabledEditorTools;

  /// See [ComntoComments.allowImages].
  final bool allowImages;

  /// See [ComntoComments.readOnly].
  final bool readOnly;

  /// See [ComntoComments.direction].
  final CommentTextDirection direction;

  /// See [ComntoComments.style].
  final CommentsStyle? style;

  /// See [ComntoComments.darkStyle].
  final CommentsStyle? darkStyle;

  /// See [ComntoComments.strings].
  final Map<String, Map<String, String>> strings;
  final Widget? top;
  final ReplyComposerBuilder? replyComposerBuilder;
  final CommentLinkHandler? onOpenLink;
  final CommentImageHandler? onOpenImage;

  /// See [ComntoComments.onSignInRequested].
  final CommentsSignInRequestedCallback? onSignInRequested;

  /// See [ComntoComments.showSignInButton].
  final bool? showSignInButton;

  /// See [ComntoComments.accountButton].
  final CommentsAccountButton accountButton;

  /// See [CommentsOpenCommentCallback].
  final CommentsOpenCommentCallback? onOpenComment;

  /// See [ComntoComments.initialCommentId].
  final String? initialCommentId;

  /// See [ComntoComments.topicUrl].
  final String? topicUrl;

  /// See [ComntoComments.topicTitle].
  final String? topicTitle;

  /// See [ComntoComments.topicDescription].
  final String? topicDescription;
  final DateTime Function()? now;

  @override
  State<SliverComntoComments> createState() => _SliverComntoCommentsState();
}

class _SliverComntoCommentsState extends State<SliverComntoComments> {
  late CommentsController _controller;
  bool _owned = false;
  bool _moreScheduled = false;

  /// While a remote moves through the comments (see [remoteNavigation]).
  RemoteNav? _remoteNav;

  RemoteNav? _remote(BuildContext context) {
    if (!remoteNavigation(context)) {
      _remoteNav?.clear();
      return null;
    }
    return _remoteNav ??= RemoteNav()
      ..position = (() => Scrollable.maybeOf(this.context)?.position)
      ..afterChange = _remoteChanged
      ..afterOpenOn = _focusOpenedOn;
  }

  /// The list was opened on a comment ([ComntoComments.initialCommentId]):
  /// with a remote, a reply is shown in its parent's opened view, and the
  /// comment or reply takes the focus. Until the page is there nothing in the
  /// comments can be focused, so the focus stays where the host had it.
  void _openedOnChanged() {
    final id = _controller.openedOn.value;
    final nav = _remoteNav;
    if (id == null || nav == null || !mounted) return;
    if (!remoteNavigation(context)) return;
    final target = _controller.findLoaded(id);
    if (target == null) return;
    nav.openOn(target);
  }

  void _focusOpenedOn(CommentNode target) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // An opened view starts with its top in view, as when opened by hand.
      final position = Scrollable.maybeOf(context)?.position;
      final sliver = context.findRenderObject();
      if (target.parent != null && position != null && sliver != null) {
        unawaited(
          position.ensureVisible(
            sliver,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          ),
        );
      }
      // Once the opened view is laid out, so the card is there.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _revealAndFocus(target))
        ..scheduleFrame();
    });
  }

  /// With a remote, a comment or reply just posted takes the focus, once the
  /// composer has closed and the card is laid out: the button that sent it
  /// is gone, and the focus would otherwise fall back to the header.
  void _postedChanged() {
    final node = _controller.posted.value;
    if (node == null || _remoteNav == null || !mounted) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        WidgetsBinding.instance
          ..addPostFrameCallback((_) => _revealAndFocus(node))
          ..scheduleFrame();
      })
      ..scheduleFrame();
  }

  /// Focuses [target]'s card, scrolling only if some of it is off screen.
  void _revealAndFocus(CommentNode target) {
    final nav = _remoteNav;
    if (!mounted || nav == null) return;
    final focus = nav.cardFocus(target);
    final card = focus.context;
    if (card == null) return;
    focus.requestFocus();
    final box = card.findRenderObject();
    final position = Scrollable.maybeOf(card)?.position;
    final viewport = box == null ? null : RenderAbstractViewport.maybeOf(box);
    if (box == null || position == null || viewport == null) return;
    // Under the opened view's pinned title.
    final atTop =
        viewport.getOffsetToReveal(box, 0).offset -
        remoteTopObstruction(position);
    final atBottom = viewport.getOffsetToReveal(box, 1).offset;
    if (position.pixels <= atTop && position.pixels >= atBottom) return;
    final below = position.pixels < atBottom && atBottom <= atTop;
    position.jumpTo(
      (below ? atBottom : atTop).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  /// After a comment opens: the list's top in view, the comment's first
  /// action focused. After Back: the scroll where it was, and the focus on
  /// the comment that was open.
  void _remoteChanged(CommentNode? backTo) {
    final nav = _remoteNav;
    if (nav == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final position = Scrollable.maybeOf(context)?.position;
      if (backTo == null) {
        final target = context.findRenderObject();
        if (position != null && target != null) {
          unawaited(
            position.ensureVisible(
              target,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
            ),
          );
        }
        // Like, unless the comment runs past the bottom: then its top, so
        // it reads from the start even in a host that scrolls to the focus.
        final like = nav.firstAction.context?.findRenderObject();
        final viewport = like == null
            ? null
            : RenderAbstractViewport.maybeOf(like);
        final below =
            position != null &&
            viewport != null &&
            viewport.getOffsetToReveal(like!, 1).offset > position.pixels + 0.5;
        if (below) {
          nav.readingStart.requestFocus();
        } else {
          nav.reading.value = false;
          nav.firstAction.requestFocus();
        }
        return;
      }
      final offset = nav.takeRestore();
      if (position != null && offset != null) {
        position.jumpTo(
          offset.clamp(position.minScrollExtent, position.maxScrollExtent),
        );
      }
      // Once the list is laid out at that offset, so the card is there.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (mounted) nav.cardFocus(backTo).requestFocus();
        })
        ..scheduleFrame();
    });
  }

  @override
  void initState() {
    super.initState();
    _attach();
    FocusManager.instance.addListener(_focusMoved);
  }

  /// Around the comments with a remote, to tell when the focus comes in.
  final _area = FocusNode(
    debugLabel: 'comments',
    canRequestFocus: false,
    skipTraversal: true,
  );
  bool _entered = false;

  /// Where the focus came in while the first page was loading.
  FocusNode? _enteredOn;

  /// The first time the focus comes into the comments, it goes on to the
  /// first comment rather than staying on the header, unless they were
  /// opened on a comment. While the first page loads it waits for it, as
  /// long as the focus stays where it came in.
  void _focusMoved() {
    final focus = FocusManager.instance.primaryFocus;
    final nav = _remoteNav;
    if (_entered || nav == null || focus == null) return;
    if (!focus.ancestors.contains(_area)) return;
    _entered = true;
    if (widget.initialCommentId != null ||
        _controller.openedOn.value != null ||
        nav.stack.isNotEmpty ||
        nav.isCard(focus)) {
      return;
    }
    if (_controller.roots.isNotEmpty) {
      _toFirstComment(focus);
    } else if (_controller.status == CommentsStatus.loading) {
      _enteredOn = focus;
      _controller.addListener(_firstPageForFocus);
    }
  }

  void _firstPageForFocus() {
    final on = _enteredOn;
    if (on == null || _controller.status == CommentsStatus.loading) return;
    _enteredOn = null;
    _controller.removeListener(_firstPageForFocus);
    if (_controller.roots.isNotEmpty) _toFirstComment(on);
  }

  void _toFirstComment(FocusNode from) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final nav = _remoteNav;
        if (!mounted || nav == null || nav.stack.isNotEmpty) return;
        if (_controller.roots.isEmpty) return;
        if (FocusManager.instance.primaryFocus != from) return;
        _revealAndFocus(_controller.roots.first);
      })
      ..scheduleFrame();
  }

  void _attach() {
    final given = widget.controller;
    _owned = given == null;
    _controller =
        given ??
        CommentsController(
          client: widget.client,
          topic: widget.topic,
          initialCommentId: widget.initialCommentId,
        );
    _controller.signInPrompt = _askToSignIn;
    _controller.openComposerSheet = _openComposerSheet;
    _controller.newComments.addListener(_newCommentsArrived);
    _controller.openedOn.addListener(_openedOnChanged);
    _controller.posted.addListener(_postedChanged);
    _describeTopic();
    if (_owned || widget.loadsController) unawaited(_controller.load());
  }

  /// Before the first load: the address goes out with it.
  void _describeTopic() {
    final w = widget;
    if (w.topicUrl == null &&
        w.topicTitle == null &&
        w.topicDescription == null) {
      return;
    }
    _controller.client.describeTopic(
      _controller.topic,
      url: w.topicUrl,
      title: w.topicTitle,
      description: w.topicDescription,
    );
  }

  /// A reader at the very top sees new comments at once: nothing moves
  /// under them. Further down they wait behind the button.
  void _newCommentsArrived() {
    if (_controller.newComments.value == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _controller.newComments.value == 0) return;
      final position = Scrollable.maybeOf(context)?.position;
      if (position == null || !position.hasPixels) return;
      if (position.pixels <= position.minScrollExtent + 1) {
        _controller.showNewComments();
      }
    });
  }

  /// The button: shows them, and brings the top of the list into view.
  void _revealNewComments() {
    _controller.showNewComments();
    revealListTop(context);
  }

  void _detach() {
    _controller.newComments.removeListener(_newCommentsArrived);
    _controller.openedOn.removeListener(_openedOnChanged);
    _controller.posted.removeListener(_postedChanged);
    if (_controller.signInPrompt == _askToSignIn) {
      _controller.signInPrompt = null;
    }
    if (_controller.openComposerSheet == _openComposerSheet) {
      _controller.openComposerSheet = null;
    }
    if (_owned) _controller.dispose();
  }

  @override
  void didUpdateWidget(SliverComntoComments old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller ||
        (widget.controller == null &&
            (old.client != widget.client || old.topic != widget.topic))) {
      _detach();
      _attach();
    } else if (old.topicUrl != widget.topicUrl ||
        old.topicTitle != widget.topicTitle ||
        old.topicDescription != widget.topicDescription) {
      _describeTopic();
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusMoved);
    _controller.removeListener(_firstPageForFocus);
    _area.dispose();
    _detach();
    _remoteNav?.dispose();
    super.dispose();
  }

  CommentsStyle _style(BuildContext context) => CommentsStyle.resolve(
    widget.style,
    Theme.of(context),
    darkStyle: widget.darkStyle,
  );

  SignInGate _gate() {
    final s = _style(context);
    return SignInGate(
      client: _controller.client,
      sheetStyle: s.sheetStyle,
      strings: ComntoStrings.of(context, overrides: widget.strings),
      onSignInRequested: widget.onSignInRequested,
    );
  }

  Future<bool> _askToSignIn(CommentsAuthAction action) =>
      mounted ? _gate().ask(context, action) : Future.value(false);

  /// On touch screens and narrow windows the composer opens in a sheet over
  /// the keyboard, as the menus do; wide windows with a mouse keep it inline.
  bool _openComposerSheet({
    CommentNode? replyTo,
    ValueChanged<Comment>? onPosted,
  }) {
    if (!mounted) return false;
    if (!_controller.composerInSheet && !menusOpenAsSheets(context)) {
      return false;
    }
    unawaited(
      showComposerSheet(
        context,
        _scope(context, const SizedBox.shrink()),
        replyTo: replyTo,
        onPosted: onPosted,
      ),
    );
    return true;
  }

  /// Asks for the next page after this frame (not while building).
  void _nearEnd() {
    final c = _controller;
    if (_moreScheduled || !c.hasMore || c.loadingMore) return;
    if (c.loadMoreError != null) return;
    _moreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _moreScheduled = false;
      if (mounted) unawaited(c.loadMore());
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _style(context);
    final remote = _remote(context);
    if (remote != null && _controller.status != CommentsStatus.ready) {
      remote.clear();
    }
    final sliver = _scope(
      context,
      ComntoThemeScope(
        colors: s.colors,
        textTheme: s.materialTextTheme,
        fontFamily: s.fontFamily,
        fontFamilyFallback: s.fontFamilyFallback,
        child: SliverPadding(
          padding: EdgeInsetsDirectional.fromSTEB(
            s.sidePadding,
            s.topPadding,
            s.sidePadding,
            s.bottomPadding,
          ),
          sliver: ListenableBuilder(
            listenable: Listenable.merge([
              _controller,
              _controller.newComments,
              ?remote,
            ]),
            builder: (context, _) =>
                SliverMainAxisGroup(slivers: _slivers(context, s)),
          ),
        ),
      ),
    );
    if (remote == null) return sliver;
    // Back closes the open comment before it leaves the page.
    return ListenableBuilder(
      listenable: remote,
      builder: (context, child) => PopScope(
        canPop: remote.stack.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) remote.back();
        },
        child: child!,
      ),
      child: RemoteTraversal(
        focusNode: _area,
        releaseAtEdges: true,
        // Down at the end waits for the page or replies coming in.
        hold: (direction) =>
            direction == TraversalDirection.down &&
            (_controller.status == CommentsStatus.loading ||
                _controller.loadingMore ||
                (remote.opened?.repliesLoading ?? false)),
        child: sliver,
      ),
    );
  }

  CommentsScope _scope(BuildContext context, Widget child) {
    final s = _style(context);
    return CommentsScope(
      controller: _controller,
      style: s,
      bodyStyle: s.bodyStyle(),
      strings: ComntoStrings.of(context, overrides: widget.strings),
      now: widget.now ?? DateTime.now,
      direction: widget.direction,
      replyComposerBuilder: widget.replyComposerBuilder,
      onOpenLink: widget.onOpenLink ?? openLinkExternally,
      onOpenImage: widget.onOpenImage,
      hostSignIn: widget.onSignInRequested != null,
      showSignInButton: widget.showSignInButton,
      accountButton: widget.accountButton,
      onOpenComment: widget.onOpenComment,
      disabledEditorTools: widget.disabledEditorTools,
      allowImages: widget.allowImages,
      readOnly: widget.readOnly,
      remote: _remote(context),
      child: child,
    );
  }

  List<Widget> _slivers(BuildContext context, CommentsStyle s) {
    final c = _controller;
    final strings = CommentsScope.of(context).strings;
    Widget box(Widget child, {bool gap = true, double? bottom}) =>
        SliverToBoxAdapter(
          child: gap
              ? Padding(
                  padding: EdgeInsets.only(bottom: bottom ?? s.sectionGap),
                  child: child,
                )
              : child,
        );
    final remote = CommentsScope.of(context).remote;
    if (remote?.opened case final opened?) {
      final parent = opened.parent;
      return [
        SliverPersistentHeader(
          pinned: true,
          delegate: RemoteOpenedTitle(
            text: parent == null
                ? strings.repliesTitle
                : strings.repliesReplyTo(authorName(parent.author, strings)),
            style: s.countText.copyWith(
              color: s.text,
              fontWeight: s.strongWeight,
            ),
            background: s.surface,
            sideBleed: s.sidePadding,
          ),
        ),
        SliverToBoxAdapter(
          child: OpenedComment(key: ValueKey(opened.id), node: opened),
        ),
      ];
    }
    final top = widget.top;
    final showComposer = widget.showComposer && !widget.readOnly;
    final policy = c.settings?.commentingPolicyHtml;
    final header = [
      if (policy != null) SliverToBoxAdapter(child: SitePolicy(html: policy)),
      box(
        _remoteGroup(
          context,
          CommentsHeader(
            count: c.status == CommentsStatus.error ? null : c.total ?? 0,
          ),
        ),
        bottom: commentsHeaderGap,
      ),
      if (showComposer) box(const TopComposer()),
      if (top != null) box(top),
    ];

    switch (c.status) {
      case CommentsStatus.loading:
        // Before the first page nothing is known, not even the order.
        if (c.sort == null) {
          return [box(CommentsSkeleton(composer: showComposer), gap: false)];
        }
        return [
          ...header,
          box(const CommentsSkeleton(rowsOnly: true), gap: false),
        ];
      case CommentsStatus.error:
        return [
          box(const CommentsHeader(count: null), bottom: commentsHeaderGap),
          SliverStatusFill(
            bottom: s.bottomPadding,
            child: CommentsMessage(
              icon: s.icons.error,
              title: strings.listErrorTitle,
              text: loadErrorText(c.error, strings),
              action: strings.retry,
              onAction: c.load,
            ),
          ),
        ];
      case CommentsStatus.ready:
        if (c.roots.isEmpty) {
          // "Add a comment" opens the composer, wherever it is; not while it
          // is open, nor when there is none.
          final canWrite =
              !c.topicClosed &&
              !widget.readOnly &&
              (showComposer || c.composerPinned || c.composerInSheet);
          return [
            ...header,
            SliverStatusFill(
              bottom: s.bottomPadding,
              child: ValueListenableBuilder(
                valueListenable: c.topComposerOpen,
                builder: (context, open, _) => CommentsMessage(
                  icon: s.icons.empty,
                  title: strings.listEmptyTitle,
                  text: strings.listEmptyText,
                  action: canWrite && !open ? strings.listEmptyAction : null,
                  onAction: () => unawaited(c.openTopComposer()),
                ),
              ),
            ),
          ];
        }
        final settings = c.settings;
        final brandingHidden =
            (settings?.brandingHidden ?? false) ||
            (!widget.showFooter && (settings?.canHideBranding ?? false));
        final showFooter = !c.hasMore && !brandingHidden;
        final fresh = c.newComments.value;
        return [
          ...header,
          if (fresh > 0)
            box(
              NewCommentsButton(
                count: fresh,
                style: s,
                strings: strings,
                onTap: _revealNewComments,
              ),
            ),
          SliverList.builder(
            itemCount: c.roots.length,
            itemBuilder: (context, i) {
              if (i >= c.roots.length - 3) _nearEnd();
              final node = c.roots[i];
              final gap = i == c.roots.length - 1 ? 0.0 : s.rootGap;
              if (remote != null) {
                return Padding(
                  key: ValueKey(node.id),
                  padding: EdgeInsets.only(bottom: gap),
                  child: RemoteCommentCard(node: node),
                );
              }
              return CommentThread(
                key: ValueKey(node.id),
                node: node,
                gapAfter: gap,
              );
            },
          ),
          box(
            Padding(
              padding: EdgeInsets.only(top: s.sectionGap),
              child: LoadMoreRow(style: s),
            ),
            gap: false,
          ),
          if (showFooter) box(const CommentsFooter(), gap: false),
        ];
    }
  }
}

/// Scrolls the comment list whose sliver is at [context] so its top is in
/// view, when it is above the viewport. After this frame, once a change to the
/// list is laid out.
void revealListTop(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    final position = Scrollable.maybeOf(context)?.position;
    final target = context.findRenderObject();
    if (position == null || target == null) return;
    unawaited(
      position.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ),
    );
  });
}

/// With a remote, a row whose buttons remember the last one focused.
Widget _remoteGroup(BuildContext context, Widget row) =>
    remoteNavigation(context) ? RemoteFocusGroup(child: row) : row;
