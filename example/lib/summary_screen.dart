import 'package:comnto/comnto.dart';
import 'package:flutter/material.dart';

import 'settings.dart';

/// The topic summary widgets for the configured topic: the teaser, then a
/// list row with both looks of the comment count.
class SummaryScreen extends StatelessWidget {
  const SummaryScreen({
    super.key,
    required this.settings,
    required this.client,
    required this.onOpenComments,
  });

  final ExampleSettings settings;
  final ComntoClient client;

  /// Opens the configured topic's comments, on [commentId] when given.
  final void Function({String? commentId}) onOpenComments;

  void _say(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final topic = settings.topic;
    return Scaffold(
      appBar: AppBar(title: const Text('Topic summary')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ComntoTopicTeaser(
            client: client,
            topic: topic,
            direction: settings.textDirection,
            onTap: onOpenComments,
            onOpenComment: (preview) => onOpenComments(commentId: preview.id),
          ),
          const SizedBox(height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(topic),
            subtitle: ComntoCommentCount(
              client: client,
              topic: topic,
              look: CommentCountLook.text,
            ),
            trailing: ComntoCommentCount(
              client: client,
              topic: topic,
              onTap: () => _say(context, 'Open the comments of $topic'),
            ),
          ),
        ],
      ),
    );
  }
}
