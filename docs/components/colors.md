# Colours

The native buttons of `nav-button`, `toolbar`, `fab` and `share` take a
colour from the page, one button at a time, and the app sets one for all of
them. (`share` takes it as `data-bridge-color`, its upstream attribute.)

```erb
<% bar.with_button title: "Delete", icon: "trash", click: "#delete", color: "#d33" %>
<%= render Bridgekit::Fab.new(title: "New booking", icon: "plus", href: new_booking_path, color: "BrandGreen") %>
```

`color:` (the item's `data-bridge-color`) is either a hex colour, `#RGB`,
`#RRGGBB` or `#RRGGBBAA`, or the name of a colour the app ships, so it can
differ in dark mode:

| Platform | A name is | The app-wide default | Without either |
|---|---|---|---|
| iOS | A colour set in the asset catalog (in `Bridgekit.iconBundle`) | `Bridgekit.tint = UIColor(…)`, else a colour set named `BridgekitTint` | The system tint (the app's `AccentColor`) |
| Android | A colour resource (`R.color.<name>`, named as icons are) | `Bridgekit.tint = 0xFF…`, else a colour resource named `bridgekit_tint` | The theme's colours |

What the colour paints: a nav-bar button's icon or title, a toolbar
button's icon or title, and the fab's fill (and the toolbar's primary
button's on Android). A name or hex the platform
can't read means no colour, never a crash. Menus (`menu`, `title-menu`, the
toolbar's "⋯") keep the system's look; mark an item `destructive:` for red.

`tab-action` keeps its own `ios_tint:`, which paints the icon in the tab
bar.

Apps can read a page's colour the same way in their own native code:
`Bridgekit.color(named:)` on iOS, `Bridgekit.color(context, name)` on Android.
