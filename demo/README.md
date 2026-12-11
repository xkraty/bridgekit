# bridgekit demo

A page for every bridgekit component, and the two app shells that show them
natively. Everything runs from this checkout, so a change to bridgekit shows
up in the demo on the next reload (web) or build (iOS, Android).

```
demo/
├── rails/     the server: one page per component, with what to check on it
├── ios/       BridgekitDemo.xcodeproj, a Hotwire Native shell with two tabs
└── android/   a Hotwire Native shell with two tabs (open in Android Studio)
```

Each page says what to check, and whether the app that opened it has
registered the component. The home page flags any component the app is
missing. In a browser every page shows its web fallback, which is worth
checking too.

## 1. Start the server

```bash
cd demo/rails
bin/dev                     # bundle install, then rails server on 0.0.0.0:3000
```

Open <http://localhost:3000> in a browser to check it runs. `bin/rails test`
renders every page.

## 2. iOS

Open `demo/ios/BridgekitDemo.xcodeproj` in Xcode 26, pick the
**BridgekitDemo** scheme and a simulator, and run. Xcode resolves bridgekit
from the checkout (`../..`) and hotwire-native-ios from GitHub.

**Simulator:** nothing to set up; it loads `http://localhost:3000`.

**iPhone:** copy `demo/ios/Config/Local.xcconfig.example` to
`Local.xcconfig` (git ignores it) and set:

- `DEVELOPMENT_TEAM`: your team id.
- `BRIDGEKIT_DEMO_URL = http:/$()/<your-mac>.local:3000`: the Mac's name
  (System Settings › General › Sharing) or IP on the same Wi-Fi. The `$()`
  is there because `//` starts a comment in an xcconfig.
- `PRODUCT_BUNDLE_IDENTIFIER`, if `dev.bridgekit.demo` isn't free in your team.

The first launch asks for local network access: allow it, or the pages don't load.

## 3. Android

Open `demo/android` in Android Studio and run the **app** configuration.
Gradle builds bridgekit from `../../android` through `includeBuild`.

**Emulator:** nothing to set up; it loads `http://10.0.2.2:3000` (the Mac).

**Phone:** copy `demo/android/local.properties.example` to
`local.properties` (git ignores it; Android Studio adds `sdk.dir`) and set
`bridgekit.demo.url=http://<your-mac>.local:3000`. If `.local` names don't
resolve on the phone, use the Mac's IP.

From the command line: `cd demo/android && ./gradlew :app:installDebug`.

## What needs a real device

| Component | Simulator / emulator | Notes |
|---|---|---|
| scan, document-scan | No camera | iOS simulator: the buttons answer "unavailable". |
| haptic | No haptics | The calls run; nothing to feel. |
| push | No token on the iOS simulator | Needs the setup below. |
| verify, lock | Works | iOS simulator: Features › Face ID › Enrolled, then Matching / Non-matching Face. |
| location | Works | iOS simulator: Features › Location. Android emulator: ⋯ › Location. |
| review | Partly | iOS shows the prompt in debug builds; Android only for apps installed from Play. |
| app-update | Partly | Android's in-app update needs an app installed from Play. |

## External setup

Everything except these works with no accounts or keys.

### Sign in with Apple (sign-in page)

A paid Apple Developer team. The demo's entitlements
(`demo/ios/BridgekitDemo.entitlements`) already ask for the capability; with
automatic signing Xcode adds it to the App ID. With a free team, set
`BRIDGEKIT_DEMO_ENTITLEMENTS =` (empty) in `Local.xcconfig`: the app then
signs, and the Apple button answers "unavailable". Android has no Apple
sign-in; its button hides itself.

### Sign in with Google (sign-in page)

In Google Cloud › APIs & Services › Credentials, create OAuth clients:

- **iOS:** an *iOS* client for the bundle id (`dev.bridgekit.demo` or your
  own). Put its id in `Local.xcconfig` as `GOOGLE_IOS_CLIENT_ID`.
- **Android:** a *Web application* client (its id goes in `local.properties`
  as `google.server.client.id`) and an *Android* client for
  `dev.bridgekit.demo` with your debug key's SHA-1
  (`./gradlew :app:signingReport`). Google issues the token to the web
  client, so only that id is configured.

The demo server only decodes the token to show its claims (and checks the
nonce); a real app verifies it, see [sign-in](../docs/components/sign-in.md).

### Push notifications (push page)

- **iOS:** a real iPhone and a paid team. The entitlements ask for push
  (`aps-environment: development`). After "Turn on notifications", reload the
  page: the token shows under "Tokens the server received". To send one, use
  Apple's [Push Notifications Console](https://icloud.developer.apple.com/dashboard/notifications)
  with the token, the bundle id and the development environment.
- **Android:** a Firebase project with an Android app for
  `dev.bridgekit.demo`. Put its `google-services.json` in `demo/android/app/`
  (git ignores it); the build then applies the Google services plugin and adds
  `firebase-messaging`. Without it the page shows no token. Send a test
  message from Firebase › Messaging with the token.

### App update

The iOS Update button opens App Store id `6450000000`, a placeholder. Put a
real one in `demo/rails/app/views/components/app-update.html.erb` to try it.

## bridgekit 0.11.0 pages

`calendar-event`, `subtitle` and `tab-badge` are listed as "0.11.0" until
that release is merged; their pages turn on by themselves once
`Bridgekit::CalendarEvent`, `Bridgekit::Subtitle` and `Bridgekit::TabBadge`
exist. Push's badge and notification-tap routing come with that release too;
the shells' app-side wiring for tap routing is a follow-up then.

## Adding a page

1. A line in `CATALOGUE` in `demo/rails/app/models/demo_component.rb`.
2. `demo/rails/app/views/components/<slug>.html.erb`, starting with
   `<%= render "intro" %>`.
3. Any `Info.plist` key, Android permission or icon drawable the component
   needs, in the shells.
