# title-menu

The navigation bar title becomes a dropdown. For switching what one screen
shows: a person on the agenda, a place, a filter. It sits in the middle of
the bar, or on its leading side where a long title has more room.

| Half | File |
|---|---|
| Rails | `Bridgekit::TitleMenu` (`app/components/bridgekit/title_menu.rb`) |
| Web | `bridgekit--title-menu` (`app/javascript/bridgekit/controllers/title_menu_controller.js`) |
| iOS | `TitleMenuComponent` (`ios/Sources/Bridgekit/TitleMenuComponent.swift`) |
| Android | `TitleMenuComponent` (`android/bridgekit/src/main/java/dev/bridgekit/TitleMenuComponent.kt`) |

## Screenshots

Taken in a real app (in Spanish), on the iOS simulator and the Android emulator.

| iOS | Android |
|---|---|
| <img src="../images/title-menu-ios.png" width="260" alt="The title menu open on iOS, with Todos checked"> | <img src="../images/title-menu-android.png" width="260" alt="The title menu open on Android, with Todos selected"> |

## Markup

```erb
<%= render Bridgekit::TitleMenu.new(action: :replace, class: "flex gap-2") do |menu| %>
  <% menu.with_item title: "Everyone", href: agenda_path, selected: @person.nil?, class: "chip" %>
  <% @people.each do |person| %>
    <% menu.with_item title: person.name, href: agenda_path(person:), icon: "person",
                      selected: person == @person, class: "chip" %>
  <% end %>
  <% menu.with_item title: "Sign out", click: "#sign-out", destructive: true %>
<% end %>
```

`TitleMenu.new` options:

| Option | Default | Meaning |
|---|---|---|
| `title:` | the selected item's title | The native control's label. With neither, the screen keeps its own title (the page's `<title>`). |
| `label:` | `title` | The `<nav>`'s `aria-label` on the web. |
| `action:` | none (Turbo's default, advance) | The Turbo action of every `href:` item. `:replace` switches without stacking a back step. |
| `placement:` | `:center` | Where the native control goes: `:center`, as the bar's title, or `:leading`, on the bar's leading side (after the back button), with the middle of the bar left empty. Use `:leading` when titles run long ("María del Carmen") or the bar carries buttons on the right. No effect on the web fallback. |
| `class:`, `data:`, `aria:`, … | | Passed to the `<nav>`. A `data: { controller: }` is added to bridgekit's, not replaced. |

`with_item` options:

| Option | Default | Meaning |
|---|---|---|
| `title:` | required | The row's label in the native menu, and the web label unless a block is given. |
| `href:` | | Where the item goes: rendered as a link. |
| `click:` | | A CSS selector; the item clicks the first element matching it (a button that opens a dialog, submits a form, signs out). Exactly one of `href:` and `click:`. |
| `icon:` | none | An icon for both platforms. See [icons](icons.md). |
| `ios_icon:`, `android_icon:` | `icon:` | Per-platform icon names, when they differ (SF Symbol `person.crop.circle`, drawable `person`). |
| `selected:` | `false` | Checkmark in the native menu, `aria-current` on the web. |
| `detail:` | none | A second, quieter text in the native menu ("3 bookings, 2 h free"): a line under the title on iOS, after it on Android, where a long title is cut before it. |
| `destructive:` | `false` | Red in the native menu. |
| `action:` | the menu's | `:advance` or `:replace` for this item. |
| `class:`, `data:`, … | | Passed to the item's `<a>` or `<button>`. |

A block given to `with_item` is the web label (an avatar, a count); the native
menu always shows `title:`, and `detail:`.

## Web fallback

The `<nav>` of links is the control in a browser and in an app build without
the component. `bridgekit.css` hides it (`display: none`, so it stays in the
DOM to be clicked) only under `[data-bridge-components~="title-menu"]`, which
the bridge puts on `<html>` when the app registered the component. Style the
selected item with `aria-[current=page]:` in Tailwind.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ title: string \| null, placement: "center" \| "leading", items: [{ title, detail?, iosIcon?, androidIcon?, selected, destructive? }] }` | On connect, again when Turbo restores the page from cache (`super.connect()`), and again after any change to the items (added, removed, or a `data-bridge-*` attribute changed by a morph) or to the `<nav>`'s `data-bridge-title` or `data-bridge-placement`. |
| `disconnect` | `{}` | The `<nav>` left the page. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{ index: number }` | Clicks the item at `index`. A link follows its own `data-turbo-action`; a `click:` item clicks its target. |

A missing or unknown `placement` is `"center"`, so a web half written for an
older bridgekit, or a newer one, still gets a menu.

Other items under the same title change in place: on iOS an open menu stays
open and shows them, on Android it shows them the next time it opens.

The native side shows a message it already shows as a no-op, so the resends
cost nothing and never loop. `disconnect` restores the plain title, and only
if the title view is still the component's own.

A page that goes away without `disconnect` doesn't leave its menu behind.
That happens on Android: Hotwire Native Android hands a screen's components
the messages of whatever page its shared WebView shows, and right after a
screen takes over the WebView that is still the previous screen's page,
which connects again when the bridge reloads. If the screen then cold-boots
its own page, the bridge resets and nothing sends `disconnect`. So the
Android side remembers the URL of the page that sent `connect`, and after
every visit the screen finishes it looks at the page shown: the same page
keeps the menu; another one keeps it only if it has a `bridgekit--title-menu`
element (the same document after a `history.replaceState`, or a new page
whose own `connect` replaces it), otherwise the menu goes. It compares the
page's URL, not the screen's location, so redirects are fine; the `#fragment`
is ignored. A web half of your own needs that controller identifier for the
check. On iOS the bridge doesn't reload when a screen takes over the web
view, so the previous page doesn't connect to the new screen.

## Native rendering

- **iOS:** a button (headline font, a small chevron) in
  `navigationItem.titleView` that opens a `UIMenu`. Selected items get `.on`
  state (checkmark), destructive ones `.destructive`.
  - `center`: the button is the title view, centred.
  - `leading`: the title view is a view that fills the bar between its
    left and right items (the back button, nav buttons), with the button
    against its leading edge, so nothing sits in the middle of the bar. A
    long title truncates with an ellipsis before the right items; the
    chevron always shows. (Not a left bar button item: iOS 26 moves a
    custom item that doesn't fit into the bar's overflow menu whole.)
- **Android:** the toolbar's own title gets a drop-down arrow and opens a
  `PopupMenu`: single-choice checked group, destructive items outside it, their titles in the theme's
  `colorError`, icons forced visible. A toolbar title already sits on the
  leading side unless the app centres it (`MaterialToolbar`'s
  `titleCentered`); `leading` un-centres it while the menu shows, and
  `disconnect` centres it again. A long title ellipsizes before the
  toolbar's actions; the arrow, a compound drawable, always shows.

One title control per screen: title-menu and segments both take the title,
and the last one connected wins.
