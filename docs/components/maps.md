# maps

A link to a place that opens in the person's maps app: Apple Maps,
Google Maps or Waze, whichever are installed, with a choice when there
are several. Directions from where the person is, on request.

| Half | File |
|---|---|
| Rails | `Bridgekit::MapsLink` (`app/components/bridgekit/maps_link.rb`) |
| Web | `bridgekit--maps` (`app/javascript/bridgekit/controllers/maps_controller.js`) |
| iOS | `MapsComponent` (`ios/Sources/Bridgekit/MapsComponent.swift`) |
| Android | `MapsComponent` (`android/bridgekit/src/main/java/dev/bridgekit/MapsComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::MapsLink.new(address: @salon.address, name: @salon.name) do %>
  <%= @salon.address %>
<% end %>

<%= render Bridgekit::MapsLink.new(latitude: @salon.latitude, longitude: @salon.longitude, name: @salon.name,
      directions: true, label: "Directions", class: "btn") %>
```

| Option | Default | Meaning |
|---|---|---|
| `address:` | | The place's address. |
| `latitude:`, `longitude:` | | The place's coordinates; they win over the address where an app takes both. An address or both coordinates are required. |
| `name:` | | Labels the pin and the chooser. |
| `directions:` | `false` | A route from the person's position rather than the place. |
| `label:` | the name, else the address | The link's text; a block is its content instead. |

## Web fallback

The link opens Google Maps' cross-platform URL
(`https://www.google.com/maps/search/?api=1&query=…`, or `/dir/` for
directions), in a new tab.

## Messages

Web → native: `open` with `{ "address": "…", "latitude": 28.12, "longitude": -15.43, "name": "…", "directions": true, "rect": {…} }`
(`rect`: the link's box, where the chooser points on iPad). No reply.

## Native rendering

- **iOS:** Apple Maps (`maps.apple.com`), Google Maps (`comgooglemaps://`)
  and Waze (`waze.com/ul`). iOS tells an app whether Google Maps or Waze is
  installed only for the schemes in its `Info.plist`:

  ```xml
  <key>LSApplicationQueriesSchemes</key>
  <array><string>comgooglemaps</string><string>waze</string></array>
  ```

  Without them, or with only Apple Maps, it opens straight away;
  otherwise an action sheet offers the apps.
- **Android:** A `geo:` URI through the system's chooser, which offers every maps app installed (Google Maps, Waze, Organic Maps…). Directions open Google Maps' universal URL: its app, else the browser.
