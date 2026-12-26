// The signed-in user in the comments' header, with their account menu;
// internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/client.dart';
import '../data/models.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import 'account_sheet.dart';
import 'comment_tile.dart';
import 'comments_scope.dart';
import 'menu.dart';
import 'profile_sheet.dart';

/// What the account menu offers: one value, its row in [_accountItems] and its
/// case in [_runAccountAction].
enum _AccountAction { profile, settings, signOut }

/// The account menu's rows. [profile] is the seed of the user's own profile,
/// null for no "View profile" row.
List<CommentsMenuItem<_AccountAction>> _accountItems(
  CommentsScope scope,
  ComntoUser? user,
  ProfileSeed? profile,
) => [
  if (profile != null)
    CommentsMenuItem(
      value: _AccountAction.profile,
      label: scope.strings.profileView,
      icon: scope.style.icons.profile,
    ),
  // The widget's form is not offered on an SSO-only site either, where the
  // server treats a Comnto account as a guest.
  if (user != null && scope.controller.client.isComntoSignInOffered)
    CommentsMenuItem(
      value: _AccountAction.settings,
      label: scope.strings.accountSettings,
      icon: scope.style.icons.accountSettings,
    ),
  CommentsMenuItem(
    value: _AccountAction.signOut,
    label: scope.strings.accountSignOut,
    icon: scope.style.icons.signOut,
  ),
];

/// Completes when the sheet it opened has closed.
Future<void> _runAccountAction(
  BuildContext context,
  _AccountAction action,
  CommentsScope scope,
  ProfileSeed? profile,
) async {
  switch (action) {
    case _AccountAction.profile:
      if (profile != null) await showProfileSheet(context, scope, profile);
    case _AccountAction.settings:
      await showAccountSheet(context, scope);
    case _AccountAction.signOut:
      await scope.controller.signOut();
  }
}

/// The account menu opened by the host (`showComntoAccountMenu`), as a sheet,
/// or a small dialog where menus are dropdowns (there is no button to hang one
/// from). "View profile" is offered whatever the site's setting: the host
/// asked. An SSO user, who has no menu, gets their profile directly. Completes
/// when everything it opened has closed.
Future<void> showHostAccountMenu(
  BuildContext context,
  CommentsScope scope,
) async {
  final client = scope.controller.client;
  final user = client.currentUser.value;
  final profile = ownProfileSeed(user);
  if (client.isSsoSession) {
    if (profile != null) await showProfileSheet(context, scope, profile);
    return;
  }
  final strings = scope.strings;
  final name = user == null
      ? null
      : memberName(user.name, user.username, strings);
  final chosen = await showComntoPanel<_AccountAction>(
    context: context,
    style: scope.style.sheetStyle,
    width: 320,
    builder: (_) => scope.around(
      CommentsMenuSheet<_AccountAction>(
        style: scope.style,
        title: name ?? strings.accountTitle,
        showTitle: true,
        items: _accountItems(scope, user, profile),
      ),
    ),
  );
  if (chosen == null || !context.mounted) return;
  await _runAccountAction(context, chosen, scope, profile);
}

/// The signed-in user in the header, before the sort chip: avatar and name, or
/// the avatar alone, as the host's `accountButton` says (or nothing). For a
/// Comnto account it opens the account menu (a sheet or a dropdown, like every
/// menu). An SSO user gets no menu: they sign out in the host app (product
/// rule); theirs opens their profile where the site has profiles.
class HeaderAccountButton extends StatelessWidget {
  const HeaderAccountButton({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final controller = scope.controller;
    final client = controller.client;
    if (scope.accountButton == CommentsAccountButton.hidden) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      // The controller: the session restored with the first page.
      listenable: Listenable.merge([controller, client.currentUser]),
      builder: (context, _) {
        final user = client.currentUser.value;
        final signedIn = user != null || clientHasSession(client);
        if (!signedIn) return const SizedBox.shrink();
        return _menu(context, scope, user);
      },
    );
  }

  Widget _menu(BuildContext context, CommentsScope scope, ComntoUser? user) {
    final s = scope.style;
    final strings = scope.strings;
    // Null while a restored session's user is loading (or failed to load):
    // the avatar alone, and sign-out still works.
    final name = user == null
        ? null
        : memberName(user.name, user.username, strings);
    final label = name == null
        ? strings.accountTitle
        : strings.accountLabel(name);
    final showName =
        name != null &&
        scope.accountButton == CommentsAccountButton.avatarAndName;
    // With a remote the focused button fills with the package's focus
    // colour and the name turns to the colour on it; the avatar, a picture,
    // keeps its own.
    Widget content({required bool lit}) => Container(
      constraints: BoxConstraints(minWidth: s.minTouchWidth),
      // No space above or below the avatar: it is taller than the other
      // buttons' labels and would make the row taller.
      padding: EdgeInsets.symmetric(horizontal: s.sortPadding),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: ComntoScale.space2,
        children: [
          userAvatar(user, s.replyAvatar),
          if (showName)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: s.accountNameWidth),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: lit
                    ? s.sortText.copyWith(color: s.onFocusFill)
                    : s.sortText,
              ),
            ),
        ],
      ),
    );
    final shape = showName ? s.buttonShape : const StadiumBorder();
    Widget button(VoidCallback onTap) => FocusLit(
      builder: (context, focused) {
        final remote = remoteNavigation(context);
        final lit = focused && remote;
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: lit ? s.focusFill : null,
            shape: shape,
          ),
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            focusColor: remote ? const Color(0x00000000) : null,
            child: content(lit: lit),
          ),
        );
      },
    );
    final profile = profileSeedOf(scope, user);
    if (scope.controller.client.isSsoSession) {
      // Avatar and name only, opening their own profile where the site has
      // profiles.
      if (profile == null) {
        return Semantics(
          label: label,
          excludeSemantics: true,
          child: content(lit: false),
        );
      }
      void open() => unawaited(showProfileSheet(context, scope, profile));
      return Semantics(
        button: true,
        label: strings.profileOpen(name ?? strings.accountTitle),
        onTap: open,
        excludeSemantics: true,
        child: button(open),
      );
    }
    return CommentsMenu<_AccountAction>(
      style: s,
      title: name ?? strings.accountTitle,
      titleInDropdown: true,
      items: _accountItems(scope, user, profile),
      onSelected: (action) =>
          unawaited(_runAccountAction(context, action, scope, profile)),
      builder: (context, toggle) => Semantics(
        button: true,
        label: label,
        onTap: toggle,
        excludeSemantics: true,
        child: button(toggle),
      ),
    );
  }
}
