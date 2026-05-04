// The signed-in user's profile and account menu, opened from the host's own UI.

import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/callbacks.dart';
import '../data/client.dart';
import '../rendering/comment_body.dart';
import '../rendering/image_viewer.dart';
import '../rendering/link_opener.dart';
import '../state/comments_controller.dart';
import '../strings/strings.dart';
import 'account_button.dart';
import 'comments_scope.dart';
import 'comments_style.dart';
import 'profile_sheet.dart';

/// Opens the signed-in user's own profile (their comments on the site) from
/// anywhere in the host app, such as a "My comments" button in its account
/// screen.
///
/// The host decides: it opens whatever the site's profile setting says. Loads
/// the user first if a restored session has not yet. Returns false, opening
/// nothing, when nobody is signed in or the user cannot be loaded; otherwise
/// completes when the profile has closed.
///
/// [onOpenComment] is the profile's "View comment"; without it that row is
/// not shown. The other arguments match `ComntoComments`'s.
Future<bool> showComntoProfile(
  BuildContext context, {
  required ComntoClient client,
  CommentsOpenCommentCallback? onOpenComment,
  CommentsStyle? style,
  CommentsStyle? darkStyle,
  Map<String, Map<String, String>> strings = const {},
  CommentTextDirection direction = CommentTextDirection.auto,
  CommentLinkHandler? onOpenLink,
  CommentImageHandler? onOpenImage,
}) => _withScope(
  context,
  client: client,
  onOpenComment: onOpenComment,
  style: style,
  darkStyle: darkStyle,
  strings: strings,
  direction: direction,
  onOpenLink: onOpenLink,
  onOpenImage: onOpenImage,
  open: (context, scope) async {
    final seed = ownProfileSeed(client.currentUser.value);
    if (seed == null) return false;
    await showProfileSheet(context, scope, seed);
    return true;
  },
);

/// Opens the signed-in user's account menu from anywhere in the host app, as
/// the comments' header button does: "View profile", "Account settings" and
/// "Sign out" for a Comnto account. For an SSO user, who signs out in the host
/// app, it opens their profile directly, like [showComntoProfile].
///
/// For a host that hides the header's button
/// (`accountButton: CommentsAccountButton.hidden`). "View profile" is offered
/// whatever the site's profile setting says. Returns false, opening nothing,
/// when nobody is signed in or the user cannot be loaded; otherwise completes
/// when the menu and anything opened from it have closed.
///
/// The arguments are those of [showComntoProfile].
Future<bool> showComntoAccountMenu(
  BuildContext context, {
  required ComntoClient client,
  CommentsOpenCommentCallback? onOpenComment,
  CommentsStyle? style,
  CommentsStyle? darkStyle,
  Map<String, Map<String, String>> strings = const {},
  CommentTextDirection direction = CommentTextDirection.auto,
  CommentLinkHandler? onOpenLink,
  CommentImageHandler? onOpenImage,
}) => _withScope(
  context,
  client: client,
  onOpenComment: onOpenComment,
  style: style,
  darkStyle: darkStyle,
  strings: strings,
  direction: direction,
  onOpenLink: onOpenLink,
  onOpenImage: onOpenImage,
  open: (context, scope) async {
    if (client.currentUser.value?.id == null) return false;
    await showHostAccountMenu(context, scope);
    return true;
  },
);

/// Runs [open] with a scope of its own, as the comments list gives its sheets,
/// on a controller that never loads a topic; disposed when [open] completes.
Future<bool> _withScope(
  BuildContext context, {
  required ComntoClient client,
  required CommentsOpenCommentCallback? onOpenComment,
  required CommentsStyle? style,
  required CommentsStyle? darkStyle,
  required Map<String, Map<String, String>> strings,
  required CommentTextDirection direction,
  required CommentLinkHandler? onOpenLink,
  required CommentImageHandler? onOpenImage,
  required Future<bool> Function(BuildContext context, CommentsScope scope)
  open,
}) async {
  if (client.currentUser.value == null) {
    // Also restores a stored session; null for a guest.
    try {
      await client.loadCurrentUser();
    } on Object {
      return false;
    }
    if (!context.mounted) return false;
  }
  final s = CommentsStyle.resolve(
    style,
    Theme.of(context),
    darkStyle: darkStyle,
  );
  final controller = CommentsController(client: client, topic: '');
  try {
    return await open(
      context,
      CommentsScope(
        controller: controller,
        style: s,
        bodyStyle: s.bodyStyle(),
        strings: ComntoStrings.of(context, overrides: strings),
        now: DateTime.now,
        direction: direction,
        onOpenLink: onOpenLink ?? openLinkExternally,
        onOpenImage: onOpenImage,
        onOpenComment: onOpenComment,
        child: const SizedBox.shrink(),
      ),
    );
  } finally {
    controller.dispose();
  }
}
