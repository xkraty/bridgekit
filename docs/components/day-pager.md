# day-pager

Days to swipe between, under a header of the page's own that stays put: a
week to pick from, a month, a filter. In the apps each day is a native page
with a web view of its own, and the days either side are loaded ahead, so a
swipe shows the next day at once.

| Half | File |
|---|---|
| Rails | `Bridgekit::DayPager` (`app/components/bridgekit/day_pager.rb`) |
| Web | `bridgekit--day-pager` (`app/javascript/bridgekit/controllers/day_pager_controller.js`) |
| iOS | `DayPagerComponent`, `DayPagerViewController` (`ios/Sources/Bridgekit/`) |
| Android | `DayPagerComponent` (`android/bridgekit/src/main/java/dev/bridgekit/DayPagerComponent.kt`) |

## Markup

```erb
<%= tag.div data: Bridgekit::DayPager.data(date: @day, url: day_path("{date}")) do %>
  <% @week.each do |date| %>
    <%= link_to date.day, agenda_path(day: date), data: Bridgekit::DayPager.show(date) %>
  <% end %>
  <%= tag.div data: Bridgekit::DayPager.page do %>
    …the day, for browsers…
  <% end %>
<% end %>
```

- `data(date:, url:)` goes on the element around the header and the day.
  `url` is one day's page, with `{date}` where its ISO date goes. That page
  renders the day alone, without a title, a header or navigation.
- `page` goes on the element whose place the native days take. It is the last
  thing on the page: the native days cover everything from its top down.
- `show(date)` goes on a link to a day. Without a date it goes on a date
  field, such as one with `Bridgekit::DatePicker.data`.

Every day that settles, swiped to or shown, is a `bridgekit--day-pager:day`
event with `{ date }` in its detail: mark it in the header, and change the
address with `history.replaceState` so a reload opens on it. Wait for the
event to change the address: Android drops a message, such as the tap's
`show`, when the page's address has changed by the time it arrives.

A day's page may mark its rows with `data-day-pager-minute` (minutes since
midnight): the day swiped to then opens at the time on screen. It opens first
at the row with `data-day-pager-start`, if any. A row's `scroll-margin-top`
is kept above it.

## Web fallback

The page's own day, and links that go to each day. An app build without the
component shows the same.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `connect` | `{ date, url, top }` | On connect, on a cache restore, and when `url` changes. `top` is where the days start, in CSS pixels from the top of the page. |
| `layout` | `{ top }` | The header's height changed. |
| `show` | `{ date }` | A day tapped in the header, or picked. |
| `disconnect` | `{}` | The element left the page. |

Native → web, the reply to `connect`:

| Data | When |
|---|---|
| `{ date }` | On `connect`, and on every day that settles. |

The day on screen is the app's: a page that connects again (after a form, a
filter, another screen) is told it, whatever `date` it sends, and the days
load again in place. So to change something on a day from a sheet, redirect
with `refresh_or_redirect_to`: the page under the sheet reloads and the days
with it, with no blink.

## Native rendering

- **iOS:** three web views in a paging scroll view, each with its own
  Hotwire Native `Session`, so bridge components work inside a day. A tap on
  a day slides it in. Pull to refresh is the day's.
- **Android:** a `ViewPager2` of web views. Bridge components don't run
  inside a day there: use plain links and forms in it.
- A link in a day goes to the page's navigator, so the app's path
  configuration decides if it is pushed or a sheet.
