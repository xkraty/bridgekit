# subtitle

A line under the screen's native title: the day an agenda shows, "5
appointments", the last sync. The title stays the page's `<title>`.

| Half | File |
|---|---|
| Rails | `Bridgekit::Subtitle` (`app/components/bridgekit/subtitle.rb`) |
| Web | `bridgekit--subtitle` (`app/javascript/bridgekit/controllers/subtitle_controller.js`) |
| iOS | `SubtitleComponent` (`ios/Sources/Bridgekit/SubtitleComponent.swift`), iOS 26+ |
| Android | `SubtitleComponent` (`android/bridgekit/src/main/java/dev/bridgekit/SubtitleComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::Subtitle.new(l(@date, format: :long)) %>
```

A blank text renders nothing. Extra options (`class:`, `data:`, …) go to
the hidden element.

## Web fallback

None: the element is hidden and empty. Show the same line in the page for
browsers, and hide it in the apps with
`data-bridgekit-replaced-by="subtitle"` if you like (see bridgekit.css).

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ subtitle }` | On connect, on a cache restore, and when the text changes (a Turbo morph). |
| `disconnect` | `{}` | The element left the page. |

No reply.

## Native rendering

- **iOS:** `UINavigationItem.subtitle` and `largeSubtitle`, new in iOS 26.
  Earlier iOS has no subtitle in the bar, and a custom title view would
  fight title-menu, segments and logo for the same place, so the title
  shows alone there. `disconnect` leaves a subtitle the app set itself.
- **Android:** `Toolbar.subtitle`. It doesn't outlive the page that sent
  it, and `disconnect` leaves a subtitle the app set itself.
