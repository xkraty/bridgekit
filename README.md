# bridgekit

Hotwire Native bridge components for Rails apps, in three halves that ship
together: a Rails engine (Stimulus controllers, ViewComponents, CSS), a Swift
Package for iOS, and a Gradle library for Android. One tag of this repository
is one message protocol, so the three halves of a component always agree.

The idea behind every component: **the server renders a plain web control,
the app draws a native one from it, and a tap on the native control clicks
the web element.** Whatever the link or button does (a Turbo visit, a form
submit, a dialog) is what the native control does, so behaviour and
permissions stay on the server. An item left out of the HTML is left out of
the native menu. Browsers, and app builds that don't have a component yet,
keep the web control.

```
bridgekit/
├── VERSION                     the one version of all three halves
├── bridgekit.gemspec, lib/, app/, config/   Rails engine (the gem)
├── Package.swift, ios/         Swift Package (SPM needs Package.swift at the root)
├── android/                    Gradle build with the :bridgekit library module
├── jitpack.yml                 how JitPack builds the Android library from a tag
└── docs/components/            each component's options and message contract
```

## Components

| Component | What it draws | iOS | Android | Docs |
|---|---|---|---|---|
| `title-menu` | The navigation bar title as a dropdown: switch person, place, filter | Title-view button opening a `UIMenu` | Toolbar title opening a `PopupMenu` | [title-menu](docs/components/title-menu.md) |
| `segments` | Up to 3 segmented buttons at the top: Día / Semana | `UISegmentedControl` as the title view | `MaterialButtonToggleGroup` in the toolbar | [segments](docs/components/segments.md) |
| `confirm` | Every `data-turbo-confirm` as a native dialog, no markup | `UIAlertController` (an action sheet when destructive) | `MaterialAlertDialogBuilder` | [confirm](docs/components/confirm.md) |
| `contact-picker` | A button that fills form fields from the address book | `CNContactPickerViewController` | `ACTION_PICK` on the contacts provider | [contact-picker](docs/components/contact-picker.md) |
| `contacts` | The address book as `[{ name, phones }]` for the page to list, with permission | `CNContactStore`, limited access honoured | `READ_CONTACTS` asked at runtime, `ContactsContract` | [contacts](docs/components/contacts.md) |

Shared rule for every icon option: an asset the app ships first, then the
system symbol (SF Symbols on iOS). See [icons](docs/components/icons.md).

Replies are camelCase JSON (`givenName`, `index`). On iOS they go through
`Hotwire.config.jsonEncoder`, so an app that sets it to
`.convertToSnakeCase` breaks them; leave it at the default.

### title-menu

```erb
<%= render Bridgekit::TitleMenu.new(action: :replace) do |menu| %>
  <% menu.with_item title: "Todos", href: agenda_path, selected: @person.nil? %>
  <% @people.each do |person| %>
    <% menu.with_item title: person.name, href: agenda_path(person:), icon: "person", selected: person == @person %>
  <% end %>
  <% menu.with_item title: "Cerrar sesión", click: "#sign-out", destructive: true %>
<% end %>
```

