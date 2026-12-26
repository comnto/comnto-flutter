// Account settings of a Comnto account, the web widget's profile form: avatar,
// name, email, username, password; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/client.dart';
import '../data/errors.dart';
import '../data/models.dart';
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import '../uploads/avatar_picker.dart';
import 'comment_tile.dart';
import 'comments_scope.dart';

Future<void> showAccountSheet(BuildContext context, CommentsScope scope) {
  final dialog = !menusOpenAsSheets(context);
  return showComntoPanel<void>(
    context: context,
    style: scope.style.sheetStyle,
    builder: (_) => scope.around(
      AccountSheet(client: scope.controller.client, dialog: dialog),
    ),
  );
}

/// The server's username rule, as the web widget applies it before asking.
/// (Unlike the widget it does not fold accents: Dart has no Unicode
/// normalisation, so `é` is dropped here while the server may keep an `e`.)
String normalizeUsername(String raw) {
  var value = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9._\-]+'), '')
      .replaceAll(RegExp('-+'), '-')
      .replaceAll(RegExp(r'^[._\-]+'), '')
      .replaceAll(RegExp(r'[._\-]+$'), '');
  if (value.length > 30) value = value.substring(0, 30);
  return value;
}

enum _UsernameState { idle, checking, available, error }

class AccountSheet extends StatefulWidget {
  const AccountSheet({super.key, required this.client, required this.dialog});

  final ComntoClient client;

  /// Shown in a dialog, which has a close button and no drag handle.
  final bool dialog;

  @override
  State<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<AccountSheet> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  final _usernameFocus = FocusNode();

  bool _saving = false;
  String? _message;
  bool _saved = false;
  Map<String, List<String>> _fieldErrors = const {};

  var _usernameState = _UsernameState.idle;
  String? _usernameFeedback;
  String _lastChecked = '';
  int _usernameRequest = 0;

  bool _uploading = false;
  bool _deletingAvatar = false;
  Uint8List? _preview;
  String? _avatarError;

  ComntoClient get _client => widget.client;

  // Kept from the last build: the focus listener runs outside one, possibly
  // while the sheet is closing.
  late ComntoStrings _strings;
  bool get _avatarBusy => _uploading || _deletingAvatar;

  // Both answer with the whole user; two answers landing out of order would
  // leave whichever read last.
  bool get _avatarLocked => _avatarBusy || _saving;

