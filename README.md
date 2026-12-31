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
├── android/                    Gradle build: the :bridgekit and :bridgekit-stripe library modules
├── jitpack.yml                 how JitPack builds the Android library from a tag
└── docs/components/            each component's options and message contract
```

## Components

| Component | What it draws | iOS | Android | Docs |
|---|---|---|---|---|
| `title-menu` | The navigation bar title as a dropdown: switch person, place, filter | Title-view button opening a `UIMenu` | Toolbar title opening a `PopupMenu` | [title-menu](docs/components/title-menu.md) |
| `segments` | Up to 3 segmented buttons at the top: Day / Week | `UISegmentedControl` as the title view | `MaterialButtonToggleGroup` in the toolbar | [segments](docs/components/segments.md) |
| `segments-bar` | Up to 5 sections in a bar under the title, which stays: Profile / History | `UISegmentedControl` under the navigation bar | `TabLayout` under the toolbar | [segments-bar](docs/components/segments-bar.md) |
| `confirm` | Every `data-turbo-confirm` as a native dialog, no markup | `UIAlertController` (an action sheet when destructive) | `MaterialAlertDialogBuilder` | [confirm](docs/components/confirm.md) |
| `contact-picker` | A button that fills form fields from the address book | `CNContactPickerViewController` | `ACTION_PICK` on the contacts provider | [contact-picker](docs/components/contact-picker.md) |
| `contacts` | The address book as `[{ name, phones }]` for the page to list, with permission | `CNContactStore`, limited access honoured | `READ_CONTACTS` asked at runtime, `ContactsContract` | [contacts](docs/components/contacts.md) |
| `toast` | A short message, like a flash; optional error style | A capsule under the navigation bar | Material `Snackbar` | [toast](docs/components/toast.md) |
| `haptic` | A haptic on a tap, an event or a page: success, warning, error, selection, light/medium/heavy | `UIFeedbackGenerator`s | `performHapticFeedback` | [haptic](docs/components/haptic.md) |
| `menu` | A native menu on any element: a pill, a row, a card; tap or long press | `UIMenu` from the element (iOS 17.4+), an action sheet before | `PopupMenu` anchored to the element | [menu](docs/components/menu.md) |
| `nav-button` | Up to three buttons a side in the navigation bar: Cancel, Save, +, a ⋯ menu | `UIBarButtonItem`s | Toolbar menu items (the navigation icon on a root screen) | [nav-button](docs/components/nav-button.md) |
| `fab` | The page's primary action as a floating button above the tab bar | A Liquid Glass (iOS 26) or filled button | Material FAB (extended with a title) | [fab](docs/components/fab.md) |
| `tab-action` | The app's one special action as the round button beside iOS 26's tab bar | A `UISearchTab` drawn apart, never selected; the fab before iOS 26 | Material FAB | [tab-action](docs/components/tab-action.md) |
| `review` | Asks for the store's rating prompt, which the OS may show | `AppStore.requestReview` | Play In-App Review | [review](docs/components/review.md) |
| `keyboard` | Turns off iOS's ↑ ↓ Done bar above the keyboard on a page | The web view's accessory view removed | Nothing to do | [keyboard](docs/components/keyboard.md) |
| `logo` | An image (light and dark) in place of the screen's title | `UIImageView` title view | `ImageView` in the toolbar | [logo](docs/components/logo.md) |
| `lock` | Locks the app behind Face ID, a fingerprint or the passcode, on launch and after a while away; the page renders the switch | `LocalAuthentication`, a lock window over the app | `BiometricPrompt`, a lock view over the activity | [lock](docs/components/lock.md) |
| `section-index` | The A–Z strip down the side of a long list: tap or drag to jump to a section | A native index on the trailing edge, like Contacts', with a selection haptic per letter | A native strip at the end edge, with a tick per letter | [section-index](docs/components/section-index.md) |
| `pager` | Swiping sideways between days, weeks or clients | The page follows the finger with the next one beside it, like Calendar's days, with a selection haptic; what is above it stays | The same, with a tick; what is above it stays | [pager](docs/components/pager.md) |
| `swipe` | Actions under a list row, shown by dragging it sideways; a long swipe runs one | The page's own row, with a selection haptic, the native confirm, and iOS 26's back swipe kept off the row | The page's own row, with a tick and the native confirm | [swipe](docs/components/swipe.md) |
| `toolbar` | A detail screen's actions along the bottom: a group of up to three, a "⋯" menu, one primary apart | The navigation controller's `UIToolbar` (Liquid Glass groups on iOS 26) | A floating pill of icon (or text) buttons and a FAB | [toolbar](docs/components/toolbar.md) |
| `search` | A search bar in the navigation bar that drives the page's search form as you type | `UISearchController` in the navigation item, or a button in the bottom toolbar (iOS 26) | A `SearchView` toolbar action | [search](docs/components/search.md) |
| `push` | Asks for push permission and POSTs the device token to the server with the page's session; the app icon's badge; opening a tapped notification's URL | `UNUserNotificationCenter`, APNs token from the app delegate | `POST_NOTIFICATIONS`, the app's FCM token | [push](docs/components/push.md) |
| `permissions` | What the person allowed (notifications, contacts, camera, location) for CSS, and a button to the app's Settings | `UNUserNotificationCenter`, `CNContactStore`, `AVCaptureDevice`, `CLLocationManager` | `checkSelfPermission`, app settings | [permissions](docs/components/permissions.md) |
| `share` | A share button for the page (or a URL) in the navigation bar, or the share sheet from the page's button | `UIActivityViewController` | `ACTION_SEND` chooser | [share](docs/components/share.md) |
| `theme` | Forces light or dark mode from the page | `overrideUserInterfaceStyle` on the windows | `AppCompatDelegate.setDefaultNightMode` | [theme](docs/components/theme.md) |
| `scan` | A button that reads a QR code or barcode into a field, a submit or a visit | VisionKit `DataScannerViewController`, a viewfinder and an outline on the code | CameraX and ML Kit, the same viewfinder and outline (Google's code scanner without `CAMERA`) | [scan](docs/components/scan.md) |
| `sign-in` | Sign in with Apple and Google natively; the id token is posted to the server | `ASAuthorizationController`; Google's OAuth in `ASWebAuthenticationSession` | Credential Manager, Sign in with Google | [sign-in](docs/components/sign-in.md) |
| `verify` | Face ID, Touch ID or the passcode before a click or submit goes ahead | `LAContext` | `BiometricPrompt` with the screen lock | [verify](docs/components/verify.md) |
| `date-picker` | Date and time fields that open a native picker with a minute step | `UIDatePicker` in a sheet | Material date and time pickers | [date-picker](docs/components/date-picker.md) |
| `autocomplete` | A form field that picks one of many, in a sheet with search; a dialog in browsers | A table under a `UISearchController` in a half-height sheet | A Material bottom sheet | [autocomplete](docs/components/autocomplete.md) |
| `add-contact` | Saves a person or business to the address book; a vCard in browsers | `CNContactViewController(forNewContact:)` | The contacts app's insert screen | [add-contact](docs/components/add-contact.md) |
| `save-contact` | Saves a contact without a screen, once the person allowed it, unless the phone has the number | `CNSaveRequest` | `ContentResolver` | [save-contact](docs/components/save-contact.md) |
| `document-scan` | Scans pages into a file input as a PDF or JPEGs | VisionKit `VNDocumentCameraViewController` | ML Kit's document scanner | [document-scan](docs/components/document-scan.md) |
| `location` | The phone's position, once, into form fields | `CLLocationManager.requestLocation` | `LocationManagerCompat.getCurrentLocation` | [location](docs/components/location.md) |
| `maps` | A place opens in Apple Maps, Google Maps or Waze, with directions | The installed apps, an action sheet to choose | A `geo:` intent through the chooser | [maps](docs/components/maps.md) |
| `preview` | A file link opens in the system viewer, with share, using the page's session | `WKWebView.startDownload` + Quick Look | Download with the WebView's cookies, `ACTION_VIEW` via a `FileProvider` | [preview](docs/components/preview.md) |
| `shortcuts` | The app icon's quick actions, set by the page | `UIApplicationShortcutItem`s | `ShortcutManagerCompat` dynamic shortcuts | [shortcuts](docs/components/shortcuts.md) |
| `app-update` | The app's version for the page, an update banner below a minimum, an optional Update / Later alert, the store | Bundle version, App Store link, `UIAlertController` | Play's in-app update, a Material dialog | [app-update](docs/components/app-update.md) |
| `calendar-event` | A button that adds an event to the phone's calendar, prefilled; the person checks it and taps Add | `EKEventEditViewController` (no permission on iOS 17+) | `ACTION_INSERT` on `CalendarContract.Events` | [calendar-event](docs/components/calendar-event.md) |
| `subtitle` | A line under the screen's title: the day, a count | `UINavigationItem.subtitle` (iOS 26+) | `Toolbar.subtitle` | [subtitle](docs/components/subtitle.md) |
| `tab-badge` | A badge on one of the app's tabs, from any page | `UITab` / tab bar item `badgeValue` | Material badge on the bottom navigation | [tab-badge](docs/components/tab-badge.md) |
| `tabs` | The app's tab bar from Rails: up to five tabs, a menu per state (admin), or none on a landing or sign-in page | `BridgekitTabBarController`, a `HotwireTabBarController` | `BridgekitTabs`, five slots and Hotwire's bottom navigation | [tabs](docs/components/tabs.md) |
| `overscroll` | The colours behind the page past its top and bottom edges | `WKWebView.underPageBackgroundColor` | Nothing to do: Android stretches the page | [overscroll](docs/components/overscroll.md) |
| `stripe-payment` | Stripe's payment sheet, configured by the server at tap time (separate install) | `PaymentSheet` (StripePaymentSheet) | `PaymentSheet` (com.stripe:paymentsheet) | [stripe-payment](docs/components/stripe-payment.md) |
| `stripe-onboarding` | Stripe Connect's account onboarding, full screen (separate install) | Connect embedded `AccountOnboardingController` | Connect embedded `AccountOnboardingController` | [stripe-onboarding](docs/components/stripe-onboarding.md) |
| `stripe-link` | stripe-onboarding's link mode: Stripe-hosted onboarding in a secure browser sheet, no Stripe SDK | `ASWebAuthenticationSession` | Custom Tab | [stripe-onboarding](docs/components/stripe-onboarding.md#link-mode) |

`share` and `theme` are based on Joe Masilotti's
[bridge-components](https://github.com/joemasilotti/bridge-components)
(MIT, see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)) and take its
markup unchanged.

Shared rule for every icon option: an asset the app ships first, then the
system symbol (SF Symbols on iOS). See [icons](docs/components/icons.md).
Buttons (nav-button, toolbar, fab, share) take `color:`, a hex or an app colour's
name, and the app sets a default: see [colours](docs/components/colors.md).

Replies are camelCase JSON (`givenName`, `index`). On iOS they go through
`Hotwire.config.jsonEncoder`, so an app that sets it to
`.convertToSnakeCase` breaks them; leave it at the default.

### title-menu

```erb
<%= render Bridgekit::TitleMenu.new(action: :replace) do |menu| %>
  <% menu.with_item title: "Everyone", href: agenda_path, selected: @person.nil? %>
  <% @people.each do |person| %>
    <% menu.with_item title: person.name, href: agenda_path(person:), icon: "person", selected: person == @person %>
  <% end %>
  <% menu.with_item title: "Sign out", click: "#sign-out", destructive: true %>
