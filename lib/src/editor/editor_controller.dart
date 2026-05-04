// The composer's quill controller: line direction, allowed formats, link
// autoformat and plain-text paste; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';

import '../data/models.dart' show EditorTool;
import '../rendering/bidi.dart';
import '../rendering/comment_body.dart' show CommentTextDirection;
import 'quill_codec.dart';

/// A [QuillController] for comments.
///
/// - Every line's direction is recomputed after every change, by the rule
///   the renderer uses: in `auto`, the first strong character outside links
///   and inline code, else the fallback (the ambient direction); a
///   code-block line always takes its own first strong character (so code
///   keeps its punctuation whatever the host forces), else its block's,
///   else the fallback.
///   Quill reads a line's `direction: rtl`
///   as "the opposite of the ambient direction", so the pass writes it on
///   the lines whose direction differs from the fallback. It is editor-only
///   and never sent.
/// - Only formats the server stores can be applied, minus the disabled tools
///   (quill's keyboard shortcuts included).
/// - Link autoformat stays within this controller. Quill's own rules are one
///   process-wide list (they would reach a host app's quill editors too), so
///   they are left alone: quill links a typed `http(s)://` address itself,
///   this controller also links `www.` addresses, and strips links after
///   each edit while the site disables them.
/// - Paste is plain text only.
class CommentEditorController extends QuillController {
  CommentEditorController({
    Document? document,
    this._direction = CommentTextDirection.auto,
    this._fallback = TextDirection.ltr,
    this._disabledTools = const {},
  }) : super(
         document: _withDirections(
           document ?? Document(),
           _direction,
           _fallback,
         ),
         // A loaded comment (an edit) puts the cursor after its last
         // character, as messaging apps do.
         selection: TextSelection.collapsed(
           offset: document == null ? 0 : document.length - 1,
         ),
       );

  /// Loading a document is not an undo step.
  static Document _withDirections(
    Document document,
    CommentTextDirection direction,
    TextDirection fallback,
  ) {
    final change = directionChange(document, direction, fallback);
    if (change.isNotEmpty) document.compose(change, ChangeSource.silent);
    document.history.clear();
    return document;
  }

  CommentTextDirection _direction;
  TextDirection _fallback;
  Set<EditorTool> _disabledTools;

  Set<EditorTool> get disabledTools => _disabledTools;

  /// The ambient direction: neutral lines take it, and quill's
  /// `direction: rtl` means the opposite of it.
  TextDirection get fallback => _fallback;

  /// Updates the settings that decide directions and allowed formats.
  /// Returns whether line directions changed. The change is not an undo
  /// step.
  ///
  /// With [notify] false listeners are not told, for use during a build:
  /// the editor built after it reads the new directions. Call [refresh]
  /// after the frame.
  bool configure({
    CommentTextDirection? direction,
    TextDirection? fallback,
    Set<EditorTool>? disabledTools,
    bool notify = true,
  }) {
    final newlyOff = disabledTools?.difference(_disabledTools) ?? const {};
    _disabledTools = disabledTools ?? _disabledTools;
    _direction = direction ?? _direction;
    _fallback = fallback ?? _fallback;
    final stripped = newlyOff.isNotEmpty && _stripFormats(newlyOff);
    final changed = _applyDirections(record: false) || stripped;
    if (changed && notify) notifyListeners();
    return changed;
  }

  void refresh() => notifyListeners();

  bool isToolEnabled(EditorTool tool) => !_disabledTools.contains(tool);

  /// The direction of the line holding [offset].
  TextDirection directionAt(int offset) {
    final line = document.queryChild(offset).node;
    return line is Line ? lineDirection(line) : _fallback;
  }

  TextDirection lineDirection(Line line) =>
      lineDirectionOf(line, _direction, _fallback);

