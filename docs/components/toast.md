# toast

A short message as a native toast: a Rails flash, a "Saved". It has an
optional error style.

| Half | File |
|---|---|
| Rails | `Bridgekit::Toast` (`app/components/bridgekit/toast.rb`) |
| Web | `bridgekit--toast` (`app/javascript/bridgekit/controllers/toast_controller.js`) |
| iOS | `ToastComponent` (`ios/Sources/Bridgekit/ToastComponent.swift`) |
| Android | `ToastComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ToastComponent.kt`) |

## Markup

Once in the layout, where the flash goes:

```erb
<%= render Bridgekit::Toast.new(message: notice, class: "flash") %>
<%= render Bridgekit::Toast.new(message: alert, style: :error, haptic: :error, class: "flash flash--alert") %>
```

| Option | Default | Meaning |
|---|---|---|
| `message:` | none | The text. A blank message renders nothing, so `notice` can be passed as is. |
| `style:` | `:default` | `:error` for a red toast. |
| `duration:` | `4` | Seconds on screen, 1 to 10. |
| `haptic:` | none | A [haptic](haptic.md) type to play when it shows, e.g. `:success` or `:error`. |
| `tag:` | `:div` | The element. |
| `class:`, `data:`, … | | Passed to the element. A `data: { controller: }` is added to bridgekit's. |

A block is the web flash's content instead of `message:`. The native toast
then shows the block's text.

A toast appended by a Turbo Stream (`turbo_stream.append "flashes", Bridgekit::Toast.new(...)`)
shows when it connects, so in-place updates can toast too.

Keep alerts that need reading (a form error) in the page. A toast is gone
in seconds.

## Web fallback

In browsers the element is the page's own flash, styled by the app.
`bridgekit.css` hides it in a shell that registered `toast`.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `show` | `{ message: string, style: "default" \| "error", duration: number }` | Once per element, when it connects. |

No reply.

Each element toasts once. The controller marks it (`data-bridgekit-done="toast"`),
so Turbo's snapshot carries the mark: going back to the page doesn't toast
again, and neither does Turbo's cache preview.

## Native rendering

- **iOS:** UIKit has no toast, so bridgekit draws one. It is a capsule at
  the top of the screen, under the navigation bar, in inverted colours
  (`.label` background) with `checkmark.circle.fill`. The error style is
  `.systemRed` with `exclamationmark.circle.fill`. It slides down and fades
  in (fades only under Reduce Motion), and leaves after `duration`, on a
  tap, or on an upward swipe. VoiceOver announces it. It uses Dynamic Type.
- **Android:** a Material `Snackbar` for `duration`, anchored above
  bridgekit's [FAB](fab.md) when one shows, else above the app's bottom
  navigation. The error style takes the theme's `colorErrorContainer` /
  `colorOnErrorContainer`. TalkBack announces it.

A new toast replaces the one showing, on both platforms.