  @override
  void initState() {
    super.initState();
    final user = _client.currentUser.value;
    _name.text = user?.name ?? '';
    _email.text = user?.email ?? '';
    _username.text = user?.username ?? '';
    _lastChecked = _username.text;
    _username.addListener(_usernameEdited);
    _usernameFocus.addListener(() {
      if (!_usernameFocus.hasFocus) unawaited(_checkUsername());
    });
    _client.currentUser.addListener(_userChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _strings = CommentsScope.of(context).strings;
  }

  @override
  void dispose() {
    _client.currentUser.removeListener(_userChanged);
    _name.dispose();
    _email.dispose();
    _username.dispose();
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    _usernameFocus.dispose();
    super.dispose();
  }

  void _userChanged() {
    if (_client.currentUser.value == null) {
      // Signed out behind the sheet: nothing left to edit.
      if (mounted) Navigator.of(context).maybePop();
    } else if (mounted) {
      setState(() {});
    }
  }

  void _usernameEdited() {
    if (_username.text == _lastChecked ||
        _usernameState == _UsernameState.idle) {
      return;
    }
    setState(() {
      _usernameState = _UsernameState.idle;
      _usernameFeedback = null;
      _usernameRequest++;
    });
  }

  void _usernameError(String message) {
    _usernameState = _UsernameState.error;
    _usernameFeedback = message;
  }

  Future<void> _checkUsername() async {
    if (!mounted) return;
    final strings = _strings;
    final normalized = normalizeUsername(_username.text);
    _username.text = normalized;
    if (normalized.isEmpty) {
      setState(() => _usernameError(strings.accountUsernameInvalid));
      return;
    }
    if (normalized == (_client.currentUser.value?.username ?? '')) {
      setState(() {
        _usernameState = _UsernameState.idle;
        _usernameFeedback = null;
        _lastChecked = normalized;
      });
      return;
    }
    final request = ++_usernameRequest;
    setState(() {
      _lastChecked = normalized;
      _usernameState = _UsernameState.checking;
      _usernameFeedback = strings.accountUsernameChecking;
    });
    try {
      final check = await _client.checkUsername(normalized);
      if (!mounted || request != _usernameRequest) return;
      final stored = check.normalized;
      if (stored != null && stored != _username.text) {
        _lastChecked = stored;
        _username.text = stored;
      }
      setState(() {
        if (check.available) {
          _usernameState = _UsernameState.available;
          _usernameFeedback = strings.accountUsernameAvailable;
        } else {
          _usernameError(switch (check.refusal) {
            UsernameRefusal.tooShort => strings.accountUsernameTooShort,
            UsernameRefusal.invalid => strings.accountUsernameInvalid,
            _ => strings.accountUsernameTaken,
          });
        }
      });
    } on ComntoException {
      if (!mounted || request != _usernameRequest) return;
      setState(() => _usernameError(strings.accountUsernameCheckFailed));
    }
  }

  /// The web widget's checks, in its order. A message when refused.
  String? _validate(String username) {
    final strings = _strings;
    final user = _client.currentUser.value;
    final name = _name.text.trim();
    final email = _email.text.trim();
    if (name.length < 2) return strings.accountNameTooShort;
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return strings.invalidEmail;
    }
    final refusal = username.isEmpty
        ? strings.accountUsernameInvalid
        : username.length < 3
        ? strings.accountUsernameTooShort
        : null;
    if (refusal != null) {
      _usernameError(refusal);
      return refusal;
    }
    if (_usernameState == _UsernameState.checking) {
      return strings.accountUsernameChecking;
    }
    if (_usernameState == _UsernameState.error && _usernameFeedback != null) {
      return _usernameFeedback;
    }
    final changed =
        (user?.name ?? '') != name ||
        (user?.email ?? '').toLowerCase() != email.toLowerCase() ||
        (user?.username ?? '') != username;
    final newPassword = _new.text;
    if ((changed || newPassword.isNotEmpty) && _current.text.isEmpty) {
      return strings.accountCurrentPasswordRequired;
    }
    if (newPassword.isNotEmpty) {
      if (newPassword.length < 8) return strings.accountPasswordTooShort;
      if (newPassword != _confirm.text) return strings.accountPasswordMismatch;
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving || _avatarBusy) return;
    if (_usernameState == _UsernameState.checking) return;
    final username = normalizeUsername(_username.text);
    final refusal = _validate(username);
    if (refusal != null) {
      setState(() {
        _message = refusal;
        _saved = false;
        _fieldErrors = const {};
      });
      return;
    }
    _lastChecked = username;
    _username.text = username;
    setState(() {
      _saving = true;
      _message = null;
      _saved = false;
      _fieldErrors = const {};
    });
    try {
      final newPassword = _new.text;
      final user = await _client.updateProfile(
        name: _name.text.trim(),
        email: _email.text.trim().toLowerCase(),
        username: username,
        currentPassword: _current.text.isEmpty ? null : _current.text,
        newPassword: newPassword.isEmpty ? null : newPassword,
        newPasswordConfirmation: newPassword.isEmpty ? null : _confirm.text,
      );
      if (!mounted) return;
      _name.text = user.name ?? '';
      _email.text = user.email;
      _lastChecked = user.username ?? '';
      _username.text = _lastChecked;
      _current.clear();
      _new.clear();
      _confirm.clear();
      _usernameState = _UsernameState.idle;
      _usernameFeedback = null;
      _saved = true;
    } on ComntoException catch (e) {
      if (!mounted) return;
      _message = _describe(e);
      _fieldErrors = e.fieldErrors;
    }
    setState(() => _saving = false);
  }

  String _describe(ComntoException e) {
    final strings = _strings;
    switch (e.serverCode) {
      case 'current_password_required':
        return strings.accountCurrentPasswordRequired;
      case 'current_password_incorrect':
        return strings.accountCurrentPasswordIncorrect;
      case 'password_confirmation_mismatch':
        return strings.accountPasswordMismatch;
      case 'username_taken':
        _usernameError(strings.accountUsernameTaken);
        return strings.accountUsernameTaken;
      case 'username_invalid':
        _usernameError(strings.accountUsernameInvalid);
        return strings.accountUsernameInvalid;
    }
    return switch (e.code) {
      ComntoErrorCode.emailTaken => strings.accountEmailTaken,
      ComntoErrorCode.validationFailed => strings.errorFields,
      ComntoErrorCode.rateLimited => strings.actionRateLimited(e.retryAfter),
      ComntoErrorCode.network => strings.errorNetwork,
      ComntoErrorCode.accountNotAvailable => strings.errorAccountNotAvailable,
      _ => strings.accountFailed,
    };
  }

  String _describeAvatarError(ComntoException e) {
    final strings = _strings;
    return switch (e.code) {
      ComntoErrorCode.unsupportedImage => strings.accountAvatarUnsupported,
      ComntoErrorCode.imageTooLarge => strings.accountAvatarTooLarge(
        _megabytes(
          _client.siteSettings?.maxImageBytes ?? _defaultMaxImageBytes,
        ),
      ),
      ComntoErrorCode.rateLimited => strings.actionRateLimited(e.retryAfter),
      ComntoErrorCode.network => strings.errorNetwork,
      _ => strings.accountAvatarFailed,
    };
  }

