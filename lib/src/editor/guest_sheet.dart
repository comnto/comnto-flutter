// What a guest posts as: name, e-mail and "Post anonymously", asked on the
// first Post and from "Change"; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';

import '../auth/guest_details.dart';
import '../strings/strings.dart';
import '../theming/sheet.dart';

/// The server's own check is stricter (zod's `email()`); this catches the
/// usual slips before sending, and the server's refusal still comes back here.
final _emailShape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// Asks for [details]: a sheet on touch and narrow screens, a dialog on wide
/// ones with a mouse. True once confirmed, with the new details saved.
/// [forPost] labels the button Post rather than Save. [nameError] and
/// [emailError] are the server's messages about what was sent last.
Future<bool> showGuestDetailsSheet(
  BuildContext context, {
  required GuestDetails details,
  required ComntoSheetStyle style,
  required ComntoStrings strings,
  required bool forPost,
  String? nameError,
  String? emailError,
}) async {
  final dialog = !menusOpenAsSheets(context);
  final confirmed = await showComntoPanel<bool>(
    context: context,
    style: style,
    builder: (_) => GuestDetailsSheet(
      details: details,
      style: style,
      strings: strings,
      forPost: forPost,
      dialog: dialog,
      nameError: nameError,
      emailError: emailError,
    ),
  );
  return confirmed ?? false;
}

class GuestDetailsSheet extends StatefulWidget {
  const GuestDetailsSheet({
    super.key,
    required this.details,
    required this.style,
    required this.strings,
    required this.forPost,
    required this.dialog,
    this.nameError,
    this.emailError,
  });

  final GuestDetails details;
  final ComntoSheetStyle style;
  final ComntoStrings strings;
  final bool forPost;
  final bool dialog;
  final String? nameError;
  final String? emailError;

  @override
  State<GuestDetailsSheet> createState() => _GuestDetailsSheetState();
}

class _GuestDetailsSheetState extends State<GuestDetailsSheet> {
  late final GuestIdentity? _start = widget.details.saved;
  late final _name = TextEditingController(text: _start?.name);
  late final _email = TextEditingController(text: _start?.email);
  late bool _anonymous = _start?.anonymous ?? false;
  late String? _nameError = widget.nameError;
  late String? _emailError = widget.emailError;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  void _confirm() {
    final strings = widget.strings;
    final name = _name.text.trim();
    final email = _email.text.trim();
    setState(() {
      _nameError = !_anonymous && name.isEmpty
          ? strings.guestNameRequired
          : null;
      _emailError =
          !_anonymous &&
              email.isNotEmpty &&
              (email.length > maxGuestEmailLength ||
                  !_emailShape.hasMatch(email))
          ? strings.invalidEmail
          : null;
    });
    if (_nameError != null || _emailError != null) return;
    // As typed: trimmed when sent. The fields keep them for next time even
    // when posting anonymously, as the web widget does.
    widget.details.save(
      GuestIdentity(
        name: _name.text,
        email: _email.text,
        anonymous: _anonymous,
      ),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final s = widget.style;
    final locked = _anonymous;
    return ComntoSheet(
      style: s,
      title: strings.guestTitle,
      handle: !widget.dialog,
      closeLabel: widget.dialog ? strings.close : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: s.gap,
        children: [
          TextField(
            key: const ValueKey('guest-name'),
            controller: _name,
            enabled: !locked,
            autofocus: _start == null,
            maxLength: maxGuestNameLength,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
            decoration: InputDecoration(
              labelText: strings.guestName,
              errorText: _nameError,
              errorMaxLines: 3,
              counterText: '',
            ),
          ),
          TextField(
            key: const ValueKey('guest-email'),
            controller: _email,
            enabled: !locked,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textDirection: TextDirection.ltr,
            maxLength: maxGuestEmailLength,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            onChanged: (_) {
              if (_emailError != null) setState(() => _emailError = null);
            },
            onSubmitted: (_) => _confirm(),
            decoration: InputDecoration(
              labelText: strings.guestEmail,
              errorText: _emailError,
              errorMaxLines: 3,
              counterText: '',
            ),
          ),
          MergeSemantics(
            child: InkWell(
              onTap: () => setState(() => _anonymous = !_anonymous),
              child: Row(
                children: [
                  Checkbox(
                    value: _anonymous,
                    onChanged: (v) => setState(() => _anonymous = v!),
                  ),
                  Expanded(child: Text(strings.guestAnonymous)),
                ],
              ),
            ),
          ),
        ],
      ),
      actions: [
        ComntoSheetButton(
          key: const ValueKey('guest-confirm'),
          style: s,
          label: widget.forPost ? strings.composerPost : strings.save,
          onPressed: _confirm,
        ),
      ],
    );
  }
}
