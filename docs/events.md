# events

A small channel between the app's own native code and bridgekit's
components, outside any page. A component listens for something only the
app delegate sees (the push token), or tells the app something that
happened in a page (the lock was turned on), without either knowing about
the other.

```swift
// app → bridgekit
Bridgekit.post(.deviceToken, deviceToken)

// bridgekit → app; keep the observation as long as it should run
lockWatch = Bridgekit.observe(.lockEnabled) { enabled in
    analytics.track("lock", enabled)
}
lockWatch.cancel()
```

Every event carries one type of value, which the compiler checks. The last
value of each event is kept: `observe(_:replay: true)` runs at once with it
if there is one, and `Bridgekit.events.last(_:)` reads it. Everything runs
on the main actor.

| Event | Value | Direction | Meaning |
|---|---|---|---|
| `.deviceToken` | `Data` | app → push | APNs' token, from `didRegisterForRemoteNotificationsWithDeviceToken`. |
| `.deviceTokenFailed` | `Error` | app → push | From `didFailToRegisterForRemoteNotificationsWithError`. |
| `.pushToken` | `String` | push → app | The token as the page gets it (hex), each time APNs gives one. |
| `.lockEnabled` | `Bool` | lock → app | The lock was turned on (`true`, after Face ID) or off. |
| `.themeChanged` | `UIUserInterfaceStyle` | theme → app | The page forced light or dark mode, or went back to the system's (`.unspecified`). |

The app can name events of its own, for its own components:

```swift
extension BridgekitEvent where Value == URL {
    static var notificationTapped: BridgekitEvent<URL> { .init("app.notificationTapped") }
}

Bridgekit.post(.notificationTapped, url)                 // AppDelegate
Bridgekit.observe(.notificationTapped, replay: true) { url in navigator.route(url) }   // SceneDelegate
```

`replay: true` is what makes a cold launch work there: the tap arrives
before the scene exists, and the scene still gets it when it starts
listening.

Android has the same channel, on the main thread whichever thread posts:

```kotlin
// FirebaseMessagingService
override fun onNewToken(token: String) = Bridgekit.post(BridgekitEvent.DeviceToken, token)

val watching = Bridgekit.observe(BridgekitEvent.LockEnabled) { enabled -> … }
watching.cancel()
```

| Event | Value | Direction |
|---|---|---|
| `BridgekitEvent.DeviceToken` | `String` | app → push: an FCM token from `onNewToken` |
| `BridgekitEvent.PushToken` | `String` | push → app |
| `BridgekitEvent.LockEnabled` | `Boolean` | lock → app |
| `BridgekitEvent.ThemeChanged` | `Int` | theme → app: the `AppCompatDelegate` night mode |

An app event of its own is `val NotificationTapped = BridgekitEvent<String>("app.notificationTapped")`.
