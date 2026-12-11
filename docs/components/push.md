# push

Push notifications: asks the person for permission, gets this install's
device token (APNs on iOS, FCM on Android) and hands it to the page, which
POSTs it to the server with the signed-in session. The server owns the
device to whoever is signed in and sends the pushes (Action Push Native,
Noticed, Rpush…); bridgekit only gets the token there.

| Half | File |
|---|---|
| Rails | `Bridgekit::Push` (`app/components/bridgekit/push.rb`) |
| Web | `bridgekit--push` (`app/javascript/bridgekit/controllers/push_controller.js`) |
| iOS | `PushComponent`, `Push` (`ios/Sources/Bridgekit/PushComponent.swift`) |
| Android | `PushComponent`, `Push` (`android/bridgekit/src/main/java/dev/bridgekit/PushComponent.kt`) |

## Markup

In the layout, for signed-in people only (a token is owned by an account):

```erb
<% if authenticated? %>
  <%= render Bridgekit::Push.new(url: notification_tokens_path) %>
<% end %>
```

Each page view then sends the token (and the permission) to `url`:

```http
POST /notification_tokens
Content-Type: application/json
X-CSRF-Token: …

{ "notification_token": { "token": "a1b2…", "platform": "apple", "device": "Rita's iPhone", "authorization": "granted" } }
```

| Option | Default | Meaning |
|---|---|---|
| `url:` | none | Where the token is POSTed, with the page's cookies and its CSRF token (`<meta name="csrf-token">`). Without it nothing is POSTed: listen for `bridgekit--push:token` instead. |
| `authorization_url:` | none | Where the permission is POSTed when there is no token (the person said no): the same body with `"token": ""`. Without it a "no" isn't sent. |
| `ask:` | `true` | `true` asks for permission when the element appears (once per install; after that the OS answers by itself). `false` never prompts: the token is sent only if the person already said yes, and a button with `Bridgekit::Push.ask_data` asks. |
| `param:` | `"notification_token"` | The key the body nests under. |
| block | none | What the element shows, in the apps only (`data-bridgekit-requires="push"`). Without one the element is empty and hidden. |
| `class:`, `data:`, … | | Passed to the element. |

`Bridgekit::Push.ask_data(data:)` is the data: hash for a "Turn on
notifications" button of the app's, when `ask: false`. It merges the
button's own data. The button goes inside the `Bridgekit::Push` element
(give it a block), which then shows only in the apps:

```erb
<%= render Bridgekit::Push.new(url: notification_tokens_path, ask: false) do %>
  <%= button_tag "Turn on notifications", type: :button, data: Bridgekit::Push.ask_data %>
<% end %>
```

**When to ask.** iOS shows its prompt once per install; a person who says
no can only change it in Settings. So ask where the person has a reason to
say yes: `ask: true` in the layout if everyone holding the app wants pushes
(they booked through it), else `ask: false` and a button on the screen that
explains them. The `permissions` component shows the state and a link to
Settings for the people who said no.

### The server

Find the device by token and platform and give it to the session's
account on *every* POST, not only on create: a token belongs to an app
install, and when someone else signs in on the same phone the device must
move to them.

```ruby
class NotificationTokensController < ApplicationController
  def create
    device = ApplicationPushDevice.find_or_initialize_by(token: params.dig(:notification_token, :token),
                                                         platform: params.dig(:notification_token, :platform))
    device.update!(owner: Current.user, name: params.dig(:notification_token, :device))
    head :ok
  end
end
```

The POST repeats on every page view and is meant to: tokens rotate (a
restore, a reinstall), and this is how the server hears about it. Make the
action idempotent. The device name is a label for a list of devices, not an
identity.

## Web fallback

None. Browsers never load the controller and nothing is sent.
`data-bridgekit-requires="push"` hides a "Turn on notifications" button
outside the apps.

## Events

On the `Bridgekit::Push` element, after each answer:

| Event | Detail |
|---|---|
| `bridgekit--push:token` | `{ token, platform, device, authorization }`, when there is a token. Cancel it (`preventDefault()`) to POST it yourself. |
| `bridgekit--push:status` | `{ authorization, platform, device }`, every time, token or not. |
| `bridgekit--push:sent` | `{ response }`, after a POST the server accepted (2xx). |
| `bridgekit--push:failed` | `{ response }` or `{ error }`, after one it didn't. Not retried: the next page view sends again. |

`authorization` is `granted`, `denied` or `undetermined`, also set on the
element as `data-bridgekit--push-authorization-value` for CSS.

## Messages

Web → native, each answered with a reply:

| Event | Data | When |
|---|---|---|
| `register` | `{}` | `ask: true`, when the element appears (not from Turbo's cache preview); or the `ask` action. Asks for permission if the person hasn't been asked, then registers. |
| `status` | `{}` | `ask: false`, when the element appears. Never prompts; registers only if permission was already given. |

Native → web, the reply:

```json
{ "authorization": "granted", "platform": "apple", "device": "Rita's iPhone", "token": "a1b2…" }
```

`token` is left out when there is none: no permission, a Simulator, or
registration failed.

## Native rendering

- **iOS:** `UNUserNotificationCenter.requestAuthorization([.alert, .sound,
  .badge])`, then `registerForRemoteNotifications()`. The token arrives at
  the app delegate, which hands it to bridgekit:

  ```swift
  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
      Bridgekit.post(.deviceToken, deviceToken)
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
      Bridgekit.post(.deviceTokenFailed, error)
  }
  ```

  ([events](../events.md); a token posted before the first page asks
  still counts.) Each token is posted back as `.pushToken`, for app code
  that wants it too.
  The component waits up to 10 seconds for it, then answers without a
  token. The token is the hex string of the bytes. `platform` is `apple`;
  `device` is `UIDevice.current.name` ("iPhone" on iOS 16+ without the
  device-name entitlement). Enable the Push Notifications capability; a
  Simulator gets no token. Showing a push in the foreground and opening
  its link on a tap stay the app's (`UNUserNotificationCenterDelegate`).
- **Android:** `POST_NOTIFICATIONS` is asked for on Android 13+ (the app
  declares it in its manifest); before 13 notifications are on unless the
  person turned them off. The token comes from
  `FirebaseMessaging.getInstance().token`. bridgekit compiles against
  `firebase-messaging` but doesn't ship it, so the app adds
  `com.google.firebase:firebase-messaging` and its `google-services.json`;
  without them the reply has no token. A rotated token from the app's
  `FirebaseMessagingService`:

  ```kotlin
  override fun onNewToken(token: String) = Bridgekit.post(BridgekitEvent.DeviceToken, token)
  ```

  `platform` is `google`; `device` is the maker and model ("Google Pixel
  9"). Showing a push while the app is open, and opening its link on a tap,
  stay the app's (its `FirebaseMessagingService` and launch intent).
