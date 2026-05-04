// Sharing a link to a comment; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// [topicUrl] pointing at the comment, in the web widget's format
/// (`…#comment-<id>`); any fragment it had is replaced. Web addresses and app
/// deep links both work. Null when [topicUrl] is not an absolute address.
String? commentLink(String? topicUrl, String commentId) {
  final uri = topicUrl == null ? null : Uri.tryParse(topicUrl);
  if (uri == null || !uri.hasScheme) return null;
  if (uri.host.isEmpty && uri.path.isEmpty) return null;
  return uri.replace(fragment: 'comment-$commentId').toString();
}

/// The system share sheet on Android and iOS; elsewhere the clipboard, as in
/// the web widget. True when the link went to the clipboard, which the caller
/// should say, as a share sheet speaks for itself.
Future<bool> shareCommentLink(String link, {Rect? origin}) async {
  final native =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  if (native) {
    try {
      await SharePlus.instance.share(
        ShareParams(uri: Uri.parse(link), sharePositionOrigin: origin),
      );
      return false;
    } on Object catch (e) {
      if (kDebugMode) debugPrint('Comnto: the link was not shared ($e).');
    }
  }
  await Clipboard.setData(ClipboardData(text: link));
  return true;
}
