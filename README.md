# Comnto

Comment threads for Flutter apps on a [Comnto](https://comnto.com) site: read,
post, reply, vote and report, with a ready-made comments widget, topic
summaries, and sign-in through your own accounts (SSO), email and password, or
Google.

## Requirements

- Flutter 3.44 or newer (Dart 3.12)
- Android 7 (`minSdk` 24) or newer, built with `compileSdk` 36
- iOS 15 or newer
- Flutter web

## Install

The package is installed from Git, not from pub.dev. Add it to your app's
`pubspec.yaml` and pin a release tag:

```yaml
dependencies:
  comnto:
    git:
      url: https://github.com/comnto/comnto-flutter.git
      ref: v1.0.0
```

Then run `flutter pub get`. To update to the latest release, run
`flutter pub upgrade comnto`.

## Platform setup

### Android

Set `compileSdk` to 36 and `minSdk` to at least 24 in
`android/app/build.gradle.kts`:

```kotlin
android {
    compileSdk = 36
    defaultConfig {
        minSdk = 24
    }
}
```

Google sign-in returns to the app through a URL scheme: by default your
application id in lower case (see `googleCallbackScheme` below). Register it
in `android/app/src/main/AndroidManifest.xml`, inside `<application>`:

```xml
<activity
    android:name="com.linusu.flutter_web_auth_2.CallbackActivity"
    android:exported="true"
    android:taskAffinity="">
    <intent-filter android:label="flutter_web_auth_2">
        <action android:name="android.intent.action.VIEW" />
        <category android:name="android.intent.category.DEFAULT" />
        <category android:name="android.intent.category.BROWSABLE" />
        <data android:scheme="com.example.myapp" />
    </intent-filter>
</activity>
```

### iOS

The minimum is iOS 15. In `ios/Podfile`:

```ruby
platform :ios, '15.0'
```

Comments can carry images, and account settings let users pick an avatar,
from their photos. Add `NSPhotoLibraryUsageDescription` to
`ios/Runner/Info.plist`:

```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>Choose pictures for your comments and your profile.</string>
```

Google sign-in needs nothing else on iOS.

### Flutter web

Google sign-in is not available on Flutter web; guests and SSO work.

**Fonts.** Flutter web draws its own text and ships with fonts for Latin text
only. For anything else (Arabic, Hebrew, Cyrillic, CJK and so on) it downloads
a Noto fallback font the first time that text appears. Until the download
finishes those characters show as empty boxes, and they stay that way if it
fails. Bundle fonts for your users' languages and set them in your theme (see
[Fonts](#fonts)).

**Code font.** Inline code and code blocks use the platform's monospace font.
Flutter web has no such font of its own, so bundle one and pass it in
`codeTextStyle` (see [Theming](#theming)):

```dart
const CommentsStyle.light(
  codeTextStyle: TextStyle(fontFamily: 'JetBrainsMono'),
)
```

**Session storage.** The default token store keeps the session in the
browser's storage, encrypted with a key kept beside it. It survives reloads
and new tabs until the user signs out, and it protects little against scripts
running on the page. To keep it differently (for example, only for the
browser session), pass your own `tokenStore` (see
[Your own token store](#your-own-token-store)).

## Quick start

Make one `ComntoClient` per site and keep it for the life of the app. Show a
topic's comments with `ComntoComments`. A topic is your own identifier for the
page the comments belong to, such as a post id.

```dart
import 'package:comnto/comnto.dart';
import 'package:flutter/material.dart';

final client = ComntoClient(siteSlug: 'my-site');

class PostCommentsPage extends StatelessWidget {
  const PostCommentsPage({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Comments')),
      body: ComntoComments(
        client: client,
        topic: 'post-$postId',
        topicUrl: 'https://example.com/posts/$postId',
        topicTitle: 'The post title',
        composerPosition: CommentsComposerPosition.bottom,
      ),
    );
  }
}
```

- `topicUrl` is the page's address on one of the site's trusted domains. It
  turns on "Share" in the comment menu. `topicTitle` and `topicDescription`
  are kept when the first comment creates the topic.
- `composerPosition` puts the composer for new comments above the list,
  collapsed until tapped (the default), or pinned under the list above the
  keyboard. Pinned, it opens in place when tapped, on every platform, and
  replies are written there too ("Replying to …" above the field, with a ✕
  that makes it a new comment). Back closes it while it is empty; after a
  post it closes and the keyboard goes. With
  `pinnedComposerOpens: PinnedComposerOpens.sheet` the pinned bar opens the
  composer in a sheet over the comments instead, on every screen, and so do
  replies; closing the sheet takes the keyboard with it.
- `showFooter: false` leaves out "Powered by Comnto" in this widget only,
  when the site's plan allows hiding the branding; otherwise it is ignored.
- The pinned composer rises with the keyboard by itself. Don't add the
  keyboard's height around `ComntoComments` (for example a
  `Padding(padding: MediaQuery.viewInsetsOf(context))` in a bottom sheet), or
  it is counted twice. A `Scaffold` that resizes for the keyboard is fine.
- `readOnly: true` leaves out every way to write: the composer, Reply, Edit
  and the empty list's "Add a comment". Voting, reporting and deleting stay.
- `initialCommentId` opens the list on one comment, for example one tapped in
  a teaser.
- Inside your own `CustomScrollView`, use `SliverComntoComments` instead.
- New comments, replies, edits, deletions and likes arrive live while the
  list is open, by a socket or by polling as the site's realtime settings
  decide; there is nothing to set up. Reading newest first, new comments wait
  behind a "new comments" button so the list does not move under the reader.
  Updates stop while the app is in the background and catch up on return.

Call `client.close()` when you no longer need the client.

## Signing in

Anyone can read as a guest. Users sign in in one of three ways, depending on
the site's settings: your app's own accounts (SSO), a Comnto account with
email and password, or Google (Android and iOS).

### SSO: your app's accounts

Your server signs a short-lived token for the signed-in user with the site's
SSO secret. Never put the secret in the app. Give the client a callback that
fetches a fresh token from your server, or returns null when nobody is signed
in:

```dart
final client = ComntoClient(
  siteSlug: 'my-site',
  ssoToken: () async {
    if (!auth.isSignedIn) return null;
    return myBackend.fetchComntoToken(); // signs a new token each time
  },
);
```

When your user signs in or changes, call `client.signInWithSso()`.

**Signing out is required.** SSO users never see a "Sign out" button in the
comments: they sign out in your app. The Comnto session is stored, so it
outlives your own sign-out unless you end it. When your user signs out, do
both:

1. make the `ssoToken` callback return null, and
2. call `client.signOut()`, so comments already on screen change at once.

On a site that accepts only its own accounts (SSO only), pass
`onSignInRequested` to `ComntoComments` to open your sign-in when a guest
taps "Sign in" or tries something that needs an account:

```dart
ComntoComments(
  client: client,
  topic: 'post-42',
  onSignInRequested: (action) => Navigator.of(context).pushNamed('/sign-in'),
)
```

### Comnto accounts and Google

Where the site offers them, the comments show their own sign-in sheet (email
and password, plus Google on Android and iOS). You can also sign in from
code with `signInWithEmail`, `signUpWithEmail` and `signInWithGoogle`.
`client.isComntoSignInOffered` says whether the site offers them, and
`client.isGoogleSignInSupported` whether Google works on this platform.

Google returns to the app on `googleCallbackScheme`, by default the app id in
lower case. Pass your own when that is not a valid URL scheme:

```dart
final client = ComntoClient(
  siteSlug: 'my-site',
  googleCallbackScheme: 'myapp',
);
```

Users of Comnto accounts reset a forgotten password on the web page at
`ComntoClient.passwordResetPage`.

### The signed-in user in the header

Once signed in, the header shows the user's avatar and name. Tapping it opens
their account menu: their profile, account settings and "Sign out" for a
Comnto account; an SSO user goes straight to their profile. `accountButton`
chooses what the header shows:

```dart
ComntoComments(
  client: client,
  topic: 'post-42',
  accountButton: CommentsAccountButton.avatarOnly, // or .avatarAndName, .hidden
)
```

Hiding it does not sign anyone out. Your app can open the same things from
its own UI, for instance a "My comments" button in its account screen:

```dart
// The user's own profile and comments.
await showComntoProfile(
  context,
  client: client,
  onOpenComment: (topic, commentId) => openComment(topic, commentId),
);

// The account menu, as the header's button opens it.
await showComntoAccountMenu(context, client: client);
```

Both return false and open nothing when no one is signed in. They take the
comments' `style`, `darkStyle`, `strings` and `direction` too, to match them.

### Your own token store

By default the session is kept in the platform's secure storage
(`ComntoSecureTokenStore`). To keep it elsewhere, implement
`ComntoTokenStore` and pass it as `tokenStore`. Store all three fields of
`ComntoSessionTokens`, **including `viaSso`**: without it a restored SSO
session reads as a Comnto one.

```dart
class MyTokenStore implements ComntoTokenStore {
  @override
  Future<ComntoSessionTokens?> read() async {
    final saved = await myStorage.read('comnto');
    if (saved == null) return null;
    return ComntoSessionTokens(
      accessToken: saved.access,
      refreshToken: saved.refresh,
      viaSso: saved.viaSso,
    );
  }

  @override
  Future<void> write(ComntoSessionTokens tokens) => myStorage.write(
    'comnto',
    SavedSession(tokens.accessToken, tokens.refreshToken, tokens.viaSso),
  );

  @override
  Future<void> clear() => myStorage.delete('comnto');
}
```

## Links in comments

Links open outside the app by default: the system browser or the mail app,
and a new tab on Flutter web. Pass `onOpenLink` to handle them yourself.

Open web links in an in-app browser (with `url_launcher`):

```dart
ComntoComments(
  client: client,
  topic: 'post-42',
  onOpenLink: (uri) {
    final web = uri.scheme == 'http' || uri.scheme == 'https';
    launchUrl(
      uri,
      mode: web ? LaunchMode.inAppBrowserView : LaunchMode.externalApplication,
    );
  },
)
```

Or show the real address and ask first:

```dart
ComntoComments(
  client: client,
  topic: 'post-42',
  onOpenLink: (uri) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Open this link?'),
        content: Text(uri.toString()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    if (open == true) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  },
)
```

## Theming

Every colour, icon and font the comments use lives in one `CommentsStyle`.
Pass one for light and one for dark, as `MaterialApp` takes `theme` and
`darkTheme`; the comments pick by the brightness of the ambient `Theme`.
Without them they use the defaults for that brightness.

```dart
ComntoComments(
  client: client,
  topic: 'post-42',
  style: const CommentsStyle.light(primary: Color(0xFF1D4ED8)),
  darkStyle: const CommentsStyle.dark(primary: Color(0xFF3B82F6)),
)
```

- Colours carry the Comnto web widget's names: `primary`, `onPrimary`,
  `link`, `success`, `danger`, `warning`, `surface`, `surfaceAlt`, `border`,
  `text`, `textMuted` and a few more. Any of them can be given; the rest keep
  their defaults. `link` (tappable text) follows your theme's
  `colorScheme.primary` unless given.
- `CommentsStyle.fromMap` reads colours as hex strings (`'#2563eb'`), keyed
  by the same names, for example from your own config.
- `fontFamily` and `fontFamilyFallback` set the comments' font. Spacing
  follows the package's fixed scale.
- Text is styled per role. Each `...TextStyle` is merged over its default
  wherever that role appears (the list, its sheets and menus, the composer,
  the summary widgets), so set only what should differ: a weight, a size, a
  line height. The roles: `titleTextStyle` (sheet titles, the teaser's
  "Comments"), `countTextStyle` ("40 comments"), `sortTextStyle` (the
  header's buttons), `nameTextStyle` (names; its weight is also used for
  emphasis such as mentions), `bodyTextStyle`, `excerptTextStyle` (the
  teaser's comment text), `timeTextStyle` (all small muted text: times,
  "(edited)", the teaser's counts), `actionTextStyle` (votes, Reply),
  `toggleTextStyle` ("View replies"), `tagTextStyle`, `menuTextStyle`,
  `sheetRowTextStyle`, `buttonTextStyle`, `placeholderTextStyle` ("Write a
  comment…"), `stateTextStyle` (empty and error states), `footerTextStyle`
  and `codeTextStyle`.

```dart
const CommentsStyle.light(
  fontFamily: 'Inter',
  // A font without a 600 weight: use the weights it has.
  nameTextStyle: TextStyle(fontWeight: FontWeight.w500),
  titleTextStyle: TextStyle(fontWeight: FontWeight.w700),
)
```

- `icons` takes a `CommentsIcons`. Replace any icon with
  `CommentsIcon.data` (a font icon such as `Icons.favorite`),
  `CommentsIcon.path` (24×24 SVG path data) or `CommentsIcon.builder`:

```dart
const CommentsStyle.light(
  icons: CommentsIcons(
    like: CommentsIcon.data(Icons.favorite_border),
    liked: CommentsIcon.data(Icons.favorite),
  ),
)
```

- `sidePadding` (12), `topPadding` (12) and `bottomPadding` (16) set the
  space around the list. `sidePadding` also sets the composer's sides, so
  everything stays aligned. In a sheet with its own drag handle, for example:

```dart
const CommentsStyle.light(topPadding: 0)
```

- `sheetMaxHeight`, `sheetBarrierColor` and `sheetPassThrough` set the
  bottom sheets the comments open (profile, likes, menus, composer, edit,
  report, sign-in). `sheetMaxHeight` gets the sheet's context and returns its
  tallest height above the keyboard: the profile and likes sheets take all of
  it, the others stay as tall as their content. `sheetBarrierColor` is the
  dimming behind the profile and likes sheets (transparent for none).
  `sheetPassThrough: true` lets taps outside them reach what is behind, such
  as a video player; they then close by dragging, their ✕ or Back. Every
  other sheet (composer, menus, forms, confirmations), and a profile opened
  from the likes, dims as usual and closes on a tap outside, so the sheet on
  top stays in focus.
  Under a video, for example:

```dart
CommentsStyle.light(
  sheetMaxHeight: (context) {
    final size = MediaQuery.sizeOf(context);
    return size.height - MediaQuery.paddingOf(context).top - size.width * 9 / 16;
  },
  sheetBarrierColor: Colors.transparent,
  sheetPassThrough: true,
)
```

  Left out, the sheets keep their defaults: profile 85% of the screen, likes
  85%, dimmed behind, closed by a tap outside.

- `focusTint`, `focusFill`, `onFocusFill` and `focusBorder` are the focus
  look with a TV remote (see "TV and remotes"): the tint behind a focused
  comment (`text` at 12%), the fill of a focused button, menu row, link or
  spoiler (`text`), the text and icons on that fill (`surface`), and the ring
  around a focused image (`focusFill`).

- `buttonRadius` sets the corner radius of every button the comments draw
  (sheet and dialog buttons, like, dislike, reply, sort, retry and the rest),
  for an app whose own buttons are not pills. Left out, they stay pills.
  Buttons holding only an icon (send, ⋯) and avatars stay round.

`ComntoCommentCount` and `ComntoTopicTeaser` take the same `style` and
`darkStyle`.

### Fonts

The comments use your app's font. Make sure it covers every language your
users write in, not only the app's own language: a comment in a script your
font lacks falls back to whatever the platform has, and on Flutter web may
show as boxes (see [Flutter web](#flutter-web)).

```yaml
# pubspec.yaml
flutter:
  fonts:
    - family: NotoSans
      fonts:
        - asset: assets/fonts/NotoSans-Regular.ttf
```

```dart
MaterialApp(
  theme: ThemeData(fontFamily: 'NotoSans'),
  // ...
);
```

## TV and remotes

On a TV (Android TV, Google TV, Fire TV) people move with the arrows, OK and
Back. Flutter has a signal for that, `NavigationMode.directional`, which your
app sets when it runs on such a device (Flutter does not detect it):

```dart
MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      navigationMode: isTv ? NavigationMode.directional : null,
    ),
    child: child!,
  ),
  // ...
)
```

With it set the comments change to suit a remote; without it nothing
changes:

- A comment is one focus stop in the list: up to five whole lines of its
  text, its first image below (with the number of images on it when there
  are more), its likes, dislikes and replies as plain counts. OK opens it in
  place, inside the widget's own area: the whole body, a row of actions
  (like, dislike, reply, ⋯), then its replies, each again one stop that OK
  opens. Back goes back one level, to the comment that was open, scrolled
  where it was. A comment taller than the screen scrolls through before the
  focus moves on.
- In an open comment its links, mentions, spoilers and images are focus
  stops too. OK opens or reveals them.
- Menus, the profile, likes, report and other panels open as centred dialogs
  instead of bottom sheets, with no close button: Back closes them. Only the
  focused button is filled; a confirmation such as delete starts on Cancel.
- A text field takes the arrows like any other stop and opens no keyboard
  until OK is pressed on it.
- The image viewer has no buttons: Left and Right move between images and
  go round from the last to the first, OK zooms in and out, the arrows move
  a zoomed image, and Back zooms out, then closes.
- Loading keeps the focus where it is: "View more replies" holds its spinner
  and the focus, and when it goes the focus moves to the first reply that
  came in. After a post the new comment takes the focus; after a delete the
  deleted comment closes and its place takes the focus.
- An arrow with nowhere to go inside the comments (Up on the first stop,
  Down after the last, a side with nothing there) is left to your app, so
  your own navigation (a side menu, a tab bar) can take the focus from
  there. Inside a dialog the arrows never leave it.

Typing with a remote is slow; pass `readOnly: true` if your TV app should
only read. Theming: `focusTint`, `focusFill`, `onFocusFill`, `focusBorder`
and `buttonRadius` (see Theming).

## Languages and text

The comments follow your app's locale and ship texts for 22 languages, with
English as the fallback. `direction` sets the direction of the comments' text:
`CommentTextDirection.auto` (the default, the app's direction),
`CommentTextDirection.rtl` or `CommentTextDirection.ltr`.

Replace any text, or add a language the package does not ship, with
`strings:`, by locale and then by key. Keys are the Comnto web widget's; the
bundled English texts list them all.

```dart
ComntoComments(
  client: client,
  topic: 'post-42',
  strings: const {
    'en': {'editor.placeholder': 'Share your take…'},
    'fr': {'editor.placeholder': 'Donnez votre avis…'},
  },
)
```

- `{name}` placeholders work as in the bundled text.
- Plural forms are separated by `" | "`, in CLDR order for the language
  (English: one | other).
- An unknown key fails an assertion in debug builds and is ignored in
  release builds.
- Pass a constant or a map kept between builds: a new map on every build
  rebuilds every comment.

## Topic summaries

Show how many comments a page has, or a short teaser, without loading the
comments. Both fetch in batches, so a long list of pages makes few requests.

```dart
// A comment bubble and the number; CommentCountLook.text shows "12 comments".
ComntoCommentCount(
  client: client,
  topic: 'post-42',
  onTap: () => openComments('post-42'),
)

// The count and up to three comments.
ComntoTopicTeaser(
  client: client,
  topic: 'post-42',
  previews: 2,
  onTap: () => openComments('post-42'),
  onOpenComment: (preview) =>
      openComments('post-42', commentId: preview.id),
)
```

Pass the tapped comment's id to `ComntoComments.initialCommentId` to open the
list on it.

The teaser draws its own card. To put it in a card of yours, pass
`frame: false`: it then draws only its content, with no background, border,
corners or outer padding. `imageProvider` loads the comments' thumbnails
through your own image cache:

```dart
Card(
  clipBehavior: Clip.antiAlias,
  child: ComntoTopicTeaser(
    client: client,
    topic: 'post-42',
    frame: false,
    imageProvider: (url) => MyCachedImageProvider(url),
    onTap: () => openComments('post-42'),
  ),
)
```
 `client.topicSummaries` gives the same data for your own widgets.

## Using the client directly

`ComntoClient` also lists comments and replies, posts, edits and deletes
comments, votes, reports, uploads
images and edits the signed-in user's profile, for apps that build their own
UI. Every method throws a `ComntoException` when a request fails; its `code`
(`ComntoErrorCode`) says why.

## Licence

Free to use with the Comnto service, and to ship inside your apps. See
[LICENSE](LICENSE) for the terms.
