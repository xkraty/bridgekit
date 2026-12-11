# shortcuts

The app icon's quick actions, the menu a long press on the home screen
shows: "New booking", "Today", "Scan ticket". The page sets them, so
they follow what the signed-in person can do, and clears them on
sign-out.

| Half | File |
|---|---|
| Rails | `Bridgekit::Shortcuts` (`app/components/bridgekit/shortcuts.rb`) |
| Web | `bridgekit--shortcuts` (`app/javascript/bridgekit/controllers/shortcuts_controller.js`) |
| iOS | `ShortcutsComponent` (`ios/Sources/Bridgekit/ShortcutsComponent.swift`) |
| Android | `ShortcutsComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ShortcutsComponent.kt`) |

## Markup

In the layout, for signed-in people:

```erb
<%= render Bridgekit::Shortcuts.new(items: [
      { title: "New booking", href: new_booking_path, icon: "plus" },
      { title: "Today", href: agenda_path(date: :today), icon: "calendar", subtitle: "Your agenda" }
    ]) if authenticated? %>
```

On the signed-out page: `<%= render Bridgekit::Shortcuts.new(items: []) %>`.

| Item key | Meaning |
|---|---|
| `title:` | Required. |
| `href:` | Required: a path or URL on the app's own site; others are dropped. |
| `subtitle:` | A second line. |
| `icon:` | An image the app ships, else an SF Symbol (iOS). |

At most four (more raise). It renders an empty hidden element; the app
only rewrites its shortcuts when they changed.

## Routing a tapped shortcut

The tap reaches the app, not the page. In the scene delegate:

```swift
func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
    guard let url = ShortcutsComponent.url(for: shortcutItem) else { return false }
    navigator.route(url)
    return true
}

func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    // … set up the window and navigator, then:
    if let item = connectionOptions.shortcutItem, let url = ShortcutsComponent.url(for: item) {
        navigator.route(url)
    }
}
```

`url(for:)` is nil for the app's own static shortcuts, which keep working.

## Web fallback

None needed: nothing shows.

## Messages

Web → native: `set` with `{ "items": [{ "title": "New booking", "url": "https://app.example.com/bookings/new", "icon": "plus" }] }`.
No reply.

## Native rendering

- **iOS:** `UIApplication.shared.shortcutItems`, of type
  `dev.bridgekit.shortcut` with the URL in `userInfo`.
- **Android:** Dynamic shortcuts (`ShortcutManagerCompat`) that start the launcher activity with the URL. The icon is a drawable the app ships, by name. Route it in the activity's `onCreate` (once the navigator is ready) and `onNewIntent`:

  ```kotlin
  ShortcutsComponent.url(intent)?.let { delegate.navigator.route(it) }
  ```
