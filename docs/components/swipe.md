# swipe

Swipe actions on a list row (or any content), as iOS lists have them: drag
the row sideways and the actions underneath show. The rows and their actions
are the page's own HTML, so changing them needs no app release; the apps add
what makes it feel native: a selection haptic as a swipe arms an action, the
native confirm dialog, and on iOS 26 a swipe to the right that stays the
row's instead of going back.

| Half | File |
|---|---|
| Rails | `Bridgekit::Swipe` (`app/components/bridgekit/swipe.rb`), `Bridgekit::Swipe::Action` (`app/components/bridgekit/swipe/action.rb`) |
| Web | `bridgekit--swipe` (`app/javascript/bridgekit/controllers/swipe_controller.js`), a plain Stimulus controller |
| Web | `bridgekit--swipe-gesture` (`app/javascript/bridgekit/controllers/swipe_gesture_controller.js`), the bridge half |
| iOS | `SwipeGestureComponent` (`ios/Sources/Bridgekit/SwipeGestureComponent.swift`) |
| Android | none needed: Android's back gesture is edge-only |

The haptic is the [haptic](haptic.md) component and the dialog is the
[confirm](confirm.md) component, so register those too.

## Markup

```erb
<ul class="list people">
  <% @people.each do |person| %>
    <li>
      <%= render Bridgekit::Swipe.new do |swipe| %>
        <% swipe.with_leading_action label: "Book", href: new_booking_path(person: person), tone: :accent, full: true do %>
          <%= icon "calendar" %>
        <% end %>
        <% swipe.with_trailing_action label: "Call", href: "tel:#{person.phone}", tone: :info %>
        <% swipe.with_trailing_action label: "Delete", href: person_path(person), method: :delete, tone: :danger,
                                      confirm: "Delete #{person.name}?" %>
        <%= link_to person.name, person %>
      <% end %>
    </li>
  <% end %>
</ul>
```

The block is the row. `Swipe.new` options:

| Option | Default | Meaning |
|---|---|---|
| `haptic:` | `:selection` | The [haptic](haptic.md) played in the apps when a swipe arms an action, or `nil` for none. |
| `class:`, `data:`, `aria:`, … | | Passed to the wrapper `<div>`. A `data: { controller: }` is added to bridgekit's, not replaced. |

`with_leading_action` (shown by a swipe to the right) and
`with_trailing_action` (a swipe to the left) options:

| Option | Default | Meaning |
|---|---|---|
| `label:` | required | The short text under the icon. |
| `href:` | required | Where it goes: a link for `get`, else a `button_to` form. |
| `method:` | `:get` | Any other method renders a form (`:post`, `:patch`, `:delete`). |
| `tone:` | `:default` | `default`, `accent`, `info`, `success`, `warning`, `danger`: the fill. |
| `confirm:` | none | A `data-turbo-confirm` question: the native dialog in the apps, destructive (red) with `tone: :danger`. |
| `full:` | `false` | On a leading action: a long swipe right runs it. |
| `class:`, `data:`, … | | Passed to the link or button. |

A block given to an action is its icon, above the label, `aria-hidden`.

## Behaviour

- **Drag sideways**: the row follows the finger and the actions grow with
  it. Let go past half of one side's actions, or flick (a quick swipe of
  any length), and that side stays open; a slow release short of half, or
  a flick back, closes it. Past all of them the row resists like a rubber band.
- **Long swipe right** with a `full:` action: past the actions by 90 px
  the action stretches across, the haptic plays, and letting go runs it.
- **Up and down** stays the page's scroll (`touch-action: pan-y`); once
  a drag heads sideways the page holds still under it (WebKit would
  otherwise start scrolling and cancel the swipe). A drag from the
  screen's left edge stays the back gesture.
- **Close**: tap the row, or anywhere else; opening another row closes this
  one. A drag never counts as a tap on the row's link.
- **Reduced motion**: nothing animates; rows jump open or shut.
- **No JavaScript, keyboards, screen readers**: closed actions are `inert`,
  so keep them reachable elsewhere too (the item's own page, a
  [menu](menu.md) on long press).

Events, on the wrapper:

- `bridgekit--swipe:armed` `{ armed: "leading" | "trailing" | "full" }`, as
  the drag crosses into an action (this is what plays the haptic).
- `bridgekit--swipe:opened` `{ element }`, as a side stays open. It bubbles
  to `window`, which is how the other rows close.

## Styling

bridgekit.css draws it, outside its layer so app `a {}` and `button {}`
rules don't reach the actions. Set these on the list or a row:

| Property | Default | Meaning |
|---|---|---|
| `--bridgekit-swipe-surface` | `Canvas` | The row's background, which covers the actions. Match the list's. |
| `--bridgekit-swipe-<tone>` | iOS system colours | An action's fill. |
| `--bridgekit-swipe-action-width` | `72px` | Each action's width when open. |
| `--bridgekit-swipe-top`, `--bridgekit-swipe-bottom` | `0` | The clip's corner radius, for the first and last rows of a rounded card. |

```css
.people { --bridgekit-swipe-surface: var(--card); }
.people li:first-child { --bridgekit-swipe-top: 14px; }
.people li:last-child { --bridgekit-swipe-bottom: 14px; }
```

## Native

**iOS 26** goes back with a swipe to the right from anywhere on the
screen, which would take every row's leading swipe. `Bridgekit::Swipe`
adds `bridgekit--swipe-gesture` to a row with leading actions; while one is
on the page and the screen is showing, `SwipeGestureComponent` puts a pan
recognizer on the screen that takes rightward drags first, and the
navigation controller's `interactiveContentPopGestureRecognizer` waits for
it to fail. The pan cancels no touches, so the page gets every one, and the
back swipe from the left edge still works, as in Mail.
[Segments with `swipe:`](segments.md#swiping) use it too. Rows with only
trailing actions leave the back swipe alone. Before iOS 26 nothing changes.

Messages, web → native, no replies:

| Event | Data | Meaning |
|---|---|---|
| `connect` | `{}` | A row with leading actions is on the page. |
| `disconnect` | `{}` | It went. |

**Android** needs nothing: its back gesture starts only at the screen's
edge, which the swipe leaves alone.
