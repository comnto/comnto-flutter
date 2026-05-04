import 'package:comnto/comnto.dart';
import 'package:flutter/material.dart';

import 'client_holder.dart';
import 'language_picker.dart';
import 'settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.clients,
  });

  final ExampleSettings settings;
  final ClientHolder clients;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _form = GlobalKey<FormState>();
  late final _siteKey = TextEditingController();
  late final _topic = TextEditingController();
  late final _ssoToken = TextEditingController();
  late final _topicUrl = TextEditingController();
  late final _topicTitle = TextEditingController();
  late final _topicDescription = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fill();
  }

  void _fill() {
    final s = widget.settings;
    _siteKey.text = s.siteKey;
    _topic.text = s.topic;
    _ssoToken.text = s.ssoToken;
    _topicUrl.text = s.topicUrl;
    _topicTitle.text = s.topicTitle;
    _topicDescription.text = s.topicDescription;
  }

  @override
  void dispose() {
    _siteKey.dispose();
    _topic.dispose();
    _ssoToken.dispose();
    _topicUrl.dispose();
    _topicTitle.dispose();
    _topicDescription.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final s = widget.settings;
    await s.save(siteKey: _siteKey.text, topic: _topic.text);
    await s.setTopicPage(
      url: _topicUrl.text,
      title: _topicTitle.text,
      description: _topicDescription.text,
    );
    // Read after the save: the token belongs to the (maybe new) site key.
    final before = s.ssoToken;
    final token = _ssoToken.text.trim();
    if (token == before) {
      if (mounted) _snack('Saved');
      return;
    }
    await s.setSsoToken(token);
    final result = await widget.clients.applySsoToken();
    if (mounted) _snack('Saved. $result');
  }

  Future<void> _reset() async {
    await widget.settings.resetToDefaults();
    _fill();
    if (mounted) _snack('Reset to the config file defaults');
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  static String? _required(String? value) =>
      (value ?? '').trim().isEmpty ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) => Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Keys and identifiers are always left to right.
              TextFormField(
                controller: _siteKey,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Site key'),
                validator: _required,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _topic,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Topic identifier',
                ),
                validator: _required,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _topicUrl,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Topic URL (optional)',
                  helperText:
                      'On a trusted domain of the site, or the list fails. '
                      'Enables Share in the comment menu.',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _topicTitle,
                decoration: const InputDecoration(
                  labelText: 'Topic title (optional)',
                  helperText: 'Kept when the first comment creates the topic.',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _topicDescription,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Topic description (optional)',
                  helperText: 'Kept when the first comment creates the topic.',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _ssoToken,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                enableSuggestions: false,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'SSO token',
                  helperText:
                      'For this site key. Signed by your site; it signs in '
                      'on Save. Clear it to sign out.',
                  helperMaxLines: 2,
                ),
              ),
              if (s.ssoTest.isSet)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Test SSO user'),
                  subtitle: const Text(
                    'TEST ONLY, from config/sso_test.json: this app signs its '
                    'own token. Real apps mint tokens on their server and '
                    'never ship the secret.',
                  ),
                  value: s.ssoTestUserActive,
                  onChanged: (value) async {
                    await s.setSsoTestUserActive(value);
                    final result = await widget.clients.applySsoToken();
                    if (mounted) _snack(result);
                  },
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  FilledButton(onPressed: _save, child: const Text('Save')),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: _reset,
                    child: const Text('Reset to defaults'),
                  ),
                ],
              ),
              const Divider(height: 32),
              const Text('Header "Sign in" button'),
              const SizedBox(height: 8),
              SegmentedButton<bool?>(
                segments: const [
                  ButtonSegment(value: null, label: Text('Site settings')),
                  ButtonSegment(value: true, label: Text('Always')),
                  ButtonSegment(value: false, label: Text('Never')),
                ],
                selected: {s.showSignInButton},
                onSelectionChanged: (value) =>
                    s.setShowSignInButton(value.single),
              ),
              const SizedBox(height: 16),
              const ListTile(
                title: Text('Header account button'),
                subtitle: Text('The signed-in user and their account menu'),
              ),
              SegmentedButton<CommentsAccountButton>(
                segments: const [
                  ButtonSegment(
                    value: CommentsAccountButton.avatarAndName,
                    label: Text('Avatar + name'),
                  ),
                  ButtonSegment(
                    value: CommentsAccountButton.avatarOnly,
                    label: Text('Avatar'),
                  ),
                  ButtonSegment(
                    value: CommentsAccountButton.hidden,
                    label: Text('Hidden'),
                  ),
                ],
                selected: {s.accountButton},
                onSelectionChanged: (value) => s.setAccountButton(value.single),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                title: const Text('Composer pinned at the bottom'),
                subtitle: const Text('Off = above the list, collapsed'),
                value: s.composerPinned,
                onChanged: s.setComposerPinned,
              ),
              LanguagePicker(
                settings: s,
                builder: (context, open) => ListTile(
                  title: const Text('Language'),
                  subtitle: Text(s.language.nativeName),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: open,
                ),
              ),
              const SizedBox(height: 12),
              const Text('Text direction'),
              const SizedBox(height: 8),
              SegmentedButton<CommentTextDirection>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: CommentTextDirection.auto,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Auto'),
                    ),
                  ),
                  ButtonSegment(
                    value: CommentTextDirection.rtl,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Right to left'),
                    ),
                  ),
                  ButtonSegment(
                    value: CommentTextDirection.ltr,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Left to right'),
                    ),
                  ),
                ],
                selected: {s.textDirection},
                onSelectionChanged: (value) => s.setTextDirection(value.single),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Dark theme'),
                value: s.dark,
                onChanged: s.setDark,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