  // The server's default, as in SiteSettings.
  static const _defaultMaxImageBytes = 2 * 1024 * 1024;

  static String _megabytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    return mb == mb.roundToDouble() ? '${mb.round()}' : mb.toStringAsFixed(1);
  }

  /// Picking the file is the action: the upload starts at once and the picture
  /// shows meanwhile. Save never touches it.
  Future<void> _pickAvatar() async {
    if (_avatarLocked) return;
    final strings = _strings;
    final limit = _client.siteSettings?.maxImageBytes;
    final Uint8List? bytes;
    try {
      bytes = await pickAvatarImage(maxBytes: limit ?? _defaultMaxImageBytes);
    } on ComntoException catch (e) {
      if (mounted) setState(() => _avatarError = _describeAvatarError(e));
      return;
    } on Object {
      if (mounted) setState(() => _avatarError = strings.accountAvatarFailed);
      return;
    }
    if (bytes == null || !mounted || _avatarLocked) return;
    final refusal = !isAcceptedAvatarImage(bytes)
        ? strings.accountAvatarUnsupported
        : limit != null && bytes.length > limit
        ? strings.accountAvatarTooLarge(_megabytes(limit))
        : null;
    if (refusal != null) {
      setState(() => _avatarError = refusal);
      return;
    }
    setState(() {
      _avatarError = null;
      _preview = bytes;
      _uploading = true;
    });
    try {
      await _client.uploadAvatar(bytes);
    } on ComntoException catch (e) {
      if (mounted) _avatarError = _describeAvatarError(e);
    }
    if (mounted) {
      setState(() {
        _preview = null;
        _uploading = false;
      });
    }
  }

  Future<void> _deleteAvatar() async {
    if (_avatarLocked) return;
    setState(() {
      _avatarError = null;
      _deletingAvatar = true;
    });
    try {
      await _client.deleteAvatar();
    } on ComntoException catch (e) {
      if (mounted) _avatarError = _describeAvatarError(e);
    }
    if (mounted) setState(() => _deletingAvatar = false);
  }

  @override
  Widget build(BuildContext context) {
    final scope = CommentsScope.of(context);
    final s = scope.style;
    final sheet = s.sheetStyle;
    final strings = scope.strings;
    final text = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
        .copyWith(color: s.text);
    final message = _message;
    return ComntoSheet(
      style: sheet,
      title: strings.accountSettings,
      closeLabel: widget.dialog ? strings.close : null,
      handle: !widget.dialog,
      body: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: sheet.gap,
          children: [
            _avatarRow(scope, text),
            RemoteEditGate(
              builder: (_, {required locked}) => TextField(
                readOnly: locked,
                controller: _name,
                enabled: !_saving,
                autofillHints: const [AutofillHints.name],
                textInputAction: TextInputAction.next,
                decoration: _field(
                  strings.signInName,
                  'name',
                  hint: strings.accountNamePlaceholder,
                ),
              ),
            ),
            RemoteEditGate(
              builder: (_, {required locked}) => TextField(
                readOnly: locked,
                controller: _email,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                // Addresses read left to right in every language.
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: _field(
                  strings.signInEmail,
                  'email',
                  hint: 'you@example.com',
                  hintDirection: TextDirection.ltr,
                ),
              ),
            ),
            _usernameField(scope),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Semantics(
                header: true,
                child: Text(
                  strings.accountPasswordSection,
                  style: text.copyWith(fontWeight: s.strongWeight),
                ),
              ),
            ),
            RemoteEditGate(
              builder: (_, {required locked}) => TextField(
                readOnly: locked,
                controller: _new,
                enabled: !_saving,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                decoration: _field(strings.accountNewPassword, 'new_password'),
              ),
            ),
            RemoteEditGate(
              builder: (_, {required locked}) => TextField(
                readOnly: locked,
                controller: _confirm,
                enabled: !_saving,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                decoration: _field(
                  strings.accountNewPasswordConfirm,
                  'new_password_confirmation',
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: RemoteEditGate(
                builder: (_, {required locked}) => TextField(
                  readOnly: locked,
                  controller: _current,
                  enabled: !_saving,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => unawaited(_save()),
                  decoration: _field(
                    strings.accountCurrentPassword,
                    'current_password',
                    helper: strings.accountCurrentPasswordHint,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      // Here and not in the form, so the outcome stays in view above the
      // keyboard whatever the form's scroll position.
      actions: [
        if (message != null)
          Text(message, style: text.copyWith(color: s.danger)),
        if (_saved)
          Text(strings.accountUpdated, style: text.copyWith(color: s.success)),
        ComntoSheetButton(
          style: sheet,
          label: strings.accountSave,
          busy: _saving,
          onPressed: _avatarBusy || _usernameState == _UsernameState.checking
              ? null
              : () => unawaited(_save()),
        ),
      ],
    );
  }

  InputDecoration _field(
    String label,
    String key, {
    String? hint,
    String? helper,
    TextDirection? hintDirection,
  }) => InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helper,
    helperMaxLines: 3,
    errorMaxLines: 4,
    hintTextDirection: hintDirection,
    errorText: _fieldErrors[key]?.join('\n'),
  );

  Widget _usernameField(CommentsScope scope) {
    final s = scope.style;
    final strings = _strings;
    final state = _usernameState;
    final feedback = _usernameFeedback;
    final base = _field(
      strings.accountUsername,
      'username',
      hint: strings.accountUsernamePlaceholder,
      hintDirection: TextDirection.ltr,
    );
    return RemoteEditGate(
      builder: (_, {required locked}) => TextField(
        readOnly: locked,
        controller: _username,
        focusNode: _usernameFocus,
        enabled: !_saving,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: 30,
        textDirection: TextDirection.ltr,
        autofillHints: const [AutofillHints.username],
        textInputAction: TextInputAction.next,
        decoration: base.copyWith(
          counterText: '',
          errorText: state == _UsernameState.error ? feedback : base.errorText,
          helperText: state == _UsernameState.error ? null : feedback,
          helperStyle: state == _UsernameState.available
              ? TextStyle(color: s.success)
              : null,
          suffixIcon: switch (state) {
            _UsernameState.idle => null,
            _UsernameState.checking => Padding(
              padding: const EdgeInsets.all(ComntoScale.space3),
              child: SizedBox.square(
                dimension: ComntoScale.iconMenu,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: s.textMuted,
                ),
              ),
            ),
            _UsernameState.available => Padding(
              padding: const EdgeInsets.all(ComntoScale.space3),
              child: CommentsIconView(
                s.icons.done,
                size: ComntoScale.iconMenu,
                color: s.success,
              ),
            ),
            _UsernameState.error => Padding(
              padding: const EdgeInsets.all(ComntoScale.space3),
              child: CommentsIconView(
                s.icons.close,
                size: ComntoScale.iconMenu,
                color: s.danger,
              ),
            ),
          },
        ),
      ),
    );
  }

  Widget _avatarRow(CommentsScope scope, TextStyle text) {
    final s = scope.style;
    final strings = scope.strings;
    final user = _client.currentUser.value;
    final preview = _preview;
    final hasAvatar =
        user?.mediumAvatarUrl != null || user?.smallAvatarUrl != null;
    const size = ComntoScale.avatarLarge;
    final error = _avatarError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ComntoScale.space1,
      children: [
        Row(
          spacing: ComntoScale.space2,
          children: [
            SizedBox.square(
              dimension: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(
                    opacity: _avatarBusy ? 0.5 : 1,
                    child: preview != null
                        ? ClipOval(
                            child: Image.memory(
                              preview,
                              width: size,
                              height: size,
                              fit: BoxFit.cover,
                              excludeFromSemantics: true,
                            ),
                          )
                        : userAvatar(user, size, medium: true),
                  ),
                  if (_avatarBusy)
                    SizedBox.square(
                      dimension: ComntoScale.iconMenu,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: s.link,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    style: remoteFocusStyle(
                      context,
                      TextButton.styleFrom(
                        foregroundColor: s.link,
                        shape: s.linkButtonShape,
                      ),
                      fill: s.focusFill,
                      onFill: s.onFocusFill,
                    ),
                    onPressed: _avatarLocked
                        ? null
                        : () => unawaited(_pickAvatar()),
                    child: Text(
                      _uploading
                          ? strings.accountUploading
                          : strings.accountChangeAvatar,
                    ),
                  ),
                  if (hasAvatar)
                    TextButton(
                      style: remoteFocusStyle(
                        context,
                        TextButton.styleFrom(
                          foregroundColor: s.danger,
                          shape: s.linkButtonShape,
                        ),
                        fill: s.focusFill,
                        onFill: s.onFocusFill,
                      ),
                      onPressed: _avatarLocked
                          ? null
                          : () => unawaited(_deleteAvatar()),
                      child: Text(
                        _deletingAvatar
                            ? strings.accountDeletingAvatar
                            : strings.accountDeleteAvatar,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (error != null)
          Text(error, style: text.merge(s.metaText).copyWith(color: s.danger)),
      ],
    );
  }
}
