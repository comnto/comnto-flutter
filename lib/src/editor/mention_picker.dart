// The @mention picker: what is being typed after `@`, and the list of users
// to pick from; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_quill/flutter_quill.dart' show Attribute;

import '../state/mentions.dart';
import '../theming/remote.dart';
import '../theming/tokens.dart';
import 'composer_style.dart';
import 'editor_controller.dart';

/// The `@` being typed before the caret: its offset and the text after it.
@immutable
final class MentionQuery {
  const MentionQuery(this.at, this.end, this.text);

  /// The offset of the `@`.
  final int at;

  /// The caret, where the query ends.
  final int end;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is MentionQuery &&
      other.at == at &&
      other.end == end &&
      other.text == text;

  @override
  int get hashCode => Object.hash(at, end, text);
}

/// Longest query looked back for.
const _maxQuery = 50;

/// The query the caret is in, found as the web editor finds it: an `@` at the
/// start of a line or after a space, then no space up to the caret. None in
/// code, nor with a selection.
MentionQuery? mentionQueryOf(CommentEditorController controller) {
  final selection = controller.selection;
  if (!selection.isValid || !selection.isCollapsed) return null;
  final caret = selection.baseOffset;
  // Offsets as quill counts them: an embed is one character.
  final text = StringBuffer();
  for (final op in controller.document.toDelta().toList()) {
    if (text.length >= caret) break;
    final data = op.data;
    text.write(data is String ? data : '\uFFFC');
  }
  final plain = text.toString();
  if (caret > plain.length) return null;
  for (var i = caret - 1; i >= 0 && caret - i <= _maxQuery + 1; i--) {
    final c = plain.codeUnitAt(i);
    if (c == 0x40) {
      final before = i == 0 ? 0x0A : plain.codeUnitAt(i - 1);
      if (!_startsQuery(before)) return null;
      final style = controller.document.collectStyle(i, 0).attributes;
      if (style.containsKey(Attribute.inlineCode.key) ||
          style.containsKey(Attribute.codeBlock.key)) {
        return null;
      }
      return MentionQuery(i, caret, plain.substring(i + 1, caret));
    }
    if (_endsQuery(c)) return null;
  }
  return null;
}

bool _startsQuery(int c) =>
    c == 0x0A || c == 0x20 || c == 0xA0 || c == 0x2028 || c == 0x09;

bool _endsQuery(int c) =>
    c == 0x0A ||
    c == 0x20 ||
    c == 0xA0 ||
    c == 0x09 ||
    c == 0x2028 ||
    c == 0xFFFC;

/// Draws a candidate's avatar in the mention list.
typedef MentionAvatarBuilder = Widget Function(MentionCandidate candidate);

/// The users to pick from, one 56-high row each (avatar, then the name over
/// the @username), [selected] highlighted (the one Enter picks) and kept in
/// view. Built lazily: only the rows in view are built, so the avatars of
/// the others are not fetched. At most [maxRows] rows high, then it scrolls.
class MentionList extends StatefulWidget {
  const MentionList({
    super.key,
    required this.candidates,
    required this.selected,
    required this.style,
    required this.onPick,
    required this.maxRows,
    this.maxHeight = double.infinity,
    this.avatar,
  });

  final List<MentionCandidate> candidates;
  final int selected;
  final ComposerStyle style;
  final ValueChanged<MentionCandidate> onPick;

  /// How many rows show before it scrolls; a half row hints at the rest.
  final double maxRows;

  /// A cap on the height besides [maxRows].
  final double maxHeight;

  /// Null shows names only.
  final MentionAvatarBuilder? avatar;

  static const rowHeight = 56.0;
  static const avatarSize = ComntoScale.avatarComposer;

  /// Phone and sheet: four and a half rows, the half one hinting at more.
  static const sheetRows = 4.5;

  /// The dropdown at the caret.
  static const dropdownRows = 6.0;

  @override
  State<MentionList> createState() => _MentionListState();
}

class _MentionListState extends State<MentionList> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(MentionList old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls just enough to show the selected row whole.
  void _reveal() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final extent = _rowExtent(context);
    final top = widget.selected * extent;
    final bottom = top + extent;
    final view = position.viewportDimension;
    double? to;
    if (top < position.pixels) {
      to = top;
    } else if (bottom > position.pixels + view) {
      to = bottom - view;
    }
    if (to != null) {
      _scroll.jumpTo(to.clamp(0, position.maxScrollExtent));
    }
  }

  TextStyle get _nameStyle => widget.style.textStyle.copyWith(
    fontSize: ComntoScale.textLabel,
    fontWeight: widget.style.strongWeight,
    height: 1.4,
  );

  TextStyle get _usernameStyle => widget.style.textStyle.copyWith(
    fontSize: ComntoScale.textSmall,
    height: 1.4,
    color: widget.style.placeholderStyle.color,
  );

  /// 56, or taller when large text needs it.
  double _rowExtent(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final text =
        scaler.scale(ComntoScale.textLabel) * 1.4 +
        scaler.scale(ComntoScale.textSmall) * 1.4;
    final needed = text + 2 * ComntoScale.space1;
    return needed > MentionList.rowHeight ? needed : MentionList.rowHeight;
  }

  @override
  Widget build(BuildContext context) {
    final candidates = widget.candidates;
    final extent = _rowExtent(context);
    final rows = candidates.length < widget.maxRows
        ? candidates.length.toDouble()
        : widget.maxRows;
    return LayoutBuilder(
      key: const ValueKey('mention-list'),
      builder: (context, constraints) {
        var height = rows * extent;
        for (final cap in [widget.maxHeight, constraints.maxHeight]) {
          if (height > cap) height = cap;
        }
        return SizedBox(height: height, child: _list(candidates, extent));
      },
    );
  }

  Widget _list(List<MentionCandidate> candidates, double extent) =>
      ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.zero,
        itemExtent: extent,
        // Only the rows in view: an avatar out of view is not fetched.
        scrollCacheExtent: const ScrollCacheExtent.pixels(0),
        itemCount: candidates.length,
        itemBuilder: (context, i) => _row(candidates[i], i == widget.selected),
      );

  Widget _row(MentionCandidate who, bool selected) {
    final username = who.username;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('mention-${who.id}'),
        onTap: () => widget.onPick(who),
        // With a remote the arrows choose from the field, which keeps the
        // focus; a row taking it would light in the app theme's colours.
        canRequestFocus: !remoteNavigation(context),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: ComntoScale.space3,
            vertical: ComntoScale.space1,
          ),
          color: selected ? widget.style.toolbarActiveBackground : null,
          child: Row(
            spacing: ComntoScale.space2,
            children: [
              if (widget.avatar case final avatar?) avatar(who),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      // A name keeps its own direction.
                      '\u2068${who.label}\u2069',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _nameStyle,
                    ),
                    if (username != null && username.isNotEmpty)
                      Text(
                        // Always left to right, also in a right-to-left app.
                        '\u2066@$username\u2069',
                        key: const ValueKey('mention-username'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _usernameStyle,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [MentionList] in a card, for the dropdown at the caret on wide screens.
class MentionDropdown extends StatelessWidget {
  const MentionDropdown({super.key, required this.style, required this.child});

  final ComposerStyle style;
  final Widget child;

  /// Fixed: a lazy list cannot be measured for its widest name.
  static const width = 280.0;

  @override
  Widget build(BuildContext context) => Material(
    color: style.background,
    elevation: 2,
    shadowColor: const Color(0x33000000),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ComntoScale.radiusSmall),
      side: BorderSide(color: style.borderColor),
    ),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: ComntoScale.space1),
        child: child,
      ),
    ),
  );
}
