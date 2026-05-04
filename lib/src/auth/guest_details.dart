// What a guest posts as, remembered between app runs; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The longest guest name the server takes (UTF-16 units, trimmed).
const maxGuestNameLength = 100;

/// The longest guest e-mail the server takes.
const maxGuestEmailLength = 100;

/// A guest's name, e-mail and whether they post anonymously.
@immutable
final class GuestIdentity {
  const GuestIdentity({
    this.name = '',
    this.email = '',
    this.anonymous = false,
  });

  final String name;
  final String email;
  final bool anonymous;

  @override
  bool operator ==(Object other) =>
      other is GuestIdentity &&
      other.name == name &&
      other.email == email &&
      other.anonymous == anonymous;

  @override
  int get hashCode => Object.hash(name, email, anonymous);
}

/// Where [GuestDetails] keeps them.
abstract interface class GuestDetailsStore {
  Future<GuestIdentity?> read();
  Future<void> write(GuestIdentity value);
  Future<void> clear();
}

/// The platform's secure storage, as the session tokens. One key for every
/// site, as the web widget keeps them for every site it is embedded on.
final class SecureGuestDetailsStore implements GuestDetailsStore {
  const SecureGuestDetailsStore({this.key = 'comnto.guest'});

  final String key;

  static const _storage = FlutterSecureStorage();

  @override
  Future<GuestIdentity?> read() async {
    final raw = await _storage.read(key: key);
    if (raw == null) return null;
    try {
      return switch (jsonDecode(raw)) {
        {'name': final String name} && final Map<String, Object?> json =>
          GuestIdentity(
            name: clampGuestName(name),
            email: json['email'] is String ? json['email']! as String : '',
            anonymous: json['anonymous'] == true,
          ),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(GuestIdentity value) => _storage.write(
    key: key,
    value: jsonEncode({
      'name': value.name,
      'email': value.email,
      'anonymous': value.anonymous,
    }),
  );

  @override
  Future<void> clear() => _storage.delete(key: key);
}

/// [value] cut to [maxGuestNameLength] without splitting a surrogate pair,
/// for a name that did not come through the field.
String clampGuestName(String value) {
  if (value.length <= maxGuestNameLength) return value;
  var end = maxGuestNameLength;
  final last = value.codeUnitAt(end - 1);
  if (last >= 0xd800 && last <= 0xdbff) end--;
  return value.substring(0, end);
}

/// The guest details of one client: null until the guest has confirmed them
/// once (in this run, or a run before). A failing store never breaks posting:
/// the details then live for this run only.
class GuestDetails extends ChangeNotifier {
  GuestDetails(this._store) {
    ready = _load();
  }

  final GuestDetailsStore _store;
  GuestIdentity? _saved;

  /// Moves on every save and clear, so a slow first read cannot undo them.
  int _version = 0;

  /// Completes once the stored details have been read.
  late final Future<void> ready;

  GuestIdentity? get saved => _saved;

  Future<void> _load() async {
    final version = _version;
    try {
      final stored = await _store.read();
      if (version != _version || stored == null) return;
      _saved = stored;
      notifyListeners();
    } on Object catch (e) {
      _report('read', e);
    }
  }

  void save(GuestIdentity value) {
    _version++;
    if (value == _saved) return;
    _saved = value;
    notifyListeners();
    unawaited(_guard('write', () => _store.write(value)));
  }

  /// Forgets them, here and in the store (a user signed in).
  void clear() {
    _version++;
    unawaited(_guard('clear', _store.clear));
    if (_saved == null) return;
    _saved = null;
    notifyListeners();
  }

  Future<void> _guard(String what, Future<void> Function() body) async {
    try {
      await body();
    } on Object catch (e) {
      _report(what, e);
    }
  }

  void _report(String what, Object e) {
    if (kDebugMode)
      debugPrint('Comnto: guest details store $what failed ($e).');
  }
}
