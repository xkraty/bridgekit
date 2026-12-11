# app-update

An "Update the app" banner that shows only in app builds older than a
minimum version, with a button to the store. Hotwire's user agent doesn't
carry the app's version, so the page asks the app. Also handy to send
the version to the server.

| Half | File |
|---|---|
| Rails | `Bridgekit::AppUpdate` (`app/components/bridgekit/app_update.rb`) |
| Web | `bridgekit--app-update` (`app/javascript/bridgekit/controllers/app_update_controller.js`) |
| iOS | `AppUpdateComponent` (`ios/Sources/Bridgekit/AppUpdateComponent.swift`) |
| Android | `AppUpdateComponent` (`android/bridgekit/src/main/java/dev/bridgekit/AppUpdateComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::AppUpdate.new(minimum: { ios: "1.4.0", android: "1.3.2" }, app_store_id: "6450000000", class: "banner") do %>
  <p>This version of the app is out of date.</p>
  <%= button_tag "Update", type: :button, data: Bridgekit::AppUpdate.update_data %>
<% end %>
```

| Option | Default | Meaning |
|---|---|---|
| `minimum:` | | One version for both apps (`"1.4.0"`) or `{ ios:, android: }`. Compared number by number: `1.10` is after `1.9`. |
| `app_store_id:` | | The app's Apple ID, the number in its App Store link. |
| `tag:` | `:div` | The element's tag. |
| `class:`, `data:`, … | | Passed to the element. |

The element is `hidden` until the app says it is older than the minimum.
It gets `data-bridgekit--app-update-version-value` and `…-outdated-value`,
and `bridgekit--app-update:status` fires with `{ platform, version, build,
outdated }` on every page, with or without a minimum.

`Bridgekit::AppUpdate.update_data(data:)` is the data: hash for the
update button inside the element.

## Web fallback

The element stays hidden.

## Messages

Web → native: `status` with `{}`, answered with `{ "platform": "ios",
"version": "1.3.2", "build": "57" }`; `update` with `{ "appStoreId":
"6450000000" }`, no reply.

## Native rendering

- **iOS:** `CFBundleShortVersionString` and `CFBundleVersion`; the store
  opens at `itms-apps://apps.apple.com/app/id…`.
- **Android:** `versionName` and `versionCode`. Update starts Google Play's immediate in-app update when Play offers one, else opens the app's Play page; `app_store_id:` isn't needed.
