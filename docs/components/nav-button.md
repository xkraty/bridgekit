# nav-button

Native buttons in the navigation bar, up to three a side: Cancel and Save on a
form, a "+" on a list, a ⋯ that opens a menu of actions.

| Half | File |
|---|---|
| Rails | `Bridgekit::NavButtons` (`app/components/bridgekit/nav_buttons.rb`) |
| Web | `bridgekit--nav-button` (`app/javascript/bridgekit/controllers/nav_button_controller.js`) |
| iOS | `NavButtonComponent` (`ios/Sources/Bridgekit/NavButtonComponent.swift`) |
| Android | `NavButtonComponent` (`android/bridgekit/src/main/java/dev/bridgekit/NavButtonComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::NavButtons.new(label: "Customer actions") do |bar| %>
  <% bar.with_button title: "Cancel", href: customers_path, side: :left %>
  <% bar.with_button title: "Save", form: "edit_customer_1" %>
<% end %>

<%= form_with model: @customer do |f| %>   <%# id="edit_customer_1" %>
  …
  <%= f.submit "Save", data: { bridgekit_replaced_by: "nav-button" } %>
<% end %>
```

`with_button` takes an item's options (`title:`, `href:` or `click:`,
`icon:` / `ios_icon:` / `android_icon:`, `action:`, HTML attributes), plus:

| Option | Default | Meaning |
|---|---|---|
| `side:` | `:right` | `:left` or `:right`. At most three a side; a fourth raises. |
| `selected:` | `false` | On, among buttons that switch what the screen shows (list or grid): `aria-current` on the web. |
| `form:` | none | A form's id, in place of `href:` or `click:`: a submit button. It clicks that form's submit (inside the form, or outside it with `form=`), so Turbo submits it as usual. Same as `click: "form#<id> [type=submit], [type=submit][form=<id>]"`. |
| `icon:` | none | Shows the icon, with `title:` as its accessibility label. Without one the title is the button's text. |

### Menu

`with_menu` adds a button that opens a native menu of items, the top-right
⋯ of a detail screen:

```erb
<%= render Bridgekit::NavButtons.new do |bar| %>
  <% bar.with_button title: "Edit", href: edit_booking_path(@booking) %>
  <% bar.with_menu title: "More actions" do |menu| %>
    <% menu.with_item title: "Share", click: "#share", icon: "square.and.arrow.up" %>
    <% menu.with_item title: "Cancel booking", click: "#cancel-booking", destructive: true %>
  <% end %>
<% end %>
```

It takes `title:` (the button's accessibility label, and its text in
browsers), `side:`, `color:` and `icon:` / `ios_icon:` / `android_icon:`
(an ellipsis by default: `ellipsis` on iOS, `bridgekit_more_vert` on
Android). It counts toward its side's three. Its items take an item's
options (`title:`, `href:` or `click:`, `icon:`, `action:`) plus
`destructive:`, which shows the item in red. A menu with no items raises.

In browsers it's a `<details>`: the `<summary>` opens a list of the items'
links and buttons. For a menu on an element of the page instead (a row, a
card), see [menu](menu.md).

`NavButtons.new` takes `label:` (the `<nav>`'s `aria-label`) and HTML
attributes for the `<nav>`.

A native button is disabled while its element is (`disabled` or
`aria-disabled="true"`), and for a `click:` button while the element it
clicks is. Turbo disables a form's submitter while it submits, so a native
Save greys out until the response comes.

## Web fallback

The `<nav>` of links and buttons is the control in browsers. `bridgekit.css`
hides it in a shell with `nav-button`. `data-bridgekit-replaced-by="nav-button"`
on any element (the form's own Save above) hides it there too, so the shell
shows only the native one. Every component has the same hook:
`data-bridgekit-replaced-by="fab"`, and so on.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ buttons: [{ title, iosIcon?, androidIcon?, side: "left" \| "right", enabled, selected?, items?: [{ title, iosIcon?, androidIcon?, destructive? }] }] }` | On connect, on a cache restore, and after any change to the buttons (a menu's items included) or to the disabled state of a button's element or `click:` target. A button with `items` is a menu. |
| `disconnect` | `{}` | The `<nav>` left the page. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{ index }` | Clicks that button's element. |
| `connect` | `{ index, item }` | Clicks that menu button's item `item`. |

Showing the same buttons twice is a no-op. `disconnect` removes only the
component's own buttons; any the app put in the bar stay. On Android the
buttons don't outlive the page that sent them, even without a `disconnect`
(see [title-menu](title-menu.md#messages)); the check looks for a
`bridgekit--nav-button` element.

## Native rendering

- **iOS:** `UIBarButtonItem`s in `navigationItem.leftBarButtonItems` /
  `rightBarButtonItems`, in the page's order left to right. Left buttons sit
  beside the back button (`leftItemsSupplementBackButton`). On iOS 26 they
  get Liquid Glass like any bar button. A `selected:` one has the system's
  selected look. A menu button carries a `UIMenu`
  that opens from it on a tap; destructive items are red.
- **Android:** toolbar menu items in their own group, in the page's order.
  An icon (tinted to the toolbar's `colorControlNormal`, or `colorPrimary`
  when `selected:`) shows if there's
  room, and text always shows. The toolbar has one left slot, the
  navigation icon: on a screen with no up arrow (a root screen), the first
  left button with an icon takes it. Every other left button comes first
  among the items on the right. A menu button is a sub-menu, which opens
  as a popup from the button, destructive items in the theme's
  `colorError`; it never takes the navigation slot.