<% end %>
```

- Menu: `title:` (native label, default the selected item's), `label:`
  (`aria-label`), `action:` (`:replace` to switch without a back step, or
  `:advance`), `placement:` (`:center`, the default, or `:leading` for the
  bar's leading side, where long names have room), plus any HTML attributes
  for the `<nav>`.
- Item: `title:`, one of `href:` or `click:` (a CSS selector of an element to
  click), `icon:` / `ios_icon:` / `android_icon:`, `selected:` (checkmark),
  `destructive:` (red), `action:`, plus HTML attributes. A block is the web
  label.

### segments

```erb
<%= render Bridgekit::Segments.new(label: "View") do |segments| %>
  <% segments.with_item title: "Day", href: day_path(@date), selected: true %>
  <% segments.with_item title: "Week", href: week_path(@date) %>
<% end %>
```

Same item options except `destructive:`; at most 3 items; switching always
replaces the history entry.

### segments-bar

```erb
<%= render Bridgekit::SegmentsBar.new(label: "Contact", frame: "section") do |segments| %>
  <% segments.with_item title: "Profile", href: contact_path(@contact), selected: true %>
  <% segments.with_item title: "History", href: contact_path(@contact, section: "history") %>
<% end %>
```

Segments under the title instead of in its place; at most 5 items. `frame:`
(which segments take too) loads only that `<turbo-frame>`.

### confirm

No markup: `registerBridgekit` takes over Turbo's confirm hook, so every
`data-turbo-confirm` asks natively in the shells and with `window.confirm`
in browsers. Options sit beside it:

```erb
<%= button_to "Delete", customer_path(@customer), method: :delete,
      form: { data: { turbo_confirm: "Delete Rita?", turbo_confirm_button: "Delete",
                      turbo_confirm_destructive: true } } %>
