// The comments controller is internal to the package.
// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:comnto/comnto.dart';
import 'package:comnto/src/state/comments_controller.dart';
import 'package:flutter/material.dart';

import 'settings.dart';
import 'toggles.dart';

/// The configured topic in the package's ready-made comment list.
class CommentsScreen extends StatefulWidget {
  const CommentsScreen({
    super.key,
    required this.settings,
    required this.client,
    this.onSignInRequested,
    this.initialCommentId,
  });

  final ExampleSettings settings;
  final ComntoClient client;

  /// For SSO-only sites; see `showSsoTokenHint`.
  final CommentsSignInRequestedCallback? onSignInRequested;

  /// A comment to open the list on.
  final String? initialCommentId;

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  late final _controller = CommentsController(
    client: widget.client,
    topic: widget.settings.topic,
    initialCommentId: widget.initialCommentId,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Comments'),
          actions: [
            IconButton(
              tooltip: 'Reload',
              onPressed: _controller.load,
              icon: const Icon(Icons.refresh),
            ),
            // The host's own way in, for when the header's button is hidden.
            IconButton(
              tooltip: 'My comments',
              onPressed: () =>
                  unawaited(showComntoProfile(context, client: widget.client)),
              icon: const Icon(Icons.forum_outlined),
            ),
            IconButton(
              tooltip: 'Account menu',
              onPressed: () => unawaited(
                showComntoAccountMenu(context, client: widget.client),
              ),
              icon: const Icon(Icons.account_circle_outlined),
            ),
            ...quickToggles(widget.settings),
          ],
        ),
        body: ComntoComments(
          client: widget.client,
          topic: widget.settings.topic,
          controller: _controller,
          direction: widget.settings.textDirection,
          onSignInRequested: widget.onSignInRequested,
          topicUrl: widget.settings.topicUrl,
          topicTitle: widget.settings.topicTitle,
          topicDescription: widget.settings.topicDescription,
          // A comment of this topic opens here; a real app would open the
          // other topics' pages the same way.
          onOpenComment: (topic, commentId) =>
              topic.identifier == widget.settings.topic
              ? Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CommentsScreen(
                      settings: widget.settings,
                      client: widget.client,
                      onSignInRequested: widget.onSignInRequested,
                      initialCommentId: commentId,
                    ),
                  ),
                )
              : ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Open ${topic.identifier}'
                      '${topic.title == null ? '' : ' (${topic.title})'}, '
                      'comment $commentId',
                    ),
                  ),
                ),
          showSignInButton: widget.settings.showSignInButton,
          accountButton: widget.settings.accountButton,
          composerPosition: widget.settings.composerPinned
              ? CommentsComposerPosition.bottom
              : CommentsComposerPosition.above,
        ),
      ),
    );
  }
}
