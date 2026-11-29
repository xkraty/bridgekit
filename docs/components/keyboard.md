# keyboard

Turns off the input accessory toolbar (↑ ↓ Done) iOS shows above the
keyboard for a web page's fields. Use it on a chat-like page, where the bar
eats space and the arrows mean nothing.

| Half | File |
|---|---|
| Rails | `Bridgekit::Keyboard` (`app/components/bridgekit/keyboard.rb`) |
| Web | `bridgekit--keyboard` (`app/javascript/bridgekit/controllers/keyboard_controller.js`) |
| iOS | `KeyboardComponent` (`ios/Sources/Bridgekit/KeyboardComponent.swift`) |
| Android | `KeyboardComponent` (`android/bridgekit/src/main/java/dev/bridgekit/KeyboardComponent.kt`), a no-op |

## Markup

```erb
<%= render Bridgekit::Keyboard.new(toolbar: false) %>
```

`toolbar: true`, the default, renders nothing, so a layout can pass a
per-page value: `Bridgekit::Keyboard.new(toolbar: !content_for?(:chat))`.
The page turns the bar off while it shows; leaving it turns the bar back on.

## Web fallback

None needed: browsers have no such bar, and the element is hidden and empty.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ toolbar: false }` | On connect and on a cache restore. |
| `disconnect` | `{}` | The element left the page. |

No reply.

## Native rendering

- **iOS:** WKWebView has no setting for the bar. It is the
  `inputAccessoryView` of the web view's content view (WebKit's private
  `WKContentView`), so that view gets a runtime subclass whose
  `inputAccessoryView` is `nil`, swapped in with `object_setClass` and back
  on `disconnect`. A field with focus gets `reloadInputViews()`, so the bar
  goes at once. No private method is called, and Capacitor's Keyboard
  plugin (`hideFormAccessoryBar`) ships the same technique on the App
  Store. It leans on WebKit's internals: if a future iOS renames the view,
  the bar simply shows; if something else swaps the view's class after
  bridgekit (key-value observing does), the bar can stay off on that web
  view until the page reloads it. The web view is the one a navigator's screens share, so the
  `disconnect` turns the bar back on whichever screen receives it.
- **Android:** draws no such bar. The component is registered so the web
  half loads in both apps alike, and ignores its messages.
