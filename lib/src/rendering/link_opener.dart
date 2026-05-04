// Default way to open a link from a comment; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a link tapped in a comment. Hosts can replace it.
typedef CommentLinkHandler = void Function(Uri uri);

/// Opens `uri` outside the app: the browser (a new tab on the web) or the
/// mail app. Uses `launchUrl` only, never `canLaunchUrl`, so Android needs
/// no `<queries>` entry. Failures are ignored.
void openLinkExternally(Uri uri) {
  unawaited(
    launchUrl(uri, mode: LaunchMode.externalApplication).then<void>(
      (_) {},
      onError: (Object e) {
        if (kDebugMode) debugPrint('comnto: could not open $uri: $e');
      },
    ),
  );
}
