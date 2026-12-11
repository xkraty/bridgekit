# theme

Forces the app into light or dark mode from the page, for a "Theme:
light / dark / system" setting. Based on the theme component of
[joemasilotti/bridge-components](https://github.com/joemasilotti/bridge-components)
(MIT); its markup works unchanged.

| Half | File |
|---|---|
| Web | `bridgekit--theme` (`app/javascript/bridgekit/controllers/theme_controller.js`) |
| iOS | `ThemeComponent` (`ios/Sources/Bridgekit/ThemeComponent.swift`) |
| Android | `ThemeComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ThemeComponent.kt`) |

## Markup

```erb
<div data-controller="bridgekit--theme" data-bridgekit--theme-theme-value="<%= current_user.theme %>"></div>
```

`"light"` or `"dark"` forces that mode; anything else (`""`) follows the
system. A change to the value (a Turbo morph, or a Stimulus controller of
the app's setting it) is sent again, so a settings switch takes effect at
once. Put it in the layout to keep the choice on every page.

## Web fallback

None: the page styles itself in browsers.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ theme }` | When the element appears, and when the value changes. |

No reply. A change is posted to the app's native code as `.themeChanged`
(iOS, a `UIUserInterfaceStyle`) or `BridgekitEvent.ThemeChanged` (Android,
the `AppCompatDelegate` night mode); see [events](../events.md).

## Native rendering

- **iOS:** `overrideUserInterfaceStyle` on every window of the app.
- **Android:** `AppCompatDelegate.setDefaultNightMode`, which recreates the
  activities. If the toolbar's back arrow doesn't follow a forced dark mode,
  tint it in `values-night/themes.xml`:

  ```xml
  <item name="toolbarNavigationButtonStyle">@style/Toolbar.Navigation.Tinted</item>
  <style name="Toolbar.Navigation.Tinted" parent="Widget.AppCompat.Toolbar.Button.Navigation">
      <item name="tint">?colorOnSurface</item>
  </style>
  ```
