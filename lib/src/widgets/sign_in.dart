// Asking a guest to sign in: the gate every action goes through, and the
// package's own sign-in sheet; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/callbacks.dart';
import '../data/client.dart';
import '../data/errors.dart';
import '../rendering/link_opener.dart';
import '../strings/strings.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';

/// Decides how a guest is asked to sign in, from the site's sign-in setting:
/// - Comnto sign-in offered (SSO off, or SSO alongside it): the package's
///   sign-in sheet, with a line saying why.
/// - SSO only, and the host gave [onSignInRequested]: the host's own
///   sign-in.
/// - SSO only, no callback: a short snackbar; there is nothing to offer.
class SignInGate {
  const SignInGate({
    required this.client,
    required this.sheetStyle,
    required this.strings,
    this.onSignInRequested,
  });

  final ComntoClient client;
  final ComntoSheetStyle sheetStyle;
  final ComntoStrings strings;
  final CommentsSignInRequestedCallback? onSignInRequested;

  /// Asks for [action]; completes when the sheet closes or the host's
  /// callback completes. False when nothing could be shown (no Scaffold for
  /// the snackbar), so the caller can say it another way.
  Future<bool> ask(BuildContext context, CommentsAuthAction action) async {
    if (!context.mounted) return false;
    if (client.isComntoSignInOffered) {
      await showSignInSheet(
        context,
        client: client,
        style: sheetStyle,
        strings: strings,
        reason: action == CommentsAuthAction.signInButton
            ? null
            : strings.signInReason(action),
      );
      return true;
    }
    final host = onSignInRequested;
    if (host != null) {
      await host(action);
      return true;
    }
    // showSnackBar asserts without a Scaffold to show it in.
    if (Scaffold.maybeOf(context) == null) return false;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(strings.signInNeeded)));
    return true;
  }
}

/// The package's sign-in: email and password (with sign-up and a link to
/// reset the password) and Google where it is supported. True when signed
/// in.
Future<bool> showSignInSheet(
  BuildContext context, {
  required ComntoClient client,
  required ComntoSheetStyle style,
  required ComntoStrings strings,
  String? reason,
}) async =>
    await showComntoSheet<bool>(
      context: context,
      style: style,
      builder: (_) => SignInSheet(
        client: client,
        style: style,
        strings: strings,
        reason: reason,
      ),
    ) ??
    false;

class SignInSheet extends StatefulWidget {
  const SignInSheet({
    super.key,
    required this.client,
    required this.style,
    required this.strings,
    this.reason,
  });

  final ComntoClient client;
  final ComntoSheetStyle style;
  final ComntoStrings strings;

  /// Why the sheet opened ("Sign in to like comments."), on top.
  final String? reason;

  @override
  State<SignInSheet> createState() => _SignInSheetState();
}

class _SignInSheetState extends State<SignInSheet> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  String? _message;
  Map<String, List<String>> _fieldErrors = const {};

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<Object?> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
      _fieldErrors = const {};
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on ComntoException catch (e) {
      _message = _describe(e);
      _fieldErrors = e.fieldErrors;
    } on Object {
      _message = widget.strings.signInFailed;
    }
    if (mounted) setState(() => _busy = false);
  }

  void _submit() {
    if (_busy) return;
    final client = widget.client;
    unawaited(
      _run(
        () => _signUp
            ? client.signUpWithEmail(
                name: _name.text,
                email: _email.text,
                password: _password.text,
              )
            : client.signInWithEmail(
                email: _email.text,
                password: _password.text,
              ),
      ),
    );
  }

  String? _describe(ComntoException e) {
    final strings = widget.strings;
    return switch (e.code) {
      ComntoErrorCode.cancelled => null,
      ComntoErrorCode.invalidCredentials => strings.signInWrongPassword,
      ComntoErrorCode.emailTaken => strings.signInEmailTaken,
      ComntoErrorCode.validationFailed => strings.errorFields,
      ComntoErrorCode.rateLimited => strings.actionRateLimited(e.retryAfter),
      ComntoErrorCode.network => strings.errorNetwork,
      ComntoErrorCode.accountNotAvailable => strings.errorAccountNotAvailable,
      _ => strings.signInFailed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.style;
    final strings = widget.strings;
    final text = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
        .copyWith(color: s.titleStyle.color);
    InputDecoration field(String label, String key) => InputDecoration(
      labelText: label,
      errorText: _fieldErrors[key]?.join('\n'),
    );
    final reason = widget.reason;
    final message = _message;
    return ComntoSheet(
      style: s,
      title: _signUp ? strings.signUpTitle : strings.signInTitle,
      closeLabel: strings.close,
      body: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: s.gap,
          children: [
            if (reason != null) Text(reason, style: text),
            if (_signUp)
              RemoteEditGate(
                builder: (_, {required locked}) => TextField(
                  readOnly: locked,
                  controller: _name,
                  enabled: !_busy,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  decoration: field(strings.signInName, 'name'),
                ),
              ),
            RemoteEditGate(
              builder: (_, {required locked}) => TextField(
                readOnly: locked,
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                // Addresses read left to right in every language.
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: field(strings.signInEmail, 'email'),
              ),
            ),
            RemoteEditGate(
              builder: (_, {required locked}) => TextField(
                readOnly: locked,
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                autofillHints: [
                  _signUp ? AutofillHints.newPassword : AutofillHints.password,
                ],
                onSubmitted: (_) => _submit(),
                decoration: field(strings.signInPassword, 'password'),
              ),
            ),
            if (message != null)
              Text(message, style: text.copyWith(color: s.danger)),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  style: _remoteStyle(context, s),
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _signUp = !_signUp;
                          _message = null;
                          _fieldErrors = const {};
                        }),
                  child: Text(
                    _signUp ? strings.signInToSignIn : strings.signInToSignUp,
                  ),
                ),
                if (!_signUp)
                  TextButton(
                    style: _remoteStyle(context, s),
                    onPressed: () =>
                        openLinkExternally(ComntoClient.passwordResetPage),
                    child: Text(strings.signInForgot),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        ComntoSheetButton(
          style: s,
          label: _signUp ? strings.signUpButton : strings.signInButton,
          busy: _busy,
          onPressed: _submit,
        ),
        if (widget.client.isGoogleSignInSupported)
          ComntoSheetButton(
            style: s,
            label: strings.signInGoogle,
            outlined: true,
            onPressed: _busy
                ? null
                : () => unawaited(_run(widget.client.signInWithGoogle)),
          ),
      ],
    );
  }
}

/// A link button's shape, and with a remote its focus fill.
ButtonStyle? _remoteStyle(BuildContext context, ComntoSheetStyle s) {
  final shape = s.linkButtonShape;
  final base = ButtonStyle(
    shape: shape == null ? null : WidgetStatePropertyAll(shape),
  );
  if (!remoteNavigation(context)) return shape == null ? null : base;
  return remoteFocusStyle(
    context,
    base,
    fill: s.focusFill,
    onFill: s.onFocusFill,
  );
}
