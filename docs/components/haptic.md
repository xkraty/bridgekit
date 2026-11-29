# haptic

A haptic from the page: a tap's selection tick, a success buzz, an error.

| Half | File |
|---|---|
| Rails | `Bridgekit::Haptic` (`app/components/bridgekit/haptic.rb`) |
| Web | `bridgekit--haptic` (`app/javascript/bridgekit/controllers/haptic_controller.js`) |
| iOS | `HapticComponent` (`ios/Sources/Bridgekit/HapticComponent.swift`) |
| Android | `HapticComponent` (`android/bridgekit/src/main/java/dev/bridgekit/HapticComponent.kt`) |

## Markup

On an element of the app's, with `Bridgekit::Haptic.data`:

```erb
<%= button_to "Confirm", booking_confirmation_path(@booking),
      form: { data: Bridgekit::Haptic.data(:success, on: "turbo:submit-end") } %>
<%= link_to "Day", day_path, data: Bridgekit::Haptic.data(:selection, data: { turbo_action: "replace" }) %>
```

Or as a wrapper: a click anywhere inside plays it.

```erb
<%= render Bridgekit::Haptic.new(type: :selection, class: "chips") do %>
  …chips…
<% end %>
<%= render Bridgekit::Haptic.new(type: :error, on: :connect) %>  <%# plays when the page shows %>
```

| Option | Default | Meaning |
|---|---|---|
| type (`data`'s first argument, `type:`) | `:success` | `:success`, `:warning`, `:error`, `:selection`, `:light`, `:medium`, `:heavy`. Anything else raises. |
| `on:` | `:click` | The Stimulus event that plays it: `:click`, any event name (`"turbo:submit-end"`, `"change"`), or `:connect` to play once when the element appears. |
| `data:` (`Haptic.data`) | | The element's own data, merged: its `controller` and `action` are kept beside bridgekit's. |
| `tag:` (`Haptic.new`) | `:span` | The wrapper element. |

An action can override the type with a Stimulus action parameter:
`data-bridgekit--haptic-type-param="error"`.

## Web fallback

There's nothing to hide: in browsers the controller never loads and the
element works as it did.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `play` | `{ type }` | On the `on:` event; with `on: :connect`, once per element (not again from Turbo's cache or its preview). |

No reply. A type the native side doesn't know plays nothing.

## Native rendering

| Type | iOS | Android (11+) | Android 9–10 |
|---|---|---|---|
| `success` | `UINotificationFeedbackGenerator` `.success` | `CONFIRM` | `VIRTUAL_KEY` |
| `warning` | `.warning` | `REJECT` | `LONG_PRESS` |
| `error` | `.error` | `REJECT` | `LONG_PRESS` |
| `selection` | `UISelectionFeedbackGenerator` | `CLOCK_TICK` | `CLOCK_TICK` |
| `light` / `medium` / `heavy` | `UIImpactFeedbackGenerator` `.light` / `.medium` / `.heavy` | `KEYBOARD_TAP` / `VIRTUAL_KEY` / `LONG_PRESS` | same |

Android plays `View.performHapticFeedback` on the web view. That needs no
`VIBRATE` permission and honours the person's touch-feedback setting.
Android has no separate warning. iOS plays nothing with System Haptics off,
and neither simulator plays anything: try haptics on a device.