- Menu: `title:` (native label, default the selected item's), `label:`
  (`aria-label`), `action:` (`:replace` to switch without a back step, or
  `:advance`), plus any HTML attributes for the `<nav>`.
- Item: `title:`, one of `href:` or `click:` (a CSS selector of an element to
  click), `icon:` / `ios_icon:` / `android_icon:`, `selected:` (checkmark),
  `destructive:` (red), `action:`, plus HTML attributes. A block is the web
  label.

### segments

```erb
<%= render Bridgekit::Segments.new(label: "Vista") do |segments| %>
  <% segments.with_item title: "Día", href: day_path(@date), selected: true %>
  <% segments.with_item title: "Semana", href: week_path(@date) %>
<% end %>
```

Same item options except `destructive:`; at most 3 items; switching always
replaces the history entry.

### confirm

No markup: `registerBridgekit` takes over Turbo's confirm hook, so every
`data-turbo-confirm` asks natively in the shells and with `window.confirm`
in browsers. Options sit beside it:

```erb
<%= button_to "Borrar", customer_path(@customer), method: :delete,
      form: { data: { turbo_confirm: "¿Borrar a Rita?", turbo_confirm_button: "Borrar",
                      turbo_confirm_destructive: true } } %>
```

`turbo_confirm_description:`, `turbo_confirm_button:`, `turbo_confirm_cancel:`,
`turbo_confirm_destructive:`; the page's default labels come from
`<meta name="bridgekit:confirm-button">` and `bridgekit:confirm-cancel`.

### contact-picker

```erb
<%= render Bridgekit::ContactPicker.new(label: "Elegir de mis contactos",
      fields: { name: "#customer_name", phone: "#customer_phone", email: "#customer_email" }) %>
```

`fields:` maps `name`, `given_name`, `family_name`, `phone` and `email` to CSS
selectors. The button only shows in a shell with the component; there is no
web version. No contacts permission on either platform.

### contacts

```erb
<%= render Bridgekit::Contacts.new(data: { controller: "import",
      action: "bridgekit--contacts:loaded->import#show bridgekit--contacts:denied->import#explain" }) do %>
  … the page's own checklist …
<% end %>
```

Asks for the address book when the element connects and dispatches
`bridgekit--contacts:loaded` with `{ status, contacts: [{ name, phones }] }`
(named contacts only, mobile first) or `:denied`. Draws nothing itself; a
`bridgekit--contacts#more` action lets iOS 18's limited access share more. The
app declares the permission: `NSContactsUsageDescription` on iOS,
`READ_CONTACTS` in the Android manifest. `data-bridgekit-requires="contacts"`
hides any element (a link to the import page) where the shell lacks it.

## Install

The examples use the tag `0.3.2`. Tags carry no `v`, so the JitPack version,
the SPM version and the gem's `VERSION` are the same string.

### Rails

```ruby
# Gemfile
gem "bridgekit", github: "xkraty/bridgekit", tag: "0.3.2"
```

The engine adds its pins to the app's importmap and its files to the asset
paths (Propshaft or Sprockets). The app pins the two libraries the
controllers import, if it doesn't already:

```ruby
# config/importmap.rb
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/hotwire-native-bridge", to: "hotwire-native-bridge.js"
```

Register the controllers (and the confirm hook) next to the app's own:

```js
// app/javascript/controllers/index.js
import { registerBridgekit } from "bridgekit"
registerBridgekit(application)
```

Link the stylesheet that hides a web fallback where the native control
replaces it:

```erb
<%= stylesheet_link_tag "bridgekit", "data-turbo-track": "reload" %>
```

bridgekit's pins are preloaded by default (`preload: true`). An app that
preloads per entry point can re-pin them in its own importmap, e.g.
`pin "bridgekit", to: "bridgekit/index.js", preload: "application"`; such an
app re-pins every module `bridgekit` imports (`bridgekit/confirm`, each
controller and helper), and adds the new ones on upgrade.

### iOS

In Xcode: File › Add Package Dependencies…, `https://github.com/xkraty/bridgekit`,
from `0.3.2`, product **Bridgekit**. It depends on `hotwire-native-ios` from
1.3.1. Then register bridgekit's components with the app's own:

```swift
import Bridgekit
import HotwireNative

Hotwire.registerBridgeComponents(Bridgekit.components + [
    AuthenticationComponent.self
])
```

iOS 15 or later. Icons are looked up in the main bundle's asset catalog
first; set `Bridgekit.iconBundle` if the app keeps them elsewhere. The
contact picker needs no `Info.plist` key; `contacts` needs
`NSContactsUsageDescription`, saying why the app reads the address book.

### Android

```kotlin
// settings.gradle.kts
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven("https://jitpack.io")
    }
}
```

```kotlin
// app/build.gradle.kts
dependencies {
    implementation("com.github.xkraty:bridgekit:0.3.2")
}
```

```kotlin
// Application.onCreate
Hotwire.registerBridgeComponents(
    *Bridgekit.components.toTypedArray(),
    BridgeComponentFactory("authentication", ::AuthenticationComponent)
)
```

minSdk 28. `segments` draws Material buttons and `confirm` a Material
dialog, so the app theme must be a Material Components or Material 3 theme.
The contact picker needs no `READ_CONTACTS`; `contacts` needs
`<uses-permission android:name="android.permission.READ_CONTACTS" />` in the
app's manifest, and asks for it at runtime. bridgekit parses its own messages,
so it doesn't mind which `Hotwire.config.jsonConverter` the app uses.

## Local development

Work on bridgekit from a checkout next to the app (here `~/dev/bridgekit`
beside `~/dev/agendyo`), without tagging:

- **Rails:** `gem "bridgekit", path: "../bridgekit"`. Edits to the JS and CSS
  are picked up on reload (the engine adds `app/javascript` to the importmap's
  cache sweepers); edits to the Ruby components need a server restart.
- **iOS:** in Xcode, File › Add Package Dependencies… › Add Local…, and pick
  the `bridgekit` folder (or drag it into the project navigator). A local
  package overrides a remote one with the same name, so the app can keep the
  remote dependency for releases and add the local one while developing.
- **Android:** in the app's `settings.gradle.kts`,

  ```kotlin
  includeBuild("../../bridgekit/android")
  ```

  (path from the app's Android project to bridgekit's `android/`). Gradle
  substitutes the checkout for `com.github.xkraty:bridgekit` whatever the
  version, so the dependency line stays as it is.

### Tests

```bash
bundle exec rake            # gem tests (Minitest) + JS helper tests (node --test)
```

```bash
xcodebuild test -scheme Bridgekit -destination 'platform=iOS Simulator,name=iPhone 17'
```

```bash
cd android && ./gradlew :bridgekit:assembleRelease :bridgekit:testDebugUnitTest
```

`swift build` alone builds for macOS, where UIKit doesn't exist; build for
iOS through `xcodebuild` as above (or open `Package.swift` in Xcode).

### Adding a component

1. `docs/components/<name>.md`: options and the message contract first.
2. Web: a `BridgeComponent` controller in `app/javascript/bridgekit/controllers/`
   (`static component = "<name>"`, `super.connect()`, `disconnect` sent), added
   to `controllers` in `app/javascript/bridgekit/index.js`; a ViewComponent in
   `app/components/bridgekit/` if it renders markup; a hide rule in
   `bridgekit.css` keyed on `[data-bridge-components~="<name>"]`.
3. iOS: `<Name>Component.swift`, listed in `Bridgekit.components`.
4. Android: `<Name>Component.kt`, listed in `Bridgekit.components`.
5. Tests in each half; native handlers idempotent (the page resends on every
   load), and native UI removed on `disconnect`.
6. A header comment on each half with the messages.

### Releasing

Bump `VERSION`, `Bridgekit.version` in `ios/Sources/Bridgekit/Bridgekit.swift`
and `Bridgekit.VERSION` in `android/bridgekit/src/main/java/dev/bridgekit/Bridgekit.kt`
together (`test/version_test.rb` fails when they drift), then tag the commit
with the bare version.

## Roadmap

Not built yet, in rough order:

- **toast**: `notice:` flashes as a native toast; alerts stay in the page.
- **submit button**: a "Guardar" nav-bar button in modal forms that submits
  the form and mirrors the web button's disabled state.
- **navbar buttons and menus**: buttons and overflow menus on the right of the
  navigation bar.
- **haptics**: a light tap or success buzz triggered from the page.
- **FAB**: a floating action button with an app-shipped icon (Agendyo's
  Chacho mark, through the shared icon rule) that hides with the keyboard.
- **menus anchored to any element**: a native menu opening from a web element.
- **share**: the system share sheet for a URL or text.
- **authentication**: move Agendyo's signIn/signOut component in, so every
  app's shell switches tab sets the same way.
