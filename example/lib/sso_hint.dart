import 'package:comnto/comnto.dart';
import 'package:flutter/material.dart';

import 'client_holder.dart';
import 'settings.dart';
import 'settings_screen.dart';

/// The example's `onSignInRequested`, for SSO-only sites. A real app opens
/// its own sign-in here; this one takes an SSO token pasted in the settings.
///
/// Completes after the settings screen closes, so an action that asked is
/// retried with the new token.
Future<void> showSsoTokenHint(
  BuildContext context, {
  required ExampleSettings settings,
  required ClientHolder clients,
  required CommentsAuthAction action,
}) async {
  final openSettings = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Sign in with SSO'),
      content: Text(
        'This site signs users in with its own accounts (SSO only), so the '
        'package calls the app instead of showing its sign-in.\n\n'
        'Paste an SSO token from your site in Settings → SSO token, or set '
        'up the test user in config/sso_test.json.\n\n'
        'Asked for: ${action.name}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Open settings'),
        ),
      ],
    ),
  );
  if (openSettings != true || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(settings: settings, clients: clients),
    ),
  );
}
