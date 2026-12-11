# calendar-event

A button that adds an event to the phone's calendar through the system's
own editor, prefilled from the page: a booking confirmation's "Add to my
calendar". The person checks the event and taps Add. No calendar
permission on iOS 17+ or Android.

| Half | File |
|---|---|
| Rails | `Bridgekit::CalendarEvent` (`app/components/bridgekit/calendar_event.rb`) |
| Web | `bridgekit--calendar-event` (`app/javascript/bridgekit/controllers/calendar_event_controller.js`) |
| iOS | `CalendarEventComponent` (`ios/Sources/Bridgekit/CalendarEventComponent.swift`) |
| Android | `CalendarEventComponent` (`android/bridgekit/src/main/java/dev/bridgekit/CalendarEventComponent.kt`) |

## Markup

```erb
<%= render Bridgekit::CalendarEvent.new(title: "Haircut with Rita",
      starts_at: @booking.starts_at, ends_at: @booking.ends_at,
      location: @business.address, url: booking_url(@booking),
      ics: booking_path(@booking, format: :ics), class: "btn") do %>
  Add to my calendar
<% end %>
```

| Option | Default | Meaning |
|---|---|---|
| `title:` | required | The event's title. |
| `starts_at:` | required | A `Time` (or a `Date` with `all_day: true`). |
| `ends_at:` | an hour later | The end; before the start raises. For an all-day event, the last day, included. |
| `all_day:` | `false` | Sends dates instead of times. |
| `location:`, `notes:`, `url:` | none | Prefilled in the editor. Android has no URL field, so the URL joins the notes. |
| `ics:` | none | A link to the event as an `.ics` file. The element is then an `<a>` to it, so browsers download it, and the apps open the editor instead. |
| `label:` / block | the title | The button's text. |
| `class:`, `data:`, … | | Passed to the element. |

## Web fallback

With `ics:`, the link: browsers download the file and offer to add it.
Without it there is none, and `data-bridgekit-requires="calendar-event"`
hides the button outside the apps.

## Events

`bridgekit--calendar-event:<status>` with `{ status }` after each answer,
for a toast or an analytics call:

| Status | When |
|---|---|
| `saved` | iOS: the person tapped Add. |
| `cancelled` | iOS: they cancelled; either platform: the event had no readable start. |
| `denied` | iOS before 17: no calendar access. |
| `opened` | Android: the calendar app's editor opened. Android doesn't say whether the person saved. |
| `unavailable` | Android: no app takes the event. |

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `add` | `{ title, start, end?, allDay?, location?, notes?, url? }` | The element's `add` action (a click). `start` and `end` are ISO 8601 times with an offset, or `YYYY-MM-DD` dates when `allDay`. |

Native → web, the reply: `{ status }`, one of the statuses above.

## Native rendering

- **iOS:** `EKEventEditViewController` with an `EKEvent` built from the
  message, presented from the topmost screen. On iOS 17+ it runs out of
  process when the app has no calendar access, so nothing is asked. Before
  iOS 17 it needs full access, asked here once; the app declares
  `NSCalendarsUsageDescription`, and without it the reply is `denied`. An
  all-day date is midnight in the phone's time zone.
- **Android:** `Intent.ACTION_INSERT` on `CalendarContract.Events`, with the
  title, begin and end, all-day flag, location and description (notes,
  then the URL). No permission. All-day events run from UTC midnight to the
  UTC midnight after the last day, as the calendar provider stores them.
