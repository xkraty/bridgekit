# lock

Locks the app behind Face ID, Touch ID, a fingerprint or the phone's
passcode: when it starts, and when it comes back after a while in the
background. It is something the person turns on, per phone. The setting lives on the
device, not in their account. The page only renders the switch.

| Half | File |
|---|---|
| Rails | `Bridgekit::Lock` (`app/components/bridgekit/lock.rb`) |
| Web | `bridgekit--lock` (`app/javascript/bridgekit/controllers/lock_controller.js`) |
| iOS | `LockComponent`, `AppLock` (`ios/Sources/Bridgekit/LockComponent.swift`) |
| Android | `LockComponent`, `AppLock` (`android/bridgekit/src/main/java/dev/bridgekit/LockComponent.kt`) |

## Markup

On a settings page, around the app's own switch:

```erb
<%= render Bridgekit::Lock.new(title: "Unlock Example", button: "Unlock", after: 1.minute) do %>
  <%= label_tag :lock do %>
    <%= check_box_tag :lock, "1", false, data: Bridgekit::Lock.toggle_data %>
    Lock with Face ID
  <% end %>
<% end %>
```

`Lock.new` options:

| Option | Default | Meaning |
|---|---|---|
| `title:` | `"Unlock"` | What the system prompt and the lock screen say: iOS's Face ID reason, Android's prompt title. |
| `button:` | `"Unlock"` | The lock screen's button, for trying again after a cancel. |
| `after:` | `60` | How long the app may stay in the background before it locks, in seconds (or a Duration), 0–3600. 0 locks every time it leaves. |
| `tag:` | `:div` | The element's tag. |
| `class:`, `data:`, `aria:`, … | | Passed to the element. A `data: { controller: }` is added to bridgekit's, not replaced. |

The strings are stored on the phone with the setting, because the lock
screen shows them before any page loads. Pass them in the person's
language. Each visit to the page with the switch refreshes them.

`Lock.toggle_data` goes on a checkbox inside: the controller checks it when
the lock is on and disables it where the phone can't lock (no passcode set).
Turning it on asks for Face ID (or the passcode) first, so a person can't
lock themself out. A cancel leaves it off.

### Turning it off on sign-out

The lock belongs to the phone, not to the account, so signing out doesn't
clear it on its own. Put `Bridgekit::Lock.disable_data` on the sign-out
form. It turns the lock off on the form's `turbo:submit-end` when the
submission succeeded, so a cancelled confirm or a failed sign-out leaves it on:

```erb
<%= button_to "Sign out", session_path, method: :delete, form: { data: Bridgekit::Lock.disable_data } %>
```

or call `AppLock.shared.disable()` (iOS) / `AppLock.disable(context)`
(Android) from the app's own sign-out handler.

### The phone's lock kind

The element gets `data-bridgekit--lock-kind-value` and
`data-bridgekit--lock-enabled-value` for CSS, and dispatches
`bridgekit--lock:status` with `{ available, kind, enabled }` whenever they
change. `kind` is one of:

| Kind | Where | Say |
|---|---|---|
| `faceID` | iOS | Face ID |
| `touchID` | iOS | Touch ID |
| `opticID` | Vision Pro | Optic ID |
| `fingerprint` | Android, fingerprint reader only | Fingerprint |
| `face` | Android, face unlock only | Face unlock |
| `biometrics` | Android, both or unknown | Fingerprint or face |
| `passcode` | No biometrics enrolled | Passcode / PIN |
| `none` | No passcode set: `available` is false | |

```erb
<span class="hidden group-data-[bridgekit--lock-kind-value=faceID]:inline">Face ID</span>
```

## Web fallback

None. In browsers, and in app builds without the native half, the element
is hidden (`data-bridgekit-requires="lock"`). `disable_data` on a sign-out
form does nothing there and hides nothing.

## Messages

Web → native, each answered with a reply:

| Event | Data | When |
|---|---|---|
| `connect` | `{ title?, button?, after? }` | When the element connects. While the lock is on, the strings and `after` it carries replace the stored ones. |
| `enable` | `{ title, button, after }` | The switch turned on. Asks for Face ID (or the passcode) first. |
| `disable` | `{}` | The switch turned off, or `disable_data`'s form signed out. |

Native → web, the reply to each:

```json
{ "available": true, "kind": "faceID", "enabled": true, "after": 60 }
```

`enabled` is the state after the message: false after a cancelled
`enable`.

## Native rendering

The app installs the lock once at launch, before it shows a page, so a cold
start locks before the first frame:

- **iOS:** `AppLock.shared.install()` in
  `application(_:didFinishLaunchingWithOptions:)`.
- **Android:** `AppLock.install(this)` in `Application.onCreate`.

When it's on:

- **Locks** on every launch, and when the app comes back after `after`
  seconds or more in the background. The system prompt opens at once, once
  per return. After a cancel, the lock screen (the system background, a lock
  symbol, `title` and the `button`) waits for a tap to ask again, and the
  next return prompts again however short the trip. Face ID's own sheet,
  Android's prompt and the PIN screen don't count as leaving the app. On
  Android a trip out under about a second isn't counted (ProcessLifecycleOwner
  waits 700 ms), so `after: 0` locks after any longer trip.
- **Keeps the page out of reach:** the lock screen is a window of its own,
  above the app's sheets, dialogs and alerts. It takes the key window and
  VoiceOver on iOS. On Android it can't be cancelled, so Back does nothing.
- **Falls back to the passcode:** `.deviceOwnerAuthentication` on iOS,
  `BIOMETRIC_WEAK or DEVICE_CREDENTIAL` on Android, so a failed face still
  gets in with the PIN.
- **Hides the app in the app switcher:** iOS covers the screen as the app
  leaves the foreground (Control Center and notification pulls included).
  Android 13+ turns off the recents screenshot. Before 13 the screenshot
  stays, because `FLAG_SECURE` would also block the person's own
  screenshots.
- **Unlocks for good** if the phone no longer has a passcode at all: there
  is nothing to check against. The setting turns off, and the switch shows it.

iOS: the app sets `NSFaceIDUsageDescription` in its `Info.plist`. Without
it bridgekit reports `available: false` and logs a fault instead of letting
the system refuse Face ID. A background launch before the phone's first
unlock after a reboot can't read the setting yet, so the launch's lock is
decided when the person opens the app.

Android: the library depends on `androidx.biometric` and
`androidx.lifecycle:lifecycle-process`, and needs no permission. `install`
starts ProcessLifecycleOwner itself, so an app that removed androidx.startup's
provider still gets the events. Only a `FragmentActivity` is covered
(Hotwire's `HotwireActivity` is one): another activity, such as a library's
sign-in or billing screen, can't show BiometricPrompt, so it isn't locked,
and the app locks when the person is back on a `FragmentActivity`.

Both: a page that sends `connect` before `install` ran installs the lock
then, and logs a warning. A cold start isn't locked in that case.
