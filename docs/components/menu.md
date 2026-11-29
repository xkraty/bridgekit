# menu

A native menu on any element: a "⋯" pill, a list row, a card. The items are
title-menu's: icons, a checkmark, red destructive ones.

| Half | File |
|---|---|
| Rails | `Bridgekit::Menu` (`app/components/bridgekit/menu.rb`) |
| Web | `bridgekit--menu` (`app/javascript/bridgekit/controllers/menu_controller.js`) |
| iOS | `MenuComponent` (`ios/Sources/Bridgekit/MenuComponent.swift`) |
| Android | `MenuComponent` (`android/bridgekit/src/main/java/dev/bridgekit/MenuComponent.kt`) |

## Markup

With a trigger of its own, a `<details>` disclosure that works in browsers
with no JavaScript:

```erb
<%= render Bridgekit::Menu.new(title: "10:30 Haircut") do |menu| %>
  <% menu.with_trigger(class: "pill", aria: { label: "Actions" }) { "⋯" } %>
  <% menu.with_item title: "Move", href: edit_booking_path(@booking), icon: "calendar" %>
  <% menu.with_item title: "Cancel booking", click: "#cancel-booking", destructive: true %>
<% end %>
```

On an element of the page's, with `anchor:`. Here a card that links to its
page opens the menu on a long press:

```erb
<%= link_to booking_path(booking), id: dom_id(booking), class: "card" do %> … <% end %>
<%= render Bridgekit::Menu.new(anchor: "##{dom_id(booking)}", on: :long_press, class: "card-actions") do |menu| %>
  <% menu.with_item title: "Move", href: edit_booking_path(booking) %>
<% end %>
```

`Menu.new` options:

| Option | Default | Meaning |
|---|---|---|
| `title:` | none | The menu's header (iOS 17.4+ and the action sheet; Android's popup has none). |
| `anchor:` | none | A CSS selector: every element matching it opens the menu, even ones added later. Without it, `with_trigger` is the anchor. Exactly one of the two. |
| `on:` | `:tap` | `:long_press` keeps a tap's own action (the card's link) and opens the menu after a 500 ms press. |
| `cancel:` | `"Cancel"` | The Cancel button's label, on iOS before 17.4 only (an action sheet there). |
| `label:` | `title:` | The items' `<nav>` `aria-label`. |
| `class:`, `data:`, … | | Passed to the `<details>` (or the `<div>` with `anchor:`). |

`with_trigger` takes HTML attributes for the `<summary>`, and a block for its
content. `with_item` takes [title-menu's item options](title-menu.md#markup):
`title:`, `href:` or `click:`, `icon:` / `ios_icon:` / `android_icon:`,
`selected:`, `destructive:`, `action:`.

## Web fallback

In browsers, the `<details>` opens and shows the items as a list. With
`anchor:`, the items render as a `<nav>` that the app shows as it likes. In
a shell with `menu`, `bridgekit.css` hides the list. A tap on the anchor (or
a long press) opens the native menu instead and is kept from reaching the
anchor's own action. A long press also suppresses the iOS callout, text
selection and Android's context menu on that element.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `show` | `{ title?, cancel?, items: [{ title, iosIcon?, androidIcon?, selected, destructive? }], rect: { x, y, width, height }, scroll: { x, y } }` | A tap (or long press) on the anchor. `rect` is its box in CSS px relative to the viewport (`getBoundingClientRect()`); `scroll` is the page's. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| that `show` | `{ index }` | Clicks the item at `index`, if the menu's element is still on the page. A dismissed menu sends nothing. |

A second `show` while a menu is up replaces it.

## Native rendering

- **iOS 17.4+:** a real `UIMenu` that grows out of the element. A
  transparent button goes over the anchor, inside the web view's scrolled
  content (`(rect + scroll) × zoomScale`). It carries the menu as its
  primary action, and `performPrimaryAction()` opens it. The button leaves
  as soon as the menu closes, so it never takes a tap meant for the page.
  Should a future UIKit not open the menu, the button leaves after half a
  second and the action sheet below shows instead.
- **iOS 15–17.3:** UIKit can't open a `UIMenu` without a touch on a control,
  so the menu is an action sheet (a popover from the anchor on iPad). It
  has the title as its header, red destructive items, and a Cancel button
  (`cancel:`). There are no icons, and the selected item reads "✓ Title".
- **Android:** a `PopupMenu` anchored to an empty view over the element
  (`rect × density`, inside the screen's `HotwireView`). The anchor view is
  removed when the menu closes. Icons are forced visible, the selected
  item is checked and destructive titles are in `colorError`. There is no
  header.
