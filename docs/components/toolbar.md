# toolbar

A detail screen's actions in a bar along the bottom, where the thumb is:
Call and Message in a group, Move standing apart, Cancel in a "⋯" menu. On
iOS 26 it is Mail's bar: the group shares one Liquid Glass capsule and the
primary action gets its own circle.

| Half | File |
|---|---|
| Rails | `Bridgekit::Toolbar` (`app/components/bridgekit/toolbar.rb`) |
| Web | `bridgekit--toolbar` (`app/javascript/bridgekit/controllers/toolbar_controller.js`) |
| iOS | `ToolbarComponent` (`ios/Sources/Bridgekit/ToolbarComponent.swift`) |
| Android | `ToolbarComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ToolbarComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::Toolbar.new(label: "Booking actions", more: "More", class: "hidden") do |bar| %>
  <% bar.with_button title: "Call", icon: "phone", href: "tel:+34600000000" %>
  <% bar.with_button title: "Move", ios_icon: "calendar", android_icon: "event", href: new_booking_move_path(@booking), primary: true %>
  <% bar.with_more_item title: "Cancel booking", href: new_booking_cancellation_path(@booking), destructive: true %>
<% end %>

<div class="actions" data-bridgekit-replaced-by="toolbar">…the page's own buttons…</div>
```

`with_button` takes an item's options (`title:`, `href:` or `click:`,
`icon:` / `ios_icon:` / `android_icon:`, `action:`, HTML attributes), plus:

| Option | Default | Meaning |
|---|---|---|
| `icon:` | required | A toolbar button is an icon; `title:` is its accessibility label (and tooltip on Android). Without one it raises. |
| `primary:` | `false` | Stands apart at the trailing end. One at most; a second raises. |
| `label:` | `false` | Shows the title too (see below). |

Up to three buttons besides the primary one; a fourth raises. A button
can't be `destructive:` (it raises): Apple and Material keep a destructive
action out of the bar, where it's easy to hit by mistake. Put it in the
menu.

`with_more_item` takes the same item options, `destructive:` included
(red in the menu), and no icon requirement. The more items go in a "⋯"
menu at the end of the group, in the page's order.

`Toolbar.new` takes `label:` (the `<nav>`'s `aria-label`), `more:` (the
"⋯" button's accessibility label, `"More"` by default) and HTML attributes
for the `<nav>`.

`label: true` on a button shows its title, typically on the primary one
while the group stays icons. Each platform does it its own native way: on
iOS a bar button is an icon or text, never both, so it shows its title
instead of its icon; on Android it is a Material text button (icon and
title) in the pill, or an extended FAB for the primary. The "⋯" is always
an icon. Titles take room: keep them to a word or two.

A native button or menu item is disabled while its element is (`disabled`
or `aria-disabled="true"`), and for a `click:` item while the element it
clicks is.

A [search](search.md) with `placement: :toolbar` shares the bar on iOS 26:
its button comes after these.

## Web fallback

The `<nav>` of links and buttons is the control in browsers, in the order
buttons then more items. `bridgekit.css` hides it in a shell with
`toolbar`. An app that keeps its own buttons for browsers renders the
`<nav>` hidden (`class: "hidden"`, as above) and marks its own with
`data-bridgekit-replaced-by="toolbar"`, so each client shows one set.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ more, items: [{ title, iosIcon?, androidIcon?, placement: "bar" \| "primary" \| "more", enabled, label?, destructive? }] }` | On connect, on a cache restore, and after any change to the items or to the disabled state of an item's element or `click:` target. At most three `bar` items and one `primary`; `destructive` only on `more` items, `label` only on the others. Every half reads a missing or unknown `placement` as `bar`. |
| `disconnect` | `{}` | The `<nav>` left the page. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{ index }` | Clicks that item's element (the index into `items`). |

Showing the same items twice is a no-op. `disconnect` removes the toolbar.
On Android it doesn't outlive the page that sent it, even without a
`disconnect` (see [title-menu](title-menu.md#messages)); the check looks
for a `bridgekit--toolbar` element.

## Native rendering

- **iOS:** the navigation controller's own `UIToolbar`, through the
  screen's `toolbarItems`: the bar items, then a "⋯" (`ellipsis`) opening a
  `UIMenu` of the more items, then a flexible space and the primary item.
  On iOS 26 the items before the space share one Liquid Glass group and the
  primary one gets its own. A `label` button is a text item (its title)
  instead of an icon. The toolbar shows while the screen is on top
  and hides when it goes (pushed over, popped, or the swipe back), so a
  screen without one never inherits it. It belongs on a screen whose tab bar
  is hidden: `Hotwire.config.hideTabBarWhenPushed = true` for pushed
  screens, or a modal. With a tab bar showing, UIKit stacks the toolbar
  above it. The web view's scroll insets make room for it.
- **Android:** a floating toolbar at the bottom of the screen, above the
  bottom navigation and the system bar: a `MaterialCardView` pill
  (`colorSurfaceContainerHigh`, 56 dp tall) of icon buttons at the start,
  ending in a "more" (`more_vert`) button that opens a `PopupMenu`, and the
  primary item as a `FloatingActionButton` at the end. Icons are tinted
  `colorOnSurface`; a long press shows the title. A `label` button is a
  borderless `MaterialButton` with icon and title in the pill, or an
  `ExtendedFloatingActionButton` for the primary. The web view's container
  is padded by the bar's height, so the page's end stays reachable. It
  hides while the keyboard is up. The bottom navigation stays: Android has
  no rule against both.
