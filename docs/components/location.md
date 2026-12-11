# location

A button that asks for the phone's position once and fills form fields
with it: a check-in, a "Use my location" next to an address, a search
near me.

| Half | File |
|---|---|
| Rails | `Bridgekit::Location` (`app/components/bridgekit/location.rb`) |
| Web | `bridgekit--location` (`app/javascript/bridgekit/controllers/location_controller.js`) |
| iOS | `LocationComponent` (`ios/Sources/Bridgekit/LocationComponent.swift`) |
| Android | `LocationComponent` (`android/bridgekit/src/main/java/dev/bridgekit/LocationComponent.kt`) |

## Markup

```erb
<%= form.hidden_field :latitude %>
<%= form.hidden_field :longitude %>
<%= render Bridgekit::Location.new(label: "Use my location",
      fields: { latitude: "#place_latitude", longitude: "#place_longitude" }) %>
```

| Option | Default | Meaning |
|---|---|---|
| `fields:` | `{}` | CSS selectors for `latitude`, `longitude` and `accuracy` (metres), looked up inside the button's form first. Each gets bubbling `input` and `change` events. |
| `precise:` | `true` | `false` asks for an approximate position (about a kilometre), which is quicker and kinder to the battery. |
| `label:` | | The button's text; a block is its content instead. |

While locating, the button has `aria-busy="true"`, for a spinner in CSS.
`bridgekit--location:result` fires with `{ status, latitude?, longitude?,
accuracy? }` and, on success, `bridgekit--location:located` with the
position. Coordinates are strings with 6 decimals (about 10 cm).

## Web fallback

None: the button is hidden in browsers and in app builds without the
component.

## Messages

Web → native: `locate` with `{ "precise": true }`.

Native → web, the reply:

```json
{ "status": "located", "latitude": 28.1235459, "longitude": -15.4362574, "accuracy": 12 }
```

`status` is `located`, `denied` or `unavailable` (location off, no fix).

## Native rendering

- **iOS:** `CLLocationManager.requestLocation()` after asking for "while
  using the app" permission the first time. The app's `Info.plist` needs
  `NSLocationWhenInUseUsageDescription`. A person who allowed only an
  approximate location gets one; `permissions` reports that as `limited`.
- **Android:** Asks for `ACCESS_FINE_LOCATION` with `ACCESS_COARSE_LOCATION` (so the person can pick approximate), or coarse alone when not precise; declare them in the app's manifest. Then `LocationManagerCompat.getCurrentLocation` on the fused provider (Android 12+), else GPS or the network: no Play services needed.
