// The "N new comments" button for comments that arrived live; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';

import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/tokens.dart';
import 'comments_style.dart';

/// A small filled pill, "↑ 3 new comments", as feeds show new posts above
/// the reader instead of moving the list under them. [floating] adds a
/// shadow, for the copy that floats over the list once it has scrolled.
class NewCommentsButton extends StatelessWidget {
  const NewCommentsButton({
    super.key,
    required this.count,
    required this.style,
    required this.strings,
    required this.onTap,
    this.floating = false,
  });

  final int count;
  final CommentsStyle style;
  final ComntoStrings strings;
  final VoidCallback onTap;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final s = style;
    return Center(
      child: Material(
        color: s.primary,
        shape: s.buttonShape,
        elevation: floating ? 3 : 0,
        clipBehavior: Clip.antiAlias,
        child: RemoteFocusFill(
          fill: s.focusFill,
          onFill: s.onFocusFill,
          radius: s.buttonRadius,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ComntoScale.space4,
                  vertical: ComntoScale.space2,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: ComntoScale.space2,
                  children: [
                    CommentsIconView(
                      s.icons.newComments,
                      size: ComntoScale.iconList,
                      color: s.onPrimary,
                    ),
                    Flexible(
                      child: Text(
                        strings.newComments(count),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: s.buttonText.copyWith(color: s.onPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
