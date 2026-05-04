# Comnto example

A small app for trying the `comnto` package on real devices: Android, iOS and
Flutter web.

Run it in Chrome:

```sh
cd example
flutter run -d chrome
```

To run on another target, list the connected devices and simulators with
`flutter devices`, then pass one's id to `-d`. Always pick a target: without
`-d`, `flutter run` may choose a platform whose tools (Android SDK
components, iOS simulator runtimes) are not installed yet and start
downloading them.

## Settings

The settings screen holds the site key, the topic identifier, the app
language (any of the package's 22, which also sets the direction) and the
theme. Values are stored on the
device. The app always talks to the Comnto API.

"SSO token" is for sites that sign users in with their own accounts: paste a
token signed by your site (for the current site key) and Save to sign in
with it; clear it and Save to sign out. The token is also what the app hands
the package whenever it asks for one. Site tokens are short-lived, so paste
a fresh one when it expires.

Defaults come from `config/local.json`, which is git-ignored. Create it from
the template:

```sh
cp config/local.example.json config/local.json
```

Then put your site's key and a topic in it. Never commit real keys. "Reset to
defaults" on the settings screen goes back to the file's values.

### Test SSO user (TEST ONLY)

To try SSO without a backend, the app can sign its own tokens for a test user:

```sh
cp config/sso_test.example.json config/sso_test.json
```

Put the site's SSO secret and the test user's details in it. On each launch the
app mints a fresh token and signs in with it, and it mints another whenever the
package asks, since tokens expire after 10 minutes. A pasted token wins over the
test user. Settings → "Test SSO user" turns it off and on, and signing out on
the Account screen turns it off.

**This is for testing only. A real app must mint tokens on its server and must
never ship the secret:** the file is git-ignored but is bundled into every build
of this app, and anyone holding the secret can sign in as any user of the site.

## Composer

The composer screen shows the package composer, a sample loader (the
document icon; five stored bodies mixing right-to-left and left-to-right
text), the HTML the composer would send, and the language picker and
light/dark toggle in the app bar. Posting needs a real site and topic in the settings.

## Comments

The comments screen shows the topic in the package's ready-made comment list:
count and sort, threads that open on "View N replies" (tap a thread line to
close it), likes and dislikes, replies, Report in the ⋯ menu, and more comments as you
scroll. Bodies show formatting, links, spoilers (tap to reveal) and images
(tap for the full-screen viewer). The app bar switches the language and
light/dark.

## Sign-in

The package asks for sign-in by itself whenever a guest tries something that
needs an account (like, dislike, reply, report, post) or taps "Sign in" in
the comments header. On a site with Comnto sign-in it opens its sign-in sheet
(email and password, sign-up, "Forgot password?", and Google on Android and
iOS), with a line saying why; the action is retried once after signing in.
On an SSO-only site that sheet never shows: the package calls the app's
`onSignInRequested`, or, without one, shows "You need to sign in to do this".
This app's `onSignInRequested` shows a dialog that points to Settings → SSO
token; after the settings screen closes, the action is retried.

The Account screen shows who is signed in, with sign-out, or a "Sign in"
button that asks the same way.

If no other screen has loaded the site settings yet, the Account screen loads the
topic's first comment with them, to know whether the site is SSO-only.

### Platform setup (already done in this app)

- Android (`android/app/src/main/AndroidManifest.xml`): the
  `flutter_web_auth_2` callback activity, with the app id
  `com.comnto.example` as its URL scheme. The package uses the app id in
  lower case as the callback scheme, so if you change the app id, change the
  scheme too (or pass `googleCallbackScheme` to `ComntoClient`). App ids with
  `_` cannot be schemes. minSdk 24, compileSdk 36.
- iOS: Keychain Sharing (`ios/Runner/Runner.entitlements`,
  `keychain-access-groups` left empty) for the secure token store. No URL type
  is needed for Google sign-in. Deployment target 15.0. On a real device,
  pick your own signing team in Xcode.
- Web: no Google sign-in. The token store needs https or localhost.

### Google client IDs

The app holds no Google client ID. Google sign-in opens the system browser
on the Comnto API, which owns the OAuth client and hands the app a one-time
code. There is nothing to set up.
