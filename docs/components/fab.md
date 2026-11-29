# fab

The page's primary action as a native floating action button: "New
booking" on the agenda.

| Half | File |
|---|---|
| Rails | `Bridgekit::Fab` (`app/components/bridgekit/fab.rb`) |
| Web | `bridgekit--fab` (`app/javascript/bridgekit/controllers/fab_controller.js`) |
| iOS | `FabComponent` (`ios/Sources/Bridgekit/FabComponent.swift`) |
| Android | `FabComponent` (`android/bridgekit/src/main/java/dev/bridgekit/FabComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::Fab.new(title: "New booking", icon: "plus", href: new_booking_path, class: "button") %>
<%= render Bridgekit::Fab.new(title: "Compose", ios_icon: "square.and.pencil", android_icon: "edit",
                              click: "#compose", extended: true) %>
```

| Option | Default | Meaning |
|---|---|---|
| `title:` | required | The accessibility label, the visible label when `extended:`, and the web label unless a block is given. |
| `icon:` | required | The button's icon (see [icons](icons.md)), or `ios_icon:` and `android_icon:`. |
| `href:` / `click:` | | Where it goes, or the CSS selector of an element it clicks. Exactly one. |
| `extended:` | `false` | A wider button with the icon and the title. |
| `action:` | none | The link's Turbo action. |
| `class:`, `data:`, … | | Passed to the link or button. |

One FAB per screen: the last one connected wins.

## Web fallback

The link (or button) is the action in browsers, styled by the app. Its
wrapper is `display: contents`, so it lays out as if it stood alone.
`bridgekit.css` hides it in a shell with `fab`.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ title, iosIcon?, androidIcon?, extended }` | On connect, on a cache restore, and after a change to the item's `data-bridge-*` attributes. |
| `disconnect` | `{}` | The element left the page. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{}` | Clicks the link or button. |

Showing the same button twice is a no-op; `disconnect` removes it. On
Android it doesn't outlive the page that sent it (see
[title-menu](title-menu.md#messages)).

## Native rendering

- **iOS:** a `UIButton` on the screen's view, 16 pt in from the trailing
  edge and the bottom of the safe area, which ends above the tab bar. It is
  a 56 pt circle with the icon, or a capsule with icon and title when
  extended (or when the icon isn't found). It uses `.prominentGlass()`
  (Liquid Glass) on iOS 26, and `.filled()` with a shadow before, in the
  app's tint colour. It fades out while the keyboard is up.
- **Android:** a Material `FloatingActionButton`, or an
  `ExtendedFloatingActionButton` when extended. It sits at the bottom end
  of the screen's `HotwireView` (above the bottom navigation), 16 dp in,
  plus whatever part of the system navigation bar overlaps it. It hides
  while the keyboard is up. It needs a Material Components or Material 3
  app theme, and takes the theme's colours.
