// Adding, editing and removing a link in the composer; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show Attribute, ChangeSource, LinkAttribute;

import '../strings/strings.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import 'composer_style.dart';
import 'editor_controller.dart';

/// The server's limit on an `href`.
const maxHrefLength = 1000;

enum LinkProblem { invalid, tooLong }

/// The href for what the user typed, or the problem with it.
///
/// Only http, https and mailto are accepted, as the server accepts. With no
/// scheme, an e-mail address gets `mailto:` and anything else `https://`.
({String? href, LinkProblem? problem}) resolveLinkHref(String input) {
  const invalid = (href: null, problem: LinkProblem.invalid);
  final value = input.trim();
  if (value.isEmpty || value.contains(RegExp(r'\s'))) return invalid;

  String href;
  final scheme = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*):').firstMatch(value);
  // `example.com:8080` and `localhost:3000` are a host and a port.
  final hasScheme =
      scheme != null &&
      !scheme[1]!.contains('.') &&
      scheme[1]!.toLowerCase() != 'localhost';
  if (hasScheme) {
    href = value;
  } else if (RegExp(r'^[^@/:]+@[^@/:]+\.[^@/:]+$').hasMatch(value)) {
    href = 'mailto:$value';
  } else {
    href = 'https://$value';
  }

  final uri = Uri.tryParse(href);
  final ok = switch (uri?.scheme.toLowerCase()) {
    'http' || 'https' => uri!.host.isNotEmpty,
    'mailto' => uri!.path.isNotEmpty,
    _ => false,
  };
  if (!ok) return invalid;
  if (href.length > maxHrefLength) {
    return (href: null, problem: LinkProblem.tooLong);
  }
  return (href: href, problem: null);
}

/// The whole link around the selection, when the selection is in one.
({TextRange range, String href})? linkAt(CommentEditorController controller) {
  final selection = controller.selection;
  // A caret just after a link counts as in it: the style of the character
  // before the caret (quill's selection style reads the one after it).
  final probe = selection.isCollapsed && selection.start > 0
      ? selection.start - 1
      : selection.start;
  final href = controller.document
      .collectStyle(probe, selection.isCollapsed ? 1 : selection.end - probe)
      .attributes[Attribute.link.key]
      ?.value;
  if (href is! String) return null;

  var start = 0;
  int? from;
  int? to;
  for (final op in controller.document.toDelta().toList()) {
    final end = start + op.length!;
    final linked = op.attributes?[Attribute.link.key] == href;
    if (linked) {
      from ??= start;
      to = end;
    } else if (from != null && to! > probe) {
      break;
    } else {
      from = null;
    }
    start = end;
  }
  if (from == null || to == null || from > probe || to <= probe) return null;
  return (range: TextRange(start: from, end: to), href: href);
}

/// Opens the link sheet for the selection: add a link, or edit or remove
/// the one the selection is in. The text defaults to the selected text, or
/// to the address when nothing is selected.
Future<void> editLink(
  BuildContext context, {
  required CommentEditorController controller,
  required ComposerStyle style,
  required ComntoStrings strings,
  FocusNode? editorFocus,
}) async {
  final existing = linkAt(controller);
  final range = existing?.range ?? controller.selection;
  final plain = controller.document.toPlainText();
  final selected = plain.substring(range.start, range.end);
  // Text spanning lines or images is linked as it is, not retyped.
  final textEditable = !selected.contains(RegExp(r'[\n\uFFFC]'));

  final result = await showComntoSheet<_LinkResult>(
    context: context,
    style: style.sheetStyle,
    builder: (_) => _LinkSheet(
      initialHref: existing?.href ?? '',
      initialText: textEditable ? selected : null,
      editing: existing != null,
      style: style,
      strings: strings,
    ),
  );
  if (result == null) {
    editorFocus?.requestFocus();
    return;
  }
  applyLink(
    controller,
    range: TextRange(start: range.start, end: range.end),
    href: result.href,
    text: textEditable ? result.text : null,
  );
  editorFocus?.requestFocus();
}