  @override
  void replaceText(
    int index,
    int len,
    Object? data,
    TextSelection? textSelection, {
    bool ignoreFocus = false,
    bool shouldNotifyListeners = true,
  }) {
    // Backspace at the start of a line under an image, or Delete at the end
    // of a line above one, takes the image, as in the web editor, rather
    // than bringing the text onto the image's line.
    if (data == '' && len == 1 && _isLineEnd(index)) {
      final backspace = selection.isCollapsed && selection.start == index + 1;
      if (backspace && _imageLineEndingAt(index) && !_lineEmptyAt(index + 1)) {
        index -= 1;
        len = 2;
        textSelection = TextSelection.collapsed(offset: index);
      } else if (!backspace &&
          _imageLineStartingAt(index + 1) &&
          !_lineEmptyAt(index)) {
        len = 2;
        textSelection = TextSelection.collapsed(offset: index);
      }
    }
    final carrySpoiler =
        data is String &&
        data.isNotEmpty &&
        !data.contains('\n') &&
        !toggledStyle.attributes.containsKey(spoilerKey) &&
        _spoilerContinues(index, len);
    super.replaceText(
      index,
      len,
      data,
      textSelection,
      ignoreFocus: ignoreFocus,
    );
    var changed = false;
    if (carrySpoiler && isToolEnabled(EditorTool.spoiler)) {
      document.format(index, data.length, spoilerAttribute);
      changed = true;
    }
    if ((data == ' ' || data == '\n') && isToolEnabled(EditorTool.link)) {
      if (_linkTypedAddress(index)) changed = true;
    }
    if (_afterEdit()) changed = true;
    if (changed) notifyListeners();
  }

  @override
  void formatText(
    int index,
    int len,
    Attribute<dynamic>? attribute, {
    bool shouldNotifyListeners = true,
  }) {
    if (attribute == null || !_allows(attribute)) return;
    super.formatText(index, len, attribute);
    if (_afterEdit()) notifyListeners();
  }

  @override
  void compose(Delta delta, TextSelection textSelection, ChangeSource source) {
    super.compose(delta, textSelection, source);
    if (source != ChangeSource.silent && _afterEdit()) notifyListeners();
  }

  // Undo and redo restore lines with the directions they had; this only
  // matters when the fallback changed in between.
  @override
  void undo() {
    super.undo();
    if (_applyDirections(record: false)) notifyListeners();
  }

  @override
  void redo() {
    super.redo();
    if (_applyDirections(record: false)) notifyListeners();
  }

  /// Empties the editor, history included.
  @override
  void clear() {
    super.clear();
    document.history.clear();
  }

  /// Plain text only, normalised. Quill's own paste would try HTML,
  /// Markdown and images first (through its native clipboard bridge); this
  /// override is the editor's only paste path (keyboard and menu), so its
  /// clipboard settings are never read.
  @override
  Future<bool> clipboardPaste({void Function()? updateEditor}) async {
    if (readOnly || !selection.isValid) return true;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = plainPasteText(data?.text ?? '');
    if (text.isEmpty) return true;
    final start = selection.start;
    replaceText(
      start,
      selection.end - start,
      text,
      TextSelection.collapsed(offset: start + text.length),
    );
    updateEditor?.call();
    return true;
  }

  /// Whether text typed at [index] (replacing [len] characters) carries on
  /// a spoiler, as typing carries on bold.
  ///
  /// Quill's rule that carries inline styles to typed text only knows its
  /// own attribute keys, so it drops `spoiler` after the first character;
  /// this mirrors that rule for the spoiler: the replaced text's first
  /// character, else the one before the caret, else (at a line start) the
  /// one after it, else on an empty line the end of the line above.
  bool _spoilerContinues(int index, int len) {
    final ops = document.toDelta().toList();
    // The character at [offset] and whether it is in a spoiler; null past
    // the ends and for images.
    (String, bool)? at(int offset) {
      if (offset < 0) return null;
      var start = 0;
      for (final op in ops) {
        final length = op.length!;
        if (offset < start + length) {
          final data = op.data;
          if (data is! String) return null;
          return (data[offset - start], op.attributes?[spoilerKey] == true);
        }
        start += length;
      }
      return null;
    }

    bool spoiler((String, bool)? c) => c != null && c.$2;
    bool text((String, bool)? c) => c != null && c.$1 != '\n';

    if (len > 0) return spoiler(at(index));
    final before = at(index - 1);
    if (text(before)) return spoiler(before);
    final after = at(index);
    if (text(after)) return spoiler(after);
    // An empty line (between two line ends) takes the line above.
    if (before != null) return spoiler(at(index - 2));
    return false;
  }

  bool _allows(Attribute<dynamic> attribute) {
    final unset = attribute.value == null;
    final EditorTool tool;
    switch (attribute.key) {
      case 'bold':
        tool = EditorTool.bold;
      case 'italic':
        tool = EditorTool.italic;
      case 'underline':
        tool = EditorTool.underline;
      case 'strike':
        tool = EditorTool.strike;
      case 'code':
        tool = EditorTool.code;
      case 'link':
        tool = EditorTool.link;
      case spoilerKey:
        tool = EditorTool.spoiler;
      case 'code-block':
        tool = EditorTool.codeBlock;
      default:
        // Headings, lists, indentation, colours, and the line direction
        // that only the direction pass writes.
        return false;
    }
    return unset || isToolEnabled(tool);
  }

