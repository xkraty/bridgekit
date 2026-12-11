# permissions

What the person allowed the app: notifications, contacts, camera and
location, each `granted`, `limited`, `denied` or `undetermined` (never
asked). For a settings screen that explains why pushes don't arrive, and
offers the one fix there is after a "no": the app's page in the phone's
Settings. It only reads; each component that needs a permission asks for
it (push, contacts).

| Half | File |
|---|---|
| Rails | `Bridgekit::Permissions` (`app/components/bridgekit/permissions.rb`) |
| Web | `bridgekit--permissions` (`app/javascript/bridgekit/controllers/permissions_controller.js`) |
| iOS | `PermissionsComponent` (`ios/Sources/Bridgekit/PermissionsComponent.swift`) |
| Android | `PermissionsComponent` (`android/bridgekit/src/main/java/dev/bridgekit/PermissionsComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::Permissions.new(class: "notifications-off") do %>
  <p>Notifications are off for this app.</p>
  <%= button_tag "Open Settings", type: :button, data: Bridgekit::Permissions.settings_data %>
<% end %>
```

```css
.notifications-off { display: none; }
.notifications-off[data-bridgekit--permissions-notifications-value="denied"] { display: block; }
```

The element shows only in the apps (`data-bridgekit-requires="permissions"`).
Each status is set on it as `data-bridgekit--permissions-<name>-value`
(`notifications`, `contacts`, `camera`, `location`), for CSS, and sent as
`bridgekit--permissions:status` with `{ notifications, contacts, camera,
location }` in `event.detail`. Both update when the person comes back to
the app, from Settings or anywhere else.

| Option | Default | Meaning |
|---|---|---|
| block | none | What the element holds. |
| `tag:` | `:div` | The element's tag. |
| `class:`, `data:`, … | | Passed to the element. |

`Bridgekit::Permissions.settings_data(data:)` is the data: hash for a
button inside the element that opens the app's page in Settings. It merges
the button's own data.

| Status | iOS |
|---|---|
| `granted` | Authorized (and provisional/ephemeral notifications; location "when in use" or "always" with precise location) |
| `limited` | Contacts: limited access (iOS 18). Location: approximate only |
| `denied` | Denied, or restricted (Screen Time, a managed phone) |
| `undetermined` | Never asked |

## Web fallback

None: the element is hidden in browsers and in app builds without the
component.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{}` | When the element appears. Answered at once, and again each time the app comes back to the foreground. |
| `settings` | `{}` | The `settings` action: opens the app's page in Settings. No reply; the `connect` answer follows when the person is back. |
| `disconnect` | `{}` | The element went away: no more answers. |

Native → web, the reply to `connect`:

```json
{ "notifications": "denied", "contacts": "limited", "camera": "undetermined", "location": "granted" }
```

## Native rendering

- **iOS:** `UNUserNotificationCenter.notificationSettings()`,
  `CNContactStore.authorizationStatus(for: .contacts)`,
  `AVCaptureDevice.authorizationStatus(for: .video)` and
  `CLLocationManager`'s `authorizationStatus` and `accuracyAuthorization`.
  No prompt and no `Info.plist` key: reading a status needs neither.
  Settings opens at `UIApplication.openSettingsURLString`, the app's own
  page, where the Notifications row is; iOS has no public link straight to
  it.
- **Android:** notifications as `push` reads them;
  `READ_CONTACTS`, `CAMERA` and `ACCESS_FINE_LOCATION` (coarse alone is
  `limited`) through `checkSelfPermission`. Android doesn't say whether a
  permission was ever asked, so `denied` is what the app can tell: a
  refusal Android may still ask about again, or a permission the manifest
  doesn't declare. bridgekit remembers its own prompts (push, contacts),
  so a "don't ask again" there reads `denied`. For a prompt of the app's
  own (the camera behind a file input, say), call
  `Bridgekit.permissionAsked(context, Manifest.permission.CAMERA)` when
  it asks; otherwise a "don't ask again" there reads `undetermined`.
  Settings opens at
  `ACTION_APPLICATION_DETAILS_SETTINGS`, the app's page.
