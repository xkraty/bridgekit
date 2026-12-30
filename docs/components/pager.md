# pager

Swiping sideways between pages of the same kind: days, weeks, clients,
photos. The content follows the finger with the next page already beside it,
as in iOS Calendar, and what is above it stays put.

| Half | File |
|---|---|
| Rails | `Bridgekit::Pager` (`app/components/bridgekit/pager.rb`) |
| Web | `bridgekit--pager` (`app/javascript/bridgekit/controllers/pager_controller.js`) |
| Web links | `bridgekit--pager-web` (`app/javascript/bridgekit/controllers/pager_web_controller.js`) |
| iOS | `PagerComponent` (`ios/Sources/Bridgekit/PagerComponent.swift`) |
| Android | `PagerComponent` (`android/bridgekit/src/main/java/dev/bridgekit/PagerComponent.kt`) |

For actions under a list row, see [swipe](swipe.md).

## Markup

```erb
<h1><%= @client.name %></h1>  <%# stays %>

<%= render Bridgekit::Pager.new(
      label: l(@day, format: :long),
      previous: day_path(@day - 1), previous_label: "Previous day",
      next: day_path(@day + 1), next_label: "Next day") do %>
  <h2><%= l(@day, format: :long) %></h2>  <%# slides %>
  …the day…
<% end %>
```

| Option | Default | Meaning |
|---|---|---|
| `previous:`, `next:` | none | The URLs of the pages on either side. Leave one out at an end: the content resists the swipe and springs back. |
| `previous_label:`, `next_label:` | "Previous", "Next" | The links' text, in browsers and for screen readers. Pass translations. |
| `label:` | none | What this page is ("Wednesday 30 December"): the pager's accessible name, also sent with `change`. |
| `id:` | `"pager"` | The Turbo Frame's id. The same on every page the pager moves between. |
| `haptic:` | `:selection` | The [haptic](haptic.md) type each page turned plays in the apps, or `nil` for none. |
| `class:`, `data:`, `aria:`, … | | Passed to the element inside the frame. |

The server says what is on either side, so anything with an order can be
paged. Each URL is an ordinary page that renders its own `Pager` with the
same `id:`, and its own `previous:` and `next:`.

Put the pager last on the page: in the apps everything from its top to the
bottom of the screen slides. One pager per page.

## Behaviour

The content sits in a `<turbo-frame>`, and turning the page loads only that
frame. The screen, its native bar, and whatever is above the pager stay, and
so does the scroll position. The URL is replaced, not pushed: a refresh shows
the same page, and Back leaves the screen instead of walking back through
the days. Links and forms in the content go to the whole page, as usual
(the frame is `target="_top"`).

What is outside the pager doesn't change with it. To keep something in step
(the title, a date above), listen for `bridgekit--pager-web:change`, which
bubbles from the frame once the new page is in, with `{ url, label }`.

If the answer has no pager with that `id:` (a sign-in page, an error), it is
shown whole. If the request fails, the page slides back.

## Native rendering

Both apps keep the two neighbours loaded in spare web views, off either side
of the screen. A sideways drag moves a picture of the page with a neighbour
beside it. Past the middle, or with a flick, it turns; else it springs back.
The neighbour covers the page until the web has painted the same one under
it, for 8 seconds at most.

- **iOS:** the back swipe from the screen's edge still works. iOS 26's back
  swipe from anywhere waits for the pager's, and gets the drag back at an
  end, when there is no page on that side.
- **Android:** the system's back gesture from the edges is untouched. Pull
  to refresh is off while a finger turns the page.

A swipe made before the last page has arrived does nothing.

These drags are left to the page:

- on something that scrolls sideways, a range input, an editable text, or a
  [swipe](swipe.md) row;
- on anything inside an element marked `data-bridgekit-pager-ignore` (a map,
  a chart, a clock face being dragged);
- while text is selected, or with two fingers.

VoiceOver and TalkBack reach the same two links as browsers: they are only
visually hidden in the apps.

### What it costs the server

Each page shown loads the two beside it as whole pages, so three requests
instead of one, plus one for the frame when a page is turned. The ones made
ahead carry `X-Sec-Purpose: prefetch`, the header Turbo sends for its own.
Skip what only a person's visit should do (marking as read, counting views):

```ruby
mark_as_read unless request.headers["X-Sec-Purpose"] == "prefetch"
```

The pages' scripts run in the spare web views too, but no native component
answers there.

## Messages

Web → native:

| Event | Data |
|---|---|
| `connect` | `{ previous: string \| null, next: string \| null, rtl: boolean, haptic: string \| null, again: boolean }`: absolute URLs. Sent once the page is painted, so also after every page turned, and when the URLs change. |
| `touch` | `{ turns: boolean, top: number }`, for every finger that goes down: whether a drag from there may turn the page, and where the pager's content starts, in CSS px from the top of the document |
| `failed` | `{}`: the page asked for couldn't be loaded |
| `disconnect` | `{}` |

`again: true` marks a repeat of the same `connect`, 300 ms later: Hotwire
drops a message whose URL isn't the web view's, and on Android the web
view's can lag behind just after the page replaced its own.

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{ direction: "previous" \| "next" }`, when a swipe is let go | Clicks that link; the new page's `connect` follows. |
