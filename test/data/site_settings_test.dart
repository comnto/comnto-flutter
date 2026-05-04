import 'dart:ui' show TextDirection;

import 'package:comnto/src/data/client.dart';
import 'package:comnto/src/data/models.dart';
import 'package:comnto/src/data/site_settings_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'fixtures.dart';

Map<String, Object?> withConfig(Map<String, Object?> changes) {
  final site = siteJson();
  return {
    ...site,
    'config': {...site['config']! as Map<String, Object?>, ...changes},
  };
}

void main() {
  test('a well-formed site is read as sent', () {
    final s = siteSettingsFromJson(siteJson());
    expect(s.primaryDomain, 'example.com');
    expect(s.imagesAllowed, isTrue);
    expect(s.maxImagesPerComment, 2);
    expect(s.maxImageBytes, 1000);
    expect(s.defaultSort, CommentSort.latest);
    expect(s.disabledEditorTools, {EditorTool.spoiler});
    expect(s.guestCommentsAllowed, isTrue);
  });

  test('missing, null and wrongly typed settings take defaults', () {
    for (final site in <Object?>[
      null,
      'garbage',
      <String, Object?>{},
      {'domain': 42, 'config': 'x'},
      {
        'domain': 'example.com',
        'config': {
          'images_allowed': 'yes',
          'max_images_per_comment': -1,
          'max_image_bytes': 'big',
          'max_comment_length': 1.5,
          'editor': {'disabled_tools': 'bold'},
          'default_sorting': 3,
          'guest_comments_allowed': null,
          'sso_enabled': 1,
          'language': false,
          'direction': ['rtl'],
          'commenting_policy': 7,
        },
      },
    ]) {
      final s = siteSettingsFromJson(site);
      expect(s.imagesAllowed, isFalse);
      expect(s.maxImagesPerComment, 1);
      expect(s.maxImageBytes, 2 * 1024 * 1024);
      expect(s.maxCommentLength, 1000);
      expect(s.disabledEditorTools, isEmpty);
      expect(s.defaultSort, CommentSort.popular);
      expect(s.guestCommentsAllowed, isFalse);
      expect(s.guestReportsAllowed, isFalse);
      expect(s.ssoEnabled, isFalse);
      expect(s.ssoOnly, isFalse);
      expect(s.profilesEnabled, isFalse);
      expect(s.brandingHidden, isFalse);
      expect(s.language, 'en');
      expect(s.direction, isNull);
      expect(s.colors, isEmpty);
      expect(s.customStrings, isEmpty);
      expect(s.commentingPolicyHtml, isNull);
    }
    expect(siteSettingsFromJson('garbage').primaryDomain, isNull);
  });

  test('server rules: zero images is off, short lengths are the default, '
      'unknown values', () {
    final s = siteSettingsFromJson(
      withConfig({
        'max_images_per_comment': 0,
        'max_comment_length': 50,
        'default_sorting': 'trending',
        'language': 'pt_BR',
        'direction': ' RTL ',
      }),
    );
    expect(s.imagesAllowed, isFalse);
    expect(s.maxCommentLength, 1000);
    expect(s.defaultSort, CommentSort.unknown);
    expect(s.language, 'pt-BR');
    expect(s.direction, TextDirection.rtl);
  });

  test(
    'mentions: the server default of 5 when unset, and 0 turns them off',
    () {
      SiteSettings read(Object? max) =>
          siteSettingsFromJson(withConfig({'max_mentions_per_comment': max}));
      expect(read(null).maxMentionsPerComment, 5);
      expect(read(null).mentionsAllowed, isTrue);
      expect(read(0).mentionsAllowed, isFalse);
      expect(read(3).maxMentionsPerComment, 3);
    },
  );

  test('SSO only counts while SSO is on, as in the web widget', () {
    bool ssoOnly(Object? enabled, Object? only) => siteSettingsFromJson(
      withConfig({'sso_enabled': enabled, 'sso_only': only}),
    ).ssoOnly;
    expect(ssoOnly(true, true), isTrue);
    expect(ssoOnly(null, true), isTrue);
    expect(ssoOnly(false, true), isFalse);
    expect(ssoOnly(true, false), isFalse);
  });

  test('branding is hidden only when the plan allows it', () {
    bool hidden({required bool can, required bool set}) => siteSettingsFromJson(
      withConfig({'can_hide_branding': can, 'branding_is_hidden': set}),
    ).brandingHidden;
    expect(hidden(can: true, set: true), isTrue);
    expect(hidden(can: false, set: true), isFalse);
    expect(hidden(can: true, set: false), isFalse);
  });

  test('site colours apply only when the plan allows them', () {
    final colors = {
      'primary': ' #ff0000 ',
      'text': '',
      'unknownKey': '#000',
      'border': null,
    };
    expect(
      siteSettingsFromJson(
        withConfig({'can_update_colors': true, 'colors': colors}),
      ).colors,
      {'primary': '#ff0000'},
    );
    expect(
      siteSettingsFromJson(
        withConfig({'can_update_colors': true, 'colors': '{"surface":"#111"}'}),
      ).colors,
      {'surface': '#111'},
    );
    expect(
      siteSettingsFromJson(
        withConfig({'can_update_colors': false, 'colors': colors}),
      ).colors,
      isEmpty,
    );
  });

  test('site wording applies only when the plan allows it', () {
    final byLocale = siteSettingsFromJson(
      withConfig({
        'can_update_localization': true,
        'localization': {
          'en': {
            'comment': {'deleted': 'Gone'},
            'footer': {'poweredBy': 'Not us', 'other': 'x'},
          },
          'pt_BR': {
            'comment': {'deleted': 'Apagado'},
          },
        },
      }),
    ).customStrings;
    expect(byLocale.keys, ['en', 'pt-BR']);
    expect(byLocale['en'], {
      'comment': {'deleted': 'Gone'},
      'footer': {'other': 'x'},
    });

    // Keys that are not all locale codes are one bundle for the site's
    // language, as in the web widget.
    final flat = siteSettingsFromJson(
      withConfig({
        'can_update_localization': true,
        'language': 'de',
        'localization': {
          'comment': {'deleted': 'Gelöscht'},
          'time.now': 'Gerade eben',
        },
      }),
    ).customStrings;
    expect(flat, {
      'de': {
        'comment': {'deleted': 'Gelöscht'},
        'time.now': 'Gerade eben',
      },
    });

    expect(
      siteSettingsFromJson(
        withConfig({
          'can_update_localization': false,
          'localization': {
            'en': {'a': 'b'},
          },
        }),
      ).customStrings,
      isEmpty,
    );
  });

  test('an unreadable site block does not fail the page', () async {
    final client = ComntoClient(
      siteSlug: 'demo',
      httpClient: MockClient(
        (_) async => json(200, {
          ...listJson(data: [commentJson('c1')]),
          'site': {'domain': 'example.com', 'config': 'broken'},
        }),
      ),
    );
    final page = await client.listComments('t', includeSite: true);
    expect(page.comments, hasLength(1));
    expect(client.siteSettings?.primaryDomain, 'example.com');
    expect(client.siteSettings?.imagesAllowed, isFalse);
  });
}
