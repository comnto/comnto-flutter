import 'dart:async';

import 'package:comnto/comnto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'client_holder.dart';
import 'comments_screen.dart';
import 'composer_screen.dart';
import 'languages.dart';
import 'settings.dart';
import 'settings_screen.dart';
import 'sign_in_screen.dart';
import 'sso_hint.dart';
import 'summary_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await ExampleSettings.load();
  final clients = ClientHolder(settings);
  unawaited(clients.signInTestUser());
  runApp(ExampleApp(settings: settings, clients: clients));
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key, required this.settings, required this.clients});

  final ExampleSettings settings;
  final ClientHolder clients;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'Comnto example',
        // The locale sets the app direction for RTL languages such as Arabic.
        locale: settings.language.locale,
        supportedLocales: supportedAppLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: settings.dark ? ThemeMode.dark : ThemeMode.light,
        home: HomeScreen(settings: settings, clients: clients),
      ),
    );
  }
}

/// A clear, saturated brand blue. The comments take their link colour from
/// the app's primary, so links and mentions read as links.
const _brand = Color(0xFF2563EB);
const _brandOnDark = Color(0xFF60A5FA);

ThemeData _theme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: _brand, brightness: brightness)
      .copyWith(
        primary: dark ? _brandOnDark : _brand,
        onPrimary: dark ? const Color(0xFF0B1220) : Colors.white,
      );
  return ThemeData(colorScheme: scheme);
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.settings, required this.clients});

  final ExampleSettings settings;
  final ClientHolder clients;

  /// The package calls this on SSO-only sites when a guest needs to sign
  /// in (this context stays under every screen pushed from here).
  CommentsSignInRequestedCallback _ssoSignIn(BuildContext context) =>
      (action) => showSsoTokenHint(
        context,
        settings: settings,
        clients: clients,
        action: action,
      );

  void _open(BuildContext context, Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  /// Opens a screen that needs a client and a topic, or says what is missing.
  void _openWithClient(
    BuildContext context,
    Widget Function(ComntoClient client) screen,
  ) {
    final client = clients.client;
    if (client == null || !settings.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Set a site key and topic first')),
      );
      return;
    }
    _open(context, screen(client));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Comnto example')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('Settings'),
            subtitle: Text(
              settings.isConfigured
                  ? '${settings.siteKey} · ${settings.topic}'
                  : 'Set a site key and topic first',
            ),
            onTap: () => _open(
              context,
              SettingsScreen(settings: settings, clients: clients),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.edit),
            title: const Text('Composer'),
            subtitle: const Text('The composer and the HTML it sends'),
            onTap: () => _openWithClient(
              context,
              (client) => ComposerScreen(
                settings: settings,
                client: client,
                onSignInRequested: _ssoSignIn(context),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.forum),
            title: const Text('Comments'),
            subtitle: const Text('The ready-made comment list'),
            onTap: () => _openWithClient(
              context,
              (client) => CommentsScreen(
                settings: settings,
                client: client,
                onSignInRequested: _ssoSignIn(context),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.summarize),
            title: const Text('Topic summary'),
            subtitle: const Text('Comment counts and a teaser'),
            onTap: () => _openWithClient(
              context,
              (client) => SummaryScreen(
                settings: settings,
                client: client,
                onOpenComments: ({commentId}) => _open(
                  context,
                  CommentsScreen(
                    settings: settings,
                    client: client,
                    onSignInRequested: _ssoSignIn(context),
                    initialCommentId: commentId,
                  ),
                ),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Account'),
            subtitle: const Text('Who is signed in, sign in, sign out'),
            onTap: () => _openWithClient(
              context,
              (client) => SignInScreen(
                client: client,
                clients: clients,
                settings: settings,
                topic: settings.topic,
                onSignInRequested: _ssoSignIn(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
