# nav-button

Native buttons in the navigation bar, up to two a side: Cancel and Save on a
form, a "+" on a list.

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
| `side:` | `:right` | `:left` or `:right`. At most two a side; a third raises. |
| `form:` | none | A form's id, in place of `href:` or `click:`: a submit button. It clicks that form's submit (inside the form, or outside it with `form=`), so Turbo submits it as usual. Same as `click: "form#<id> [type=submit], [type=submit][form=<id>]"`. |
| `icon:` | none | Shows the icon, with `title:` as its accessibility label. Without one the title is the button's text. |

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
| `connect` | `{ buttons: [{ title, iosIcon?, androidIcon?, side: "left" \| "right", enabled }] }` | On connect, on a cache restore, and after any change to the buttons or to the disabled state of a button's element or `click:` target. |
| `disconnect` | `{}` | The `<nav>` left the page. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{ index }` | Clicks that button's element. |

Showing the same buttons twice is a no-op. `disconnect` removes only the
component's own buttons; any the app put in the bar stay. On Android the
buttons don't outlive the page that sent them, even without a `disconnect`
(see [title-menu](title-menu.md#messages)); the check looks for a
`bridgekit--nav-button` element.

## Native rendering

- **iOS:** `UIBarButtonItem`s in `navigationItem.leftBarButtonItems` /
  `rightBarButtonItems`, in the page's order left to right. Left buttons sit
  beside the back button (`leftItemsSupplementBackButton`). On iOS 26 they
  get Liquid Glass like any bar button.
- **Android:** toolbar menu items in their own group, in the page's order.
  An icon (tinted to the toolbar's `colorControlNormal`) shows if there's
  room, and text always shows. The toolbar has one left slot, the
  navigation icon: on a screen with no up arrow (a root screen), the first
  left button with an icon takes it. Every other left button comes first
  among the items on the right.
