# date-picker

A date, time or date-and-time field that opens the system's picker in a
sheet: an inline calendar for dates, wheels for times, with a minute step
(every 15 minutes) and the field's `min` and `max`. The web view's own
pickers have no minute step on iOS.

| Half | File |
|---|---|
| Rails | `Bridgekit::DatePicker.data` (`app/components/bridgekit/date_picker.rb`) |
| Web | `bridgekit--date-picker` (`app/javascript/bridgekit/controllers/date_picker_controller.js`) |
| iOS | `DatePickerComponent` (`ios/Sources/Bridgekit/DatePickerComponent.swift`) |
| Android | `DatePickerComponent` (`android/bridgekit/src/main/java/dev/bridgekit/DatePickerComponent.kt`) |

## Markup

```erb
<%= form.datetime_field :starts_at, step: 900, min: Time.current.beginning_of_hour,
      data: Bridgekit::DatePicker.data(title: "Starts") %>
<%= form.time_field :opens_at, data: Bridgekit::DatePicker.data(minute_interval: 30) %>
<%= form.date_field :birthday, required: true, data: Bridgekit::DatePicker.data %>
```

On an `<input type="date">`, `"time"` or `"datetime-local"`.

| Option | Default | Meaning |
|---|---|---|
| `minute_interval:` | the input's `step` (seconds ÷ 60), else 1 | One of 1, 2, 3, 4, 5, 6, 10, 12, 15, 20, 30; anything else raises. |
| `title:` | | The sheet's title. |
| `immediate:` | `false` | For a date that navigates (jump to a day). On iOS 16+ the day tapped is picked and the sheet closes, with no Done. Android keeps Material's OK. |
| `today:` | | With `immediate:`, the title of a button that picks today (iOS 16+). Left out when today is outside `min` and `max`. |
| `data:` | | The input's own data, merged. |

In the app the input is read-only, so neither the keyboard nor the web
view's picker opens; a tap opens the sheet. Done writes the value in the
input's own format (`2026-12-11`, `09:15`, `2026-12-11T09:15`) with
bubbling `input` and `change` events. A field that isn't `required` also
gets **Clear**, which empties it. Values have no time zone, like the
web's: they are read and shown in the phone's.

## Web fallback

The plain input, with the browser's picker.

## Messages

Web → native:

```json
{ "mode": "datetime", "value": "2026-12-11T09:15", "min": "2026-12-11T09:00", "minuteInterval": 15, "title": "Starts", "clearable": true, "locale": "it" }
```

`locale` is the page's `lang`; `immediate` and `today` come only when set.

Native → web, the reply: `{ "status": "picked", "value": "2026-12-11T09:30" }`,
`{ "status": "cleared" }` or `{ "status": "cancelled" }`.

## Native rendering

- **iOS:** `UIDatePicker` (`.inline` for dates, `.wheels` for times) in a
  sheet as tall as the picker, with Cancel, Done and Clear, in the page's
  language. With `immediate:`, a `UICalendarView` with Cancel and today.
- **Android:** `MaterialDatePicker` (days outside `min`/`max` can't be picked), then `MaterialTimePicker` for times; the time is rounded to the minute step and kept between `min` and `max`. Material's pickers have no Clear button, so Android never answers `cleared`.
