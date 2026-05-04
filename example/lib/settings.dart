import 'dart:convert';

import 'package:comnto/comnto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'languages.dart';
import 'sso_test_token.dart';

/// Defaults read from `config/local.json` (git-ignored; copy
/// `config/local.example.json`). Missing file or keys leave them empty.
class ConfigDefaults {
  const ConfigDefaults({this.siteKey = '', this.topic = ''});

  final String siteKey;
  final String topic;

  static Future<ConfigDefaults> load(AssetBundle bundle) async {
    try {
      final json = jsonDecode(await bundle.loadString('config/local.json'));
      if (json is! Map<String, Object?>) return const ConfigDefaults();
      String read(String key) => (json[key] as String?)?.trim() ?? '';
      return ConfigDefaults(siteKey: read('site_key'), topic: read('topic'));
    } catch (e) {
      debugPrint('config/local.json not loaded: $e');
      return const ConfigDefaults();
    }
  }
}

/// The app's settings, stored on the device. Values saved on the settings
/// screen win over the config file's defaults.
class ExampleSettings extends ChangeNotifier {
  ExampleSettings._(this._prefs, this.defaults, this.ssoTest);

  final SharedPreferences _prefs;
  final ConfigDefaults defaults;

  /// TEST ONLY; see [SsoTestConfig].
  final SsoTestConfig ssoTest;

  static const _languageKey = 'language';
  static const _legacyArabicKey = 'arabic';
  static const _textDirectionKey = 'text_direction';

  static Future<ExampleSettings> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(_languageKey) &&
        prefs.containsKey(_legacyArabicKey)) {
      final wasArabic = prefs.getBool(_legacyArabicKey) ?? false;
      await prefs.setString(_languageKey, wasArabic ? 'ar' : 'en');
      await prefs.remove(_legacyArabicKey);
    }
    return ExampleSettings._(
      prefs,
      await ConfigDefaults.load(assets),
      await SsoTestConfig.load(assets),
    );
  }

  String get siteKey => _prefs.getString('site_key') ?? defaults.siteKey;
  String get topic => _prefs.getString('topic') ?? defaults.topic;

  /// The page the topic belongs to: optional, sent when the topic is created;
  /// the address also enables "Share" in the comment menu.
  String get topicUrl => _prefs.getString('topic_url') ?? '';
  String get topicTitle => _prefs.getString('topic_title') ?? '';
  String get topicDescription => _prefs.getString('topic_description') ?? '';

  Future<void> setTopicPage({
    required String url,
    required String title,
    required String description,
  }) async {
    await _prefs.setString('topic_url', url.trim());
    await _prefs.setString('topic_title', title.trim());
    await _prefs.setString('topic_description', description.trim());
    notifyListeners();
  }

  /// The selected app language; defaults to English when nothing is saved.
  AppLanguage get language => languageForCode(_prefs.getString(_languageKey));

  /// The comments' `direction`; `auto` lets the language and paragraph decide.
  CommentTextDirection get textDirection =>
      switch (_prefs.getString(_textDirectionKey)) {
        'rtl' => CommentTextDirection.rtl,
        'ltr' => CommentTextDirection.ltr,
        _ => CommentTextDirection.auto,
      };

  bool get dark => _prefs.getBool('dark') ?? false;

  /// The comments' `showSignInButton`: null follows the site's settings.
  bool? get showSignInButton => _prefs.getBool('show_sign_in_button');

  Future<void> setShowSignInButton(bool? value) async {
    if (value == null) {
      await _prefs.remove('show_sign_in_button');
    } else {
      await _prefs.setBool('show_sign_in_button', value);
    }
    notifyListeners();
  }

  /// The comments' `accountButton`.
  CommentsAccountButton get accountButton =>
      CommentsAccountButton.values.asNameMap()[_prefs.getString(
        'account_button',
      )] ??
      CommentsAccountButton.avatarAndName;

  Future<void> setAccountButton(CommentsAccountButton value) async {
    await _prefs.setString('account_button', value.name);
    notifyListeners();
  }

  /// The comments' `composerPosition`: pinned under the list, or above it.
  bool get composerPinned => _prefs.getBool('composer_pinned') ?? false;

  Future<void> setComposerPinned(bool value) async {
    await _prefs.setBool('composer_pinned', value);
    notifyListeners();
  }

  bool get isConfigured => siteKey.isNotEmpty && topic.isNotEmpty;

  /// An SSO token signed by the site's own backend, pasted by hand, for the
  /// current site key; empty when none.
  String get ssoToken =>
      siteKey.isEmpty ? '' : _prefs.getString('sso_token.$siteKey') ?? '';

  Future<void> setSsoToken(String token) async {
    if (siteKey.isEmpty) return;
    final value = token.trim();
    if (value.isEmpty) {
      await _prefs.remove('sso_token.$siteKey');
    } else {
      await _prefs.setString('sso_token.$siteKey', value);
    }
    notifyListeners();
  }

  /// Whether the test user of `config/sso_test.json` counts as signed in to the
  /// host app. Turned off by signing out, so that stays until it is turned on
  /// again.
  bool get ssoTestUserActive =>
      ssoTest.isSet && (_prefs.getBool('sso_test_user_active') ?? true);

  Future<void> setSsoTestUserActive(bool value) async {
    await _prefs.setBool('sso_test_user_active', value);
    notifyListeners();
  }

  /// What a real app asks its backend for: a pasted token if there is one, else
  /// a fresh one for the test user, else null when nobody is signed in.
  String? get hostSsoToken {
    final pasted = ssoToken;
    if (pasted.isNotEmpty) return pasted;
    return ssoTestUserActive && siteKey.isNotEmpty
        ? ssoTest.mint(siteKey)
        : null;
  }

  Future<void> save({required String siteKey, required String topic}) async {
    await _prefs.setString('site_key', siteKey.trim());
    await _prefs.setString('topic', topic.trim());
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    await _prefs.setString(_languageKey, languageForCode(code).code);
    notifyListeners();
  }

  Future<void> setTextDirection(CommentTextDirection value) async {
    await _prefs.setString(_textDirectionKey, value.name);
    notifyListeners();
  }

  Future<void> setDark(bool value) async {
    await _prefs.setBool('dark', value);
    notifyListeners();
  }

  Future<void> resetToDefaults() async {
    for (final key in [
      'site_key',
      'topic',
      'topic_url',
      'topic_title',
      'topic_description',
    ]) {
      await _prefs.remove(key);
    }
    notifyListeners();
  }
}