```

`turbo_confirm_description:`, `turbo_confirm_button:`, `turbo_confirm_cancel:`,
`turbo_confirm_destructive:`; the page's default labels come from
`<meta name="bridgekit:confirm-button">` and `bridgekit:confirm-cancel`.

### contact-picker

```erb
<%= render Bridgekit::ContactPicker.new(label: "Pick from my contacts",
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

### toast

```erb
<%= render Bridgekit::Toast.new(message: notice) %>
<%= render Bridgekit::Toast.new(message: alert, style: :error, haptic: :error) %>
```

A blank message renders nothing. The element is the web flash in browsers.
In a shell it toasts once (not again from Turbo's cache). `duration:` takes
1–10 seconds.

### haptic

```erb
<%= button_to "Confirm", path, form: { data: Bridgekit::Haptic.data(:success, on: "turbo:submit-end") } %>
<%= render Bridgekit::Haptic.new(type: :error, on: :connect) %>
```

The types are `success`, `warning`, `error`, `selection`, `light`, `medium`
and `heavy`. `on:` is `:click` (the default), any event name, or `:connect`.

### menu

```erb
<%= render Bridgekit::Menu.new(title: "10:30 Haircut") do |menu| %>
  <% menu.with_trigger(aria: { label: "Actions" }) { "⋯" } %>
  <% menu.with_item title: "Move", href: edit_booking_path(@booking), icon: "calendar" %>
  <% menu.with_item title: "Cancel booking", click: "#cancel-booking", destructive: true %>
<% end %>
```

The trigger makes a `<details>` disclosure for browsers. `anchor: "#booking_12"`
attaches the menu to an element of the page's instead, and
`on: :long_press` keeps a tap's own action.

### nav-button

```erb
<%= render Bridgekit::NavButtons.new do |bar| %>
  <% bar.with_button title: "Cancel", href: customers_path, side: :left %>
  <% bar.with_button title: "Save", form: "new_customer" %>
<% end %>
<%= form_with model: @customer do |f| %>   <%# id="new_customer" %>
  …
  <%= f.submit "Save", data: { bridgekit_replaced_by: "nav-button" } %>
<% end %>
```

Up to three buttons a side, each with item options plus `side:`. `form:` (a
form's id) makes a submit button: it clicks that form's submit, and greys
out while Turbo submits. A button is disabled with its element or its
`click:` target. `bar.with_menu title: "More actions" { |menu| menu.with_item … }`
adds a ⋯ that opens a native menu of items (`destructive:` shows one in red).
`data-bridgekit-replaced-by="<component>"` hides an element of the app's
where the shell draws that component.

### fab

```erb
<%= render Bridgekit::Fab.new(title: "New booking", icon: "plus", href: new_booking_path) %>
```

`icon:` and `title:` are required; `extended: true` shows the title too.

### tab-action

```erb
<%= render Bridgekit::TabAction.new(title: "Assistant", icon: "sparkles", href: assistant_path,
      ios_tint: "BrandYellow", ios_icon_size: 30) %>
```

The round button iOS 26 draws apart, trailing the floating tab bar; one
button for every tab, shown while a tab's visible page renders it. A tap
clicks the link. Where it can't be drawn (iOS before 26, a screen pushed
without the tab bar, Android) it is a fab. `ios_tint:` names a colour set in
the app's asset catalog, `ios_icon_size:` the icon's height in points.

### review

```erb
<%= render Bridgekit::Review.new %>
```

It asks once when the page shows (or on a tap: `data: Bridgekit::Review.data`),
at most once per app launch. The OS decides whether a prompt appears.
Android depends on `com.google.android.play:review` for it.

### keyboard

```erb
<%= render Bridgekit::Keyboard.new(toolbar: false) %>
```

It turns off iOS's input accessory bar while the page shows. It does
nothing on Android.

### logo

```erb
<%= render Bridgekit::Logo.new(light: image_url("logo.png"), dark: image_url("logo-dark.png"), label: "Example") %>
```

Raster images, 30 pt/dp tall. The plain title stays until they load and
remains the accessibility label (or `label:`). It gives way to title-menu
and segments.

### lock

```erb
<%= render Bridgekit::Lock.new(title: "Unlock Example", button: "Unlock", after: 1.minute) do %>
  <%= check_box_tag :lock, "1", false, data: Bridgekit::Lock.toggle_data %> Lock with Face ID
<% end %>
<%= button_to "Sign out", session_path, method: :delete, form: { data: Bridgekit::Lock.disable_data } %>
```

The setting is the phone's, stored on it, and turning it on asks for Face ID
first. The element shows only in the apps, with
`data-bridgekit--lock-kind-value` (`faceID`, `touchID`, `fingerprint`,
`face`, `biometrics`, `passcode`, `none`) for the label. The app installs
the lock at launch (see Install).

### section-index

```erb
<%= render Bridgekit::SectionIndex.new(label: "Jump to a letter", class: "letters") do |index| %>
  <% index.with_entry title: "A", href: "#people-a" %>
  <% index.with_entry title: "B" %>
  <% index.with_entry title: "#", href: "#people-other", label: "Other" %>
<% end %>
```

Native in the apps, with a selection haptic per letter (`haptic:`): the
page only scrolls. Browsers get the `<nav>` as a web strip that works the
same way, styled and placed by the app. Entries without `href:` are dimmed
placeholders; scrubbing over one lands on the nearest live entry.

### pager

```erb
<%= render Bridgekit::Pager.new(label: l(@day, format: :long),
      previous: day_path(@day - 1), previous_label: "Previous day",
      next: day_path(@day + 1), next_label: "Next day") do %>
  <%= render @day_entries %>
<% end %>
```

Swiping turns the page: only the pager's content moves, from the neighbour's
URL, and the screen stays. Leave out `previous:` or `next:` at an end.
Browsers get a link to either side. `pager.with_above` and `pager.with_below`
add what pulling past the top or the bottom leads to, such as another person's
same day. A Turbo page refresh (`broadcasts_refreshes`) updates the page that
shows and the ones the apps have ready beside it:
[keeping pages current](docs/components/pager.md#keeping-pages-current).

### swipe

```erb
<%= render Bridgekit::Swipe.new do |swipe| %>
  <% swipe.with_leading_action label: "Book", href: new_booking_path(person: person), tone: :accent, full: true %>
  <% swipe.with_trailing_action label: "Delete", href: person_path(person), method: :delete, tone: :danger,
                                confirm: "Delete #{person.name}?" %>
  <%= link_to person.name, person %>
<% end %>
```

The row and its actions stay the server's, so they change without an app
release. The apps add a selection haptic as a swipe arms an action, the
native confirm, and on iOS 26 a swipe right that opens the row instead of
going back. A `full:` leading action runs on a long swipe.

### search

```erb
<%= render Bridgekit::Search.new(frame: "people") do %>
  <%= form_with url: people_path, method: :get do |f| %>
    <%= f.search_field :q, value: @query, placeholder: "Name or phone" %>
  <% end %>
<% end %>
<%= turbo_frame_tag "people", target: "_top" do %> …results… <% end %>
```

The form is the search; in the apps a native bar types into its field and
loads each search into `frame:`, so the screen stays. The placeholder is
the field's.

### toolbar

```erb
<%= render Bridgekit::Toolbar.new(label: "Booking actions") do |bar| %>
  <% bar.with_button title: "Call", icon: "phone", href: "tel:+34600000000" %>
  <% bar.with_button title: "Move", icon: "calendar", href: new_booking_move_path(@booking), primary: true %>
  <% bar.with_more_item title: "Cancel booking", href: new_booking_cancellation_path(@booking), destructive: true %>
<% end %>
```

Buttons need an icon. Up to three share a group, one `primary: true` stands
apart at the end, and more items go in a "⋯" menu. On iOS it belongs on a
screen without a tab bar (`Hotwire.config.hideTabBarWhenPushed`).
`label: true` on a button shows its title, each platform its native way:
text instead of the icon on iOS, text beside it on Android.

### scan, document-scan, location

```erb
<%= render Bridgekit::Scan.new(label: "Scan ticket", field: "#check_in_code", submit: true) %>
<%= render Bridgekit::DocumentScan.new(label: "Scan receipt", input: "#expense_receipt") %>
<%= render Bridgekit::Location.new(label: "Use my location", fields: { latitude: "#lat", longitude: "#lng" }) %>
```

Buttons with no web version: hidden in browsers, so keep the field, the file
input or the address typeable. They need `NSCameraUsageDescription` and
`NSLocationWhenInUseUsageDescription` on iOS; `scan` needs `CAMERA` on
Android for its viewfinder.

### sign-in

```erb
<%= render Bridgekit::SignIn.new(provider: :apple, url: native_session_path, nonce: session[:sign_in_nonce], label: "Sign in with Apple") %>
<%= render Bridgekit::SignIn.new(provider: :google, url: native_session_path, nonce: session[:sign_in_nonce], label: "Continue with Google") %>
```

A form that posts `provider` and `id_token` to the server after the native
sheet; verify the token there (see the docs). Browsers keep the app's own
web sign-in.

### verify, date-picker, preview

```erb
<%= button_to "Delete account", account_path, method: :delete, form: { data: Bridgekit::Verify.data(reason: "Delete your account", on: :submit) } %>
<%= form.datetime_field :starts_at, data: Bridgekit::DatePicker.data(minute_interval: 15) %>
<%= link_to "Invoice", invoice_path(@invoice, format: :pdf), data: Bridgekit::Preview.data %>
```

Data for the app's own elements, which keep working in browsers.

### add-contact, maps, shortcuts, app-update

```erb
<%= render Bridgekit::AddContact.new(label: "Add to contacts", contact: { given_name: "Rita", phone: "+34 600 12 34 56" }) %>
<%= render Bridgekit::MapsLink.new(address: @salon.address, name: @salon.name, directions: true) %>
<%= render Bridgekit::Shortcuts.new(items: [{ title: "New booking", href: new_booking_path, icon: "plus" }]) %>
<%= render Bridgekit::AppUpdate.new(minimum: "1.4.0", app_store_id: "6450000000") { … } %>
```

### calendar-event

```erb
<%= render Bridgekit::CalendarEvent.new(title: "Haircut with Rita", starts_at: @booking.starts_at,
      ends_at: @booking.ends_at, location: @business.address, ics: booking_path(@booking, format: :ics)) do %>
  Add to my calendar
<% end %>
```

Opens the system's event editor, prefilled; the person taps Add. No
calendar permission on iOS 17+ or Android. With `ics:` the element is a
link to the `.ics` file, which browsers download.

### subtitle and tab-badge

```erb
<%= render Bridgekit::Subtitle.new(l(@date, format: :long)) %>
<%= render Bridgekit::TabBadge.new(tab: 1, value: Current.user.pending_bookings.count) %>
```

A line under the native title (iOS 26+ and Android), and a badge on the
app's second tab (`0`/`nil` clears it).

### tabs

```erb
<% if Current.user %>
  <%= render Bridgekit::Tabs.new(:main) do |tabs| %>
    <% tabs.with_tab title: "Agenda", href: agenda_path, icon: "calendar" %>
    <% tabs.with_tab title: "Settings", href: settings_path, icon: "gearshape" %>
  <% end %>
<% else %>
  <%= render Bridgekit::Tabs.none %>
<% end %>
```

The app's tab bar, in the layout. Another name (`:admin`) is another menu:
the tabs change and start afresh. `Tabs.none` is a screen without a tab
bar, which is also how the first launch starts. The app sets up
`BridgekitTabBarController` (iOS) or `BridgekitTabs` (Android) once: see
[tabs](docs/components/tabs.md#native-rendering).

### overscroll

```erb
<%= render Bridgekit::Overscroll.new(top: "#1E293B", bottom: "#FFFFFF") %>
```

What shows on iOS when the page is pulled past its edges. A colour can be
`{ light:, dark: }`; `bottom:` is `top:`'s unless given.

### stripe-payment and stripe-onboarding

```erb
<%= render Bridgekit::StripePayment.new(url: order_payment_path(@order), success_url: order_path(@order), label: "Pay €12") %>
<%= render Bridgekit::StripeOnboarding.new(url: stripe_account_session_path, return_url: payouts_path, label: "Set up payouts") %>
```

The button POSTs to `url:` for JSON; the server creates the PaymentIntent
or Account Session and answers with `Bridgekit::StripePayment.sheet(…)` or
`Bridgekit::StripeOnboarding.session(…)` (keys, customer, Apple Pay and
Google Pay, colours, what to collect), and the app opens Stripe's native
screen with it. Nothing about Stripe is in the app but the SDK. They ship
apart from the rest, as the SPM product `BridgekitStripe` and the Gradle
module `bridgekit-stripe`, so only apps that take payments link Stripe.

`link: true` is onboarding without the SDK: the server answers with an
Account Link (`Bridgekit::StripeOnboarding.link(…)`) and the core
library's `stripe-link` opens Stripe's hosted onboarding in a secure
browser sheet that closes when Stripe sends the person back. Use it when
Stripe carries the connected accounts' losses: Stripe then runs onboarding
on its own site even inside the SDK.

## App size

What bridgekit adds to an app, measured on the demo apps (0.12.0, release
builds), against the same app with Hotwire Native alone:

| | Without | With | Added |
|---|---|---|---|
| iOS, arm64 binary | 2.5 MB | 3.3 MB | 0.8 MB, about 0.2 MB to download |
| Android, R8-shrunk APK | 6.3 MB | 10.6 MB | 4.3 MB on the phone, about 1.6 MB to download |

On iOS bridgekit is only its own code: the frameworks it uses (VisionKit,
Contacts, LocalAuthentication, …) are the system's. No component is heavy;
the largest (sign-in, lock, push, section-index, toolbar) are 25–35 KB
each.

On Android most of it is Google's libraries, not bridgekit's 160 KB of
code: ML Kit's code and document scanners (about 0.65 MB of code with their
shared ML Kit parts), sign-in's Credential Manager and Google ID (about
0.45 MB), and the Play services base those two share (about 0.27 MB).
scan's own camera screen adds 1.4 MB of the total (0.6 MB to download):
CameraX's core (about 0.7 MB of code, and a 30–50 KB native library per
CPU type) and ML Kit's barcode client. It uses CameraX without
`camera-view`, which would bring CameraX's video, media3 and Guava, about
3 MB more. The scanners' models download through Play services, so they
aren't in the app. R8 keeps only what the app reaches, so the numbers fall when an app
registers only some components.

## Install

The examples use the tag `0.19.0`. Tags carry no `v`, so the JitPack version,
the SPM version and the gem's `VERSION` are the same string.

### Rails

```ruby
# Gemfile
gem "bridgekit", github: "xkraty/bridgekit", tag: "0.19.0"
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
from `0.19.0`, product **Bridgekit**. It depends on `hotwire-native-ios` from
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
`lock` needs `NSFaceIDUsageDescription`, and `AppLock.shared.install()` in
`application(_:didFinishLaunchingWithOptions:)` so a cold start locks before
the first page. `push` needs the Push Notifications capability, and the
app delegate to hand APNs' answer on with `Bridgekit.post(.deviceToken, deviceToken)`
and `Bridgekit.post(.deviceTokenFailed, error)`: see [events](docs/events.md),
bridgekit's channel between the app's native code and its components. `scan` and
`document-scan` need `NSCameraUsageDescription`, `location`
`NSLocationWhenInUseUsageDescription`, `verify` `NSFaceIDUsageDescription`,
`sign-in` the Sign in with Apple capability (and `SignInComponent.googleClientID`
for Google), `maps` `LSApplicationQueriesSchemes` (comgooglemaps, waze), and
`shortcuts` a line in the scene delegate to route a tapped shortcut.

Payments: add the product **BridgekitStripe** too and register
`Bridgekit.components + BridgekitStripe.components`. It brings Stripe's
SDK (`stripe-ios-spm` from 27.1.0). `stripe-onboarding` needs
`NSCameraUsageDescription`; `stripe-payment` a URL scheme and
`BridgekitStripe.handle(url)` in the scene delegate for bank redirects. See
[stripe-payment](docs/components/stripe-payment.md#native-rendering).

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
    implementation("com.github.xkraty.bridgekit:bridgekit:0.19.0")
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
Hotwire Native draws the toolbar's back arrow and close icon in black, which
hardly shows in dark mode. The app's theme tints them:

```xml
<!-- in the app's theme -->
<item name="toolbarStyle">@style/Widget.App.Toolbar</item>

<style name="Widget.App.Toolbar" parent="Widget.Material3.Toolbar">
    <item name="navigationIconTint">?attr/colorOnSurface</item>
</style>
```

(`parent="Widget.MaterialComponents.Toolbar"` with a Material Components theme.)

The contact picker needs no `READ_CONTACTS`; `contacts` needs
`<uses-permission android:name="android.permission.READ_CONTACTS" />` in the
app's manifest, and asks for it at runtime. `lock` needs
`AppLock.install(this)` in `Application.onCreate`, and no permission; the
library brings `androidx.biometric` and `androidx.lifecycle:lifecycle-process`. bridgekit parses its own messages,
so it doesn't mind which `Hotwire.config.jsonConverter` the app uses.

`scan` draws its own camera screen (viewfinder, outline) and needs
`<uses-permission android:name="android.permission.CAMERA" />`; without it,
it falls back to Google's code scanner, which needs none. `document-scan`
uses Play services' own screen (no permission). `location` needs `ACCESS_FINE_LOCATION` and
`ACCESS_COARSE_LOCATION` in the manifest. `sign-in` needs the web OAuth
client id (`SignInComponent.googleServerClientId` or the string
`bridgekit_google_client_id`). `shortcuts` needs one line in the launcher
activity to route a tapped shortcut, and `preview` brings its own
`FileProvider` in the library's manifest. The library brings CameraX, ML Kit's barcode
reader and its code and document scanners, `androidx.credentials` with Google ID, and Play's
in-app updates.

Payments: `implementation("com.github.xkraty.bridgekit:bridgekit-stripe:0.19.0")` as
well, and register `*(Bridgekit.components + BridgekitStripe.components).toTypedArray()`.
It brings Stripe's `paymentsheet` and `connect` (24.2.0) and declares the two
invisible activities that host Stripe's screens.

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
  includeBuild("../../bridgekit/android") {
      dependencySubstitution {
          substitute(module("com.github.xkraty.bridgekit:bridgekit")).using(project(":bridgekit"))
          substitute(module("com.github.xkraty.bridgekit:bridgekit-stripe")).using(project(":bridgekit-stripe"))
      }
  }
  ```

  (path from the app's Android project to bridgekit's `android/`). Gradle
  uses the checkout whatever the version, so the dependency line stays as it
  is. The two are named because JitPack publishes them under the repository's
  name, not under the group the build has.

### Demo app

`demo/` has a Rails server with a page per component and iOS and Android
shells that load it, all built from this checkout: see
[demo/README.md](demo/README.md) for running them on a simulator or a phone.

### Tests

```bash
bundle exec rake            # gem tests (Minitest) + JS helper tests (node --test)
```

```bash
xcodebuild test -scheme Bridgekit-Package -destination 'platform=iOS Simulator,name=iPhone 17e'
```

```bash
cd android && ./gradlew :bridgekit:assembleRelease :bridgekit:testDebugUnitTest \
  :bridgekit-stripe:assembleRelease :bridgekit-stripe:testDebugUnitTest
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
together, and the tag in this file's install examples (`test/version_test.rb`
fails when they drift), then tag the commit
with the bare version.

## Roadmap

Not built yet, in rough order:

- **Priority: `browser`**: opens a URL in the system's in-app browser sheet
  (`SFSafariViewController`, Custom Tabs) and closes it when the flow comes
  back to a given return URL, for pages that refuse embedded web views.
  `stripe-link` already does this for Stripe-hosted onboarding; a general
  version would serve other providers' pages.
- **authentication**: move Agendyo's signIn/signOut component in, so every
  app's shell switches tab sets the same way.