  /// Links a `www.` address just before [index] (where a space or line
  /// break was typed); quill itself links only addresses with a scheme.
  /// Returns whether it did.
  bool _linkTypedAddress(int index) {
    final before = document.toPlainText().substring(0, index);
    final word = _typedAddress.firstMatch(before)?[1];
    if (word == null) return false;
    final start = index - word.length;
    final style = document.collectStyle(start, word.length);
    if (style.attributes.containsKey(Attribute.link.key) ||
        style.attributes.containsKey(Attribute.inlineCode.key)) {
      return false;
    }
    document.format(start, word.length, LinkAttribute('https://$word'));
    return true;
  }

  /// Strips links while they are disabled, then sets line directions.
  /// Composed right after the edit, so it joins the edit's undo step
  /// (quill merges changes within 400 ms).
  bool _afterEdit() {
    var changed = false;
    if (!isToolEnabled(EditorTool.link)) {
      final strip = formatRemoval(document, {Attribute.link.key});
      if (strip.isNotEmpty) {
        document.compose(strip, ChangeSource.local);
        changed = true;
      }
    }
    if (_keepImagesApart()) changed = true;
    return _applyDirections(record: true) || changed;
  }

  static bool _isImage(Node? node) =>
      node is Embed &&
      (node.value.type == imageEmbed || node.value.type == uploadEmbed);

  bool _isLineEnd(int offset) {
    if (offset >= document.length - 1) return false;
    final line = _lineAt(offset);
    return line != null && offset == line.documentOffset + line.length - 1;
  }

  Line? _lineAt(int offset) {
    final node = document.queryChild(offset).node;
    return node is Line ? node : null;
  }

  bool _imageOnly(Line? line) =>
      line != null && line.childCount == 1 && _isImage(line.children.single);

  /// Whether the line whose break is at [offset] holds an image alone.
  bool _imageLineEndingAt(int offset) =>
      offset > 0 && _imageOnly(_lineAt(offset - 1));

  bool _imageLineStartingAt(int offset) =>
      offset < document.length && _imageOnly(_lineAt(offset));

  bool _lineEmptyAt(int offset) => (_lineAt(offset)?.length ?? 1) <= 1;

  /// An image is always alone on its line, as in the web editor (where it
  /// shows as a block): anything typed, pasted or restored beside it goes
  /// onto a line of its own. Quill shows an embed at full width only when
  /// it is alone on its line.
  bool _keepImagesApart() {
    final breaks = <int>[];
    for (final block in document.root.children) {
      final lines = block is Block
          ? block.children.whereType<Line>()
          : [block as Line];
      for (final line in lines) {
        if (line.childCount < 2) continue;
        final children = line.children.toList();
        for (var i = 0; i < children.length; i++) {
          if (!_isImage(children[i])) continue;
          final at = children[i].documentOffset;
          if (i > 0 && (breaks.isEmpty || breaks.last != at)) breaks.add(at);
          if (i < children.length - 1) breaks.add(at + 1);
        }
      }
    }
    if (breaks.isEmpty) return false;
    final change = Delta();
    var done = 0;
    for (final at in breaks) {
      change
        ..retain(at - done)
        ..insert('\n');
      done = at;
    }
    document.compose(change, ChangeSource.local);
    int moved(int offset) => offset + breaks.where((at) => at < offset).length;
    final s = selection;
    if (s.isValid) {
      updateSelection(
        s.copyWith(
          baseOffset: moved(s.baseOffset),
          extentOffset: moved(s.extentOffset),
        ),
        ChangeSource.local,
      );
    }
    return true;
  }

  /// A tool switched off with a draft under way: its marks go and their text
  /// stays, which is what the server would do on posting.
  bool _stripFormats(Set<EditorTool> tools) {
    final change = formatRemoval(document, {
      for (final tool in tools) ?_formatKey(tool),
    });
    if (change.isEmpty) return false;
    final history = document.history;
    final ignored = history.ignoreChange;
    history.ignoreChange = true;
    document.compose(change, ChangeSource.silent);
    history.ignoreChange = ignored;
    return true;
  }

