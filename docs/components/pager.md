# pager

Swiping sideways between pages of the same kind: days, weeks, clients,
photos. The content follows the finger with the next page already beside it,
as in iOS Calendar, and what is above it stays put.

| Half | File |
|---|---|
| Rails | `Bridgekit::Pager` (`app/components/bridgekit/pager.rb`) |
| Web | `bridgekit--pager` (`app/javascript/bridgekit/controllers/pager_controller.js`) |
| Web links | `bridgekit--pager-web` (`app/javascript/bridgekit/controllers/pager_web_controller.js`) |
| iOS | `PagerComponent` (`ios/Sources/Bridgekit/PagerComponent.swift`, `PagerPull.swift`) |
| Android | `PagerComponent` (`android/bridgekit/src/main/java/dev/bridgekit/PagerComponent.kt`, `PagerPullTab.kt`) |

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
| `position:` | none | A number that grows from page to page (`@day.jd`), so a [jump](#jumping-to-a-page) slides the right way. |
| `previous_label:`, `next_label:` | "Previous", "Next" | The links' text, in browsers and for screen readers. Pass translations. |
| `label:` | none | What this page is ("Wednesday 30 December"): the pager's accessible name, also sent with `change`. |
| `id:` | `"pager"` | The Turbo Frame's id. The same on every page the pager moves between. |
| `pull_label:`, `release_label:` | "Keep pulling for", "Let go for" | The words over the name while [pulling](#pulling-past-the-end). |
| `haptic:` | `:selection` | The [haptic](haptic.md) type each page turned plays in the apps, or `nil` for none. |
| `class:`, `data:`, `aria:`, … | | Passed to the element inside the frame. |

The server says what is on either side, so anything with an order can be
paged. Each URL is an ordinary page that renders its own `Pager` with the
same `id:`, and its own `previous:` and `next:`.

Put the pager last on the page: in the apps everything from its top to the
bottom of the screen slides. One pager per page.

## Jumping to a page

A header above the pager, such as a week, turns it to any page:

```erb
<% @week.each do |date| %>
  <%= link_to date.day, day_path(date), data: Bridgekit::Pager.show %>
<% end %>
<%= f.date_field :day, data: Bridgekit::Pager.show(url: day_path("{value}")) %>
```

`show` takes the pager's `id:` when it isn't `"pager"`. On a link it shows
the link's page; on a field, with `url:`, the page of the value picked. The
link to the page that shows gets `aria-current="page"`, after a swipe too,
to style in CSS. In the apps the old page slides away over the new one.

A sticky or fixed header stays still as well: the pages slide under it.

## Pulling past the end

Pulling the page past its bottom or its top can lead somewhere as well, such
as the same day of another person, the next chapter or the next message:

```erb
<%= render Bridgekit::Pager.new(previous: …, next: …) do |pager| %>
  <% pager.with_above label: "Ana", detail: "5 bookings", href: day_path(@day, person: ana) %>
  <% pager.with_below label: "Luis", detail: "3 bookings", href: day_path(@day, person: luis) %>
  …the day…
<% end %>
```

Each is optional, so is `detail:`, and a `nil` `href:` is none: without them
the page scrolls and bounces as ever. A pager can have only these, with no
`previous:` or `next:`.

In the apps a card in the gap says who or what is there, with a ring that
fills; letting go once it is full goes there, with a `:medium` haptic as it
fills. Pulling back first cancels, and a flick that only bounces never
counts. The old page then slides off the new one. Browsers, VoiceOver and
TalkBack get a link.

The page opens at the [same row](#opening-at-the-same-row) when it has one,
or else at its start.

**Pull to refresh** is off while there is a page above, as pulling down can't
do both. Use only `with_below` to keep it.

A finger that goes down in something that scrolls up and down by itself, or
in an element marked `data-bridgekit-pager-ignore`, doesn't pull.

## Opening at the same row

Pages are the same height down as the one they replace. Where rows differ in
height, mark them with a number, such as the minutes since midnight, and the
next page opens with the same one at the top, or the last before it:

```erb
<li data-bridgekit-pager-at="540">9:00</li>
```

A page opened from elsewhere starts at its row with
`data-bridgekit-pager-start`, if any, under the row's `scroll-margin-top`.

## Behaviour

The content sits in a `<turbo-frame>`, and turning the page loads only that
frame. The screen, its native bar, and whatever is above the pager stay, and
so does the scroll position. The URL is replaced, not pushed: a refresh shows
the same page, and Back leaves the screen instead of walking back through
the days. Links and forms in the content go to the whole page, as usual
(the frame is `target="_top"`).

Pull to refresh keeps the page too. Android's loads the URL the screen opened
with, so there the web half shows the page turned to again.

What is outside the pager doesn't change with it. To keep something in step
(the title, a date above), listen for `bridgekit--pager-web:change`, which
bubbles from the frame once the new page is in, with `{ url, label }`.

If the answer has no pager with that `id:` (a sign-in page, an error), it is
shown whole. If the request fails, the page slides back.

## Keeping pages current

The apps have the neighbours ready before anyone swipes to them, so what they
show can be from a while ago. The page that shows is loaded again by itself,
and with it the ones ahead, when it is from more than 30 seconds ago and

- a swipe or a link turned to it,
- the screen came back to it, or
- the app or the browser's tab was away and is back.

Only what changed in it changes on screen (a morph): the scroll position and
the page's controllers stay.

To see somebody else's change as it happens, broadcast a Turbo page refresh,
as for any other page. The hidden pages are updated too:

```ruby
class Appointment < ApplicationRecord
  belongs_to :calendar
  broadcasts_refreshes_to :calendar
end
```

```erb
<%# Outside the pager, for all its pages. Not in the hidden ones: each would hold a connection of its own. %>
<%= turbo_stream_from @calendar unless request.headers["X-Sec-Purpose"] == "prefetch" %>
```

On a page with a pager such a refresh is the pager's alone: its frame is
loaded again from the page's current URL, not the whole page. For what is
above it, listen for `bridgekit--pager-web:change`, which is sent then too, or
send a Turbo Stream with the frame. A page's own JavaScript asks for the same
with

```js
document.dispatchEvent(new CustomEvent("bridgekit--pager:refresh"))
```

The page isn't touched while the cursor is in one of its fields, one has been
changed, or a `<dialog>` in it is open; it is loaded again the next time it is
turned or gone back to. Mark anything else that must keep its state, such as
an open `<details>`, with an `id` and `data-turbo-permanent`. A page that
can't be loaded again stays as it is.

## One screen for all its pages

A form that saves and redirects to a day, a notification, or a link in the
title's menu would open a second pager on top of the one that is open. To go
back to that one and turn it to the page instead, say which pages are the
pager's in the path configuration:

```json
{ "patterns": ["^/days/"], "properties": { "pager": true } }
```

and register the handler, before Hotwire's own, once at launch:

```swift
Hotwire.registerRouteDecisionHandlers([
    PagerRouteDecisionHandler(),
    AppNavigationRouteDecisionHandler(),
    SafariViewControllerRouteDecisionHandler(),
    SystemNavigationRouteDecisionHandler()
])
```

```kotlin
Hotwire.registerRouteDecisionHandlers(
    PagerRouteDecisionHandler(),
    AppNavigationRouteDecisionHandler(),
    BrowserTabRouteDecisionHandler(),
    SystemNavigationRouteDecisionHandler()
)
```

Screens and modals on top of the pager close. The page is loaded even when it
is the one that shows, so what was just saved is there. With no pager open in
that tab, the visit opens a screen as usual. The pattern must match only
pages that render the pager.

## Native rendering

Both apps keep the two neighbours loaded in spare web views, off either side
of the screen, and one page more in the direction of the last swipe. The one
left two pages back is kept for turning around. A page still loading ahead is
waited for (1.5 seconds at most) sooner than requested twice. A sideways drag
moves a picture of the page with a neighbour beside it. Past the middle, or
with a flick, it turns; else it springs back.
The neighbour covers the page until the web has painted the same one under
it, for 8 seconds at most.

- **iOS:** the back swipe from the screen's edge still works. iOS 26's back
  swipe from anywhere waits for the pager's, and gets the drag back at an
  end, when there is no page on that side.
- **Android:** the system's back gesture from the edges is untouched. Pull
  to refresh is off while a finger turns the page.

Swipes can follow each other at once. The next one goes on from the page that
came in, even while it still slides, and the page after that is loaded
meanwhile; the web is asked for the last page only. With one page more loaded
ahead, two quick swipes find theirs ready. A swipe does nothing only while the
page in the middle is itself still loading, as what is beside it isn't known
yet.

These drags are left to the page:

- on something that scrolls sideways, a range input, an editable text, or a
  [swipe](swipe.md) row;
- on anything inside an element marked `data-bridgekit-pager-ignore` or `data-swipe="off"` (a map,
  a chart, a clock face being dragged);
- while text is selected, or with two fingers.

Inside a [segments](segments.md) frame with `swipe: true`, a swipe on the pager
is the pager's.

VoiceOver and TalkBack reach the same links as browsers: they are only
visually hidden in the apps.

### What it costs the server

A page opened loads the two beside it as whole pages, and the one after the
next, so four requests instead of one. A swipe then makes one more, to stay
that far ahead: the page it turned to is there already, with the one it came
from. A page that comes again (pull to refresh, going back to the screen, a
visit) loads both sides anew. The first swipe after
that makes two, as the page it leaves was never loaded ahead. A
[refresh](#keeping-pages-current) is up to four more, the page and those
ahead, so a swipe to a page from more than 30 seconds ago can make six.
The ones made ahead carry `X-Sec-Purpose: prefetch`, the header Turbo sends
for its own.
Skip what only a person's visit should do (marking as read, counting views):

```ruby
mark_as_read unless request.headers["X-Sec-Purpose"] == "prefetch"
```

The pages' scripts run in the spare web views too, but no native component
answers there.

The pages loaded ahead only need the pager: a page may leave out its header
when `X-Sec-Purpose` is `prefetch`, and for the frame's own request
(`turbo_frame_request?`).

## Messages

Web → native:

| Event | Data |
|---|---|
| `connect` | `{ previous: string \| null, next: string \| null, above: { label, detail } \| null, below: { label, detail } \| null, pull: string, release: string, position: number \| null, rtl: boolean, haptic: string \| null, background: string \| null, urls: boolean, again: boolean }`: absolute URLs, and the page's colour as `#rrggbb`. Sent once the page is painted, so also after every page turned, and when the URLs change. |
| `touch` | `{ turns: boolean, pulls: boolean, top: number, visible: number, at: { value, y, past } \| null }`, for every finger that goes down, in CSS px: whether a drag sideways from there may turn the page, and one up or down pull it past its end; where the pager starts from the top of the document, and where it starts showing on screen, under a sticky header; and the marked row there, with how much of it is above that. iOS asks for it, with a `bridgekit--pager:touch` event, when the page never got the touch because it stopped its scrolling |
| `jump` | `{ visible: number }`: the page is loading another by itself, from a link. A `connect` or `failed` follows. |
| `failed` | `{ leaving: boolean }`: the page asked for couldn't be loaded, or, when `leaving`, something with no pager came instead and is about to be visited |
| `refresh` | `{}`: what the pages say may have changed. The app loads those ahead again, once the page is still, and until then sends no `html` with a swipe. Apps from before it ignore it. |
| `disconnect` | `{}` |

`urls: true` says that the page takes a `url` with a swipe's `direction`. Apps
from before it ignore it, and send only the `direction`.

`again: true` marks a repeat of the same `connect`, 300 ms later: Hotwire
drops a message whose URL isn't the web view's, and on Android the web
view's can lag behind just after the page replaced its own.

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| `connect` | `{ direction: "previous" \| "next" \| "above" \| "below" }`, when a swipe or a pull is let go | Clicks that link; the new page's `connect` follows. |
| `connect` | `{ direction: "previous" \| "next", url: string, html: string \| null }`, the same from an app that has the page loaded, to a page whose `connect` said `urls` | Shows that page in the frame, without a request when `html` has its frame. After several quick swipes it is the last page, not the next one. |
| `connect` | `{ url: string }`, for a visit [brought to this screen](#one-screen-for-all-its-pages) while it shows | Loads that page. |

When another screen is on top, the app leaves the page's URL in
`sessionStorage` before it goes back (`bridgekit-pager:asked`, with the
time), and the pager shows that page instead of the one it had.