/// Links [range] to [href], replacing its text with [text] when given and
/// different; a null [href] removes the link. Leaves the caret after it.
void applyLink(
  CommentEditorController controller, {
  required TextRange range,
  required String? href,
  String? text,
}) {
  if (href == null) {
    controller.formatText(
      range.start,
      range.end - range.start,
      Attribute.clone(Attribute.link, null),
    );
    return;
  }
  final current = controller.document.toPlainText().substring(
    range.start,
    range.end,
  );
  var length = range.end - range.start;
  final replacement = (text == null || text.trim().isEmpty)
      ? (length == 0 ? href : null)
      : (text == current ? null : text);
  if (replacement != null) {
    controller.replaceText(
      range.start,
      length,
      replacement,
      TextSelection.collapsed(offset: range.start + replacement.length),
    );
    length = replacement.length;
  }
  controller.formatText(range.start, length, LinkAttribute(href));
  controller.updateSelection(
    TextSelection.collapsed(offset: range.start + length),
    ChangeSource.local,
  );
}

final class _LinkResult {
  const _LinkResult(this.href, this.text);

  /// Null to remove the link.
  final String? href;
  final String? text;
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({
    required this.initialHref,
    required this.initialText,
    required this.editing,
    required this.style,
    required this.strings,
  });

  final String initialHref;

  /// Null when the text cannot be changed here.
  final String? initialText;
  final bool editing;
  final ComposerStyle style;
  final ComntoStrings strings;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  late final _href = TextEditingController(text: widget.initialHref);
  late final _text = TextEditingController(text: widget.initialText);
  String? _error;

  @override
  void dispose() {
    _href.dispose();
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final s = widget.strings;
    if (_href.text.trim().isEmpty && widget.editing) {
      Navigator.of(context).pop(const _LinkResult(null, null));
      return;
    }
    final resolved = resolveLinkHref(_href.text);
    if (resolved.href == null) {
      setState(
        () => _error = resolved.problem == LinkProblem.tooLong
            ? s.linkTooLong(_href.text.trim(), maxHrefLength)
            : s.linkInvalid(_href.text.trim()),
      );
      return;
    }
    Navigator.of(context).pop(
      _LinkResult(
        resolved.href,
        widget.initialText == null ? null : _text.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final sheet = widget.style.sheetStyle;
    return ComntoSheet(
      style: sheet,
      title: widget.editing ? s.linkEdit : s.linkAdd,
      closeLabel: s.cancel,
      body: Padding(
        // Room for the first field's floating label.
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: sheet.gap,
          children: [
            RemoteEditGate(
              builder: (_, {required locked}) => TextField(
                readOnly: locked,
                controller: _href,
                autofocus: true,
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableSuggestions: false,
                // Addresses read left to right, in any language.
                textDirection: TextDirection.ltr,
                textInputAction: widget.initialText == null
                    ? TextInputAction.done
                    : TextInputAction.next,
                onSubmitted: widget.initialText == null ? (_) => _save() : null,
                decoration: InputDecoration(
                  labelText: s.linkUrl,
                  hintText: 'https://',
                  // The hint follows the ambient direction unless told, and
                  // "https://" would read "//:https" in RTL.
                  hintTextDirection: TextDirection.ltr,
                  errorText: _error,
                  errorMaxLines: 3,
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
            ),
            if (widget.initialText != null)
              RemoteEditGate(
                builder: (_, {required locked}) => TextField(
                  readOnly: locked,
                  controller: _text,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    labelText: s.linkText,
                    hintText: s.linkTextHint,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        ComntoSheetButton(style: sheet, label: s.save, onPressed: _save),
        if (widget.editing)
          ComntoSheetButton(
            style: sheet,
            label: s.remove,
            danger: true,
            onPressed: () =>
                Navigator.of(context).pop(const _LinkResult(null, null)),
          ),
      ],
    );
  }
}