  bool _applyDirections({required bool record}) {
    final change = directionChange(document, _direction, _fallback);
    if (change.isEmpty) return false;
    final history = document.history;
    final ignored = history.ignoreChange;
    if (!record) history.ignoreChange = true;
    document.compose(change, ChangeSource.local);
    history.ignoreChange = ignored;
    return true;
  }
}

final _typedAddress = RegExp(r'(?:^|\s)(www\.[^\s/$.?#].\S*)$');

/// A line's direction: a code-block line by its own first strong
/// character, else its block's first, else [fallback]; otherwise the host setting, where `auto` is the first strong character outside links and
/// inline code (the renderer's rule), else [fallback].
TextDirection lineDirectionOf(
  Line line,
  CommentTextDirection direction,
  TextDirection fallback,
) {
  if (line.style.attributes.containsKey(Attribute.codeBlock.key)) {
    // A line with no letters (`}`) follows the block's first line that has
    // one, as in the renderer.
    final block = line.parent;
    return _firstStrong(line) ??
        (block is Block
            ? block.children
                  .whereType<Line>()
                  .map(_firstStrong)
                  .nonNulls
                  .firstOrNull
            : null) ??
        fallback;
  }
  return switch (direction) {
    CommentTextDirection.rtl => TextDirection.rtl,
    CommentTextDirection.ltr => TextDirection.ltr,
    CommentTextDirection.auto => _firstStrong(line) ?? fallback,
  };
}

/// A retain-only change setting `direction: rtl` on every line whose
/// direction differs from [fallback] and removing it from the others;
/// empty when all are right. Quill lays lines out with `TextAlign.start`,
/// so no alignment attribute is needed.
Delta directionChange(
  Document document,
  CommentTextDirection direction,
  TextDirection fallback,
) {
  final change = Delta();
  var cursor = 0;
  for (final line in _lines(document)) {
    final flip = lineDirectionOf(line, direction, fallback) != fallback;
    final has =
        line.style.attributes[Attribute.direction.key]?.value ==
        Attribute.rtl.value;
    if (flip == has) continue;
    final newline = line.documentOffset + line.length - 1;
    change
      ..retain(newline - cursor)
      ..retain(1, {Attribute.direction.key: flip ? Attribute.rtl.value : null});
    cursor = newline + 1;
  }
  return change;
}

/// A retain-only change removing the formats [keys]; empty when there is none.
Delta formatRemoval(Document document, Set<String> keys) {
  final change = Delta();
  var at = 0;
  var cursor = 0;
  for (final op in document.toDelta().toList()) {
    final length = op.length!;
    final found = {
      for (final key in keys)
        if (op.attributes?.containsKey(key) ?? false) key: null,
    };
    if (found.isNotEmpty) {
      change
        ..retain(at - cursor)
        ..retain(length, found);
      cursor = at + length;
    }
    at += length;
  }
  return change;
}

/// The format each editor tool applies.
String? _formatKey(EditorTool tool) => switch (tool) {
  EditorTool.bold => Attribute.bold.key,
  EditorTool.italic => Attribute.italic.key,
  EditorTool.underline => Attribute.underline.key,
  EditorTool.strike => Attribute.strikeThrough.key,
  EditorTool.code => Attribute.inlineCode.key,
  EditorTool.codeBlock => Attribute.codeBlock.key,
  EditorTool.link => Attribute.link.key,
  EditorTool.spoiler => spoilerKey,
  EditorTool.unknown => null,
};

TextDirection? _firstStrong(Line line) {
  for (final leaf in line.children) {
    if (leaf is! QuillText) continue;
    final attributes = leaf.style.attributes;
    if (attributes.containsKey(Attribute.link.key) ||
        attributes.containsKey(Attribute.inlineCode.key)) {
      continue;
    }
    final direction = firstStrongDirection(leaf.value);
    if (direction != null) return direction;
  }
  return null;
}

Iterable<Line> _lines(Document document) sync* {
  for (final node in document.root.children) {
    if (node is Line) {
      yield node;
    } else if (node is Block) {
      yield* node.children.whereType<Line>();
    }
  }
}

String plainPasteText(String text) => text
    .replaceAll('\r\n', '\n')
    .replaceAll(RegExp(r'[\r\u2028\u2029]'), '\n')
    .replaceAll(RegExp(r'[\x00-\x08\x0B-\x1F\x7F]'), '');
