// The sign-in gate and sheet are internal to the package.
// ignore_for_file: implementation_imports

import 'package:comnto/comnto.dart';
import 'package:comnto/src/strings/strings.dart';
import 'package:comnto/src/widgets/sign_in.dart';
import 'package:flutter/material.dart';

import 'client_holder.dart';
import 'settings.dart';

/// Who is signed in, with sign-out. "Sign in" asks the way the comments do:
/// the package's sign-in sheet, or on an SSO-only site the host's callback
/// (or a short message when there is none).
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.client,
    required this.clients,
    required this.settings,
    required this.topic,
    this.onSignInRequested,
  });

  final ComntoClient client;
  final ClientHolder clients;
  final ExampleSettings settings;

  /// Used to load the site settings when no screen has loaded them yet.
  final String topic;
  final CommentsSignInRequestedCallback? onSignInRequested;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  var _loading = true;
  var _busy = false;
  String? _message;

  ComntoClient get _client => widget.client;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// A session restored from the store starts without a user, and whether
  /// the site is SSO-only comes with the site settings.
  Future<void> _load() async {
    try {
      await _client.loadCurrentUser();
      // Counts as a page view of the topic; fine for a debug app.
      if (_client.siteSettings == null && widget.topic.isNotEmpty) {
        await _client.listComments(widget.topic, includeSite: true, limit: 1);
      }
    } on ComntoException catch (e) {
      _message = 'Failed: ${e.code.name}';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _signIn(BuildContext context) => SignInGate(
    client: _client,
    sheetStyle: CommentsStyle.fromTheme(Theme.of(context)).sheetStyle,
    strings: ComntoStrings.of(context),
    onSignInRequested: widget.onSignInRequested,
  ).ask(context, CommentsAuthAction.signInButton);

  /// What a host app does when its own user signs out. The package has no
  /// sign-out for an SSO user, and their session is stored, so this step is
  /// required: stop giving a token (the pasted one and the test user stand for
  /// the host's signed-in user) and call `signOut`.
  Future<void> _signOut() async {
    setState(() => _busy = true);
    await widget.settings.setSsoToken('');
    await widget.settings.setSsoTestUserActive(false);
    await widget.clients.applySsoToken();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ValueListenableBuilder(
        valueListenable: _client.currentUser,
        builder: (context, user, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (user != null) ...[
              Text(
                user.name ?? user.username ?? user.email,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _busy ? null : _signOut,
                child: Text(
                  _client.isSsoSession
                      ? 'Sign out of the app (host)'
                      : 'Sign out',
                ),
              ),
            ] else ...[
              const Text('Not signed in.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _signIn(context),
                child: const Text('Sign in'),
              ),
            ],
            if (_message case final message?) ...[
              const SizedBox(height: 12),
              Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
