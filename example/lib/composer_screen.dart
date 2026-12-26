// The composer and its controller are internal to the package.
// ignore_for_file: implementation_imports

import 'package:comnto/comnto.dart';
import 'package:comnto/src/editor/composer.dart';
import 'package:comnto/src/state/composer_controller.dart';
import 'package:flutter/material.dart';

import 'samples.dart';
import 'settings.dart';
import 'toggles.dart';

String? _nonEmpty(String value) => value.isEmpty ? null : value;

/// The package composer, a sample loader and the HTML it would send.
class ComposerScreen extends StatefulWidget {
  const ComposerScreen({
    super.key,
    required this.settings,
    required this.client,
    this.onSignInRequested,
  });

  final ExampleSettings settings;
  final ComntoClient client;

  /// For SSO-only sites; see `showSsoTokenHint`.
  final CommentsSignInRequestedCallback? onSignInRequested;

  @override
  State<ComposerScreen> createState() => _ComposerScreenState();
}

class _ComposerScreenState extends State<ComposerScreen> {
  late final _controller = ComposerController(
    client: widget.client,
    topic: widget.settings.topic,
    direction: widget.settings.textDirection,
  );
  String _siteStatus = 'Loading site settings…';

  @override
  void initState() {
    super.initState();
    _loadSite();
  }

  // Posting needs the site's settings (its primary domain among them).
  Future<void> _loadSite() async {
    try {
      final page = await widget.client.listComments(
        widget.settings.topic,
        limit: 1,
        includeSite: true,
      );
      if (page.site case final site?) _controller.settings = site;
      _set('Site settings loaded');
    } on ComntoException catch (e) {
      _set('Site settings not loaded: ${e.code.name} ${e.serverCode ?? ''}');
    }
  }

  void _set(String status) {
    if (mounted) setState(() => _siteStatus = status);
  }

  void _loadSample(String html) {
    final editor = _controller.editor;
    editor.document = _controller.codec.decode(html);
    editor.configure();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Composer'),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Load a sample',
              icon: const Icon(Icons.article_outlined),
              onSelected: _loadSample,
              itemBuilder: (_) => [
                for (final MapEntry(:key, :value) in sampleBodies.entries)
                  PopupMenuItem(value: value, child: Text(key)),
              ],
            ),
            ...quickToggles(settings),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(_siteStatus, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            CommentComposer(
              pageUrl: _nonEmpty(widget.settings.topicUrl),
              pageTitle: _nonEmpty(widget.settings.topicTitle),
              pageDescription: _nonEmpty(widget.settings.topicDescription),
              client: widget.client,
              topic: settings.topic,
              controller: _controller,
              direction: settings.textDirection,
              onSignInRequested: widget.onSignInRequested,
              onPosted: (comment) => ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Posted ${comment.id}'))),
            ),
            const Divider(height: 32),
            ListenableBuilder(
              listenable: _controller,
              builder: (context, _) {
                final body = _controller.body;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Encoded HTML · length ${body.visibleLength}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      body.html.isEmpty ? '(empty)' : body.html,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
