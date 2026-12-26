// Shared state for the parts of the comment list; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../auth/callbacks.dart';
import '../data/models.dart';
import '../rendering/body_style.dart';
import '../rendering/comment_body.dart';
import '../rendering/image_viewer.dart';
import '../rendering/link_opener.dart';
import '../state/comments_controller.dart';
import '../strings/strings.dart';
import 'comments_style.dart';
import 'remote_comments.dart';

/// What the comments' header shows for the signed-in user; see
/// `ComntoComments.accountButton`.
enum CommentsAccountButton {
  /// Their avatar and name (the default).
  avatarAndName,

  /// Their avatar alone.
  avatarOnly,

  /// Nothing. The host offers the account in its own UI, for instance with
  /// `showComntoAccountMenu` or `showComntoProfile`.
  hidden,
}

/// Builds the reply composer under the comment being replied to.
typedef ReplyComposerBuilder =
    Widget Function(BuildContext context, CommentNode parent);

class CommentsScope extends InheritedWidget {
  const CommentsScope({
    super.key,
    required this.controller,
    required this.style,
    required this.bodyStyle,
    required this.strings,
    required this.now,
    required this.direction,
    required super.child,
    this.replyComposerBuilder,
    this.onOpenLink,
    this.onOpenImage,
    this.hostSignIn = false,
    this.showSignInButton,
    this.accountButton = CommentsAccountButton.avatarAndName,
    this.onOpenComment,
    this.disabledEditorTools = const {},
    this.allowImages = true,
    this.readOnly = false,
    this.remote,
  });

  final CommentsController controller;
  final CommentsStyle style;
  final CommentBodyStyle bodyStyle;
  final ComntoStrings strings;

  /// The clock relative times are measured against.
  final DateTime Function() now;
  final CommentTextDirection direction;
  final ReplyComposerBuilder? replyComposerBuilder;
  final CommentLinkHandler? onOpenLink;
  final CommentImageHandler? onOpenImage;

  /// Whether the host gave its own sign-in for SSO-only sites.
  final bool hostSignIn;

  /// The host's choice for the header's "Sign in" button; null follows the
  /// site.
  final bool? showSignInButton;

  /// What the header shows for the signed-in user.
  final CommentsAccountButton accountButton;
  final CommentsOpenCommentCallback? onOpenComment;

  /// Tools the host hides in the composer, on top of the site's.
  final Set<EditorTool> disabledEditorTools;

  /// False when the host hides the composer's image button.
  final bool allowImages;

  /// No composer, Reply or Edit (`ComntoComments.readOnly`).
  final bool readOnly;

  /// Set while a remote moves through the list (`NavigationMode.directional`).
  final RemoteNav? remote;

  /// This scope again around [child]: sheets and dialogs open over the whole
  /// app, outside it.
  CommentsScope around(Widget child) => CommentsScope(
    controller: controller,
    style: style,
    bodyStyle: bodyStyle,
    strings: strings,
    now: now,
    direction: direction,
    replyComposerBuilder: replyComposerBuilder,
    onOpenLink: onOpenLink,
    onOpenImage: onOpenImage,
    hostSignIn: hostSignIn,
    showSignInButton: showSignInButton,
    accountButton: accountButton,
    onOpenComment: onOpenComment,
    disabledEditorTools: disabledEditorTools,
    allowImages: allowImages,
    readOnly: readOnly,
    remote: remote,
    child: child,
  );

  static CommentsScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CommentsScope>()!;

  @override
  bool updateShouldNotify(CommentsScope old) =>
      controller != old.controller ||
      style != old.style ||
      strings != old.strings ||
      direction != old.direction ||
      replyComposerBuilder != old.replyComposerBuilder ||
      onOpenLink != old.onOpenLink ||
      onOpenImage != old.onOpenImage ||
      hostSignIn != old.hostSignIn ||
      showSignInButton != old.showSignInButton ||
      accountButton != old.accountButton ||
      onOpenComment != old.onOpenComment ||
      !setEquals(disabledEditorTools, old.disabledEditorTools) ||
      allowImages != old.allowImages ||
      readOnly != old.readOnly ||
      remote != old.remote;
}
