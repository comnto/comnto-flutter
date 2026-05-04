import 'package:comnto/comnto.dart';
import 'package:flutter/foundation.dart';

import 'settings.dart';

/// One [ComntoClient] for the app, rebuilt when the site key changes.
class ClientHolder extends ChangeNotifier {
  ClientHolder(this.settings) {
    settings.addListener(_settingsChanged);
  }

  final ExampleSettings settings;
  ComntoClient? _client;
  String? _builtFor;

  /// Null until a site key is set.
  ComntoClient? get client {
    if (settings.siteKey.isEmpty) return null;
    return _client ??= _build();
  }

  ComntoClient _build() {
    final key = settings.siteKey;
    _builtFor = key;
    // No onSignInRequired: the package's comments and composer ask the
    // user to sign in themselves.
    return ComntoClient(
      siteSlug: key,
      // A real app asks its own backend for a fresh one each time.
      ssoToken: () async => settings.hostSsoToken,
    );
  }

  /// Signs the test user in with a fresh token, once per launch. TEST ONLY; see
  /// `SsoTestConfig`.
  Future<void> signInTestUser() async {
    if (!settings.ssoTestUserActive || settings.ssoToken.isNotEmpty) return;
    debugPrint('SSO test user: ${await applySsoToken()}');
  }

  /// Signs in through SSO with the host's token, or signs out when there is
  /// none. Returns what happened, for a snackbar.
  Future<String> applySsoToken() async {
    final client = this.client;
    if (client == null) return 'Set a site key first';
    if (settings.hostSsoToken == null) {
      await client.signOut();
      return 'Signed out';
    }
    try {
      final user = await client.signInWithSso();
      if (user == null) return 'No SSO token';
      return 'Signed in as ${user.name ?? user.username ?? user.email}';
    } on ComntoException catch (e) {
      return 'SSO sign-in failed: ${e.code.name}'
          '${e.serverCode == null ? '' : ' (${e.serverCode})'}';
    }
  }

  void _settingsChanged() {
    if (_builtFor == settings.siteKey) return;
    _client?.close();
    _client = null;
    _builtFor = null;
    notifyListeners();
  }

  @override
  void dispose() {
    settings.removeListener(_settingsChanged);
    _client?.close();
    super.dispose();
  }
}
