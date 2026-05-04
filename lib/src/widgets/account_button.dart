// The signed-in user in the comments' header, with their account menu;
// internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/client.dart';
import '../data/models.dart';
import '../theming/tokens.dart';
import 'account_sheet.dart';
import 'comment_tile.dart';
import 'comments_scope.dart';
import 'menu.dart';
import 'profile_sheet.dart';

/// What the account menu offers: one value, its row in
/// [HeaderAccountButton._items] and its case in [HeaderAccountButton._run].
enum _AccountAction { profile, settings, signOut }

/// The signed-in user's avatar and name, before the sort chip, unless the host
/// set `showAccountButton` to false. For a Comnto account they open the account
/// menu (a sheet or a dropdown, like every menu). An SSO user gets no menu: they
/// sign out in the host app (product rule).
class HeaderAccountButton extends StatelessWidget {
  const HeaderAccountButton({super.key});

  List<CommentsMenuItem<_AccountAction>> _items(
    CommentsScope scope,
    ComntoUser? user,
  ) => [
    if (profileSeedOf(scope, user) != null)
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

  void _run(BuildContext context, _AccountAction action, CommentsScope scope) {
    switch (action) {
      case _AccountAction.profile:
        final seed = profileSeedOf(
          scope,
          scope.controller.client.currentUser.value,
        );
        if (seed != null) unawaited(showProfileSheet(context, scope, seed));
      case _AccountAction.settings:
        unawaited(showAccountSheet(context, scope));
      case _AccountAction.signOut:
        unawaited(scope.controller.signOut());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final controller = scope.controller;
    final client = controller.client;
    return ListenableBuilder(
      // The controller: the session restored with the first page.
      listenable: Listenable.merge([controller, client.currentUser]),
      builder: (context, _) {
        final user = client.currentUser.value;
        final signedIn = user != null || clientHasSession(client);
        if (!signedIn || !scope.showAccountButton) {
          return const SizedBox.shrink();
        }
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
    final content = Container(
      constraints: BoxConstraints(
        minWidth: s.minTouchWidth,
        minHeight: s.sortHeight,
      ),
      padding: EdgeInsets.symmetric(horizontal: s.sortPadding),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: ComntoScale.space2,
        children: [
          PersonAvatar(url: user?.smallAvatarUrl, size: s.replyAvatar),
          if (name != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: s.accountNameWidth),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: s.sortText,
              ),
            ),
        ],
      ),
    );
    if (scope.controller.client.isSsoSession) {
      // Avatar and name only, opening their own profile where the site has
      // profiles.
      final seed = profileSeedOf(scope, user);
      if (seed == null) {
        return Semantics(label: label, excludeSemantics: true, child: content);
      }
      void open() => unawaited(showProfileSheet(context, scope, seed));
      return Semantics(
        button: true,
        label: strings.profileOpen(name ?? strings.accountTitle),
        onTap: open,
        excludeSemantics: true,
        child: InkWell(
          onTap: open,
          borderRadius: BorderRadius.circular(s.sortHeight / 2),
          child: content,
        ),
      );
    }
    return CommentsMenu<_AccountAction>(
      style: s,
      title: name ?? strings.accountTitle,
      titleInDropdown: true,
      items: _items(scope, user),
      onSelected: (action) => _run(context, action, scope),
      builder: (context, toggle) => Semantics(
        button: true,
        label: label,
        onTap: toggle,
        excludeSemantics: true,
        child: InkWell(
          onTap: toggle,
          borderRadius: BorderRadius.circular(s.sortHeight / 2),
          child: content,
        ),
      ),
    );
  }
}
