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
| `marks:` | | With `immediate:`, a URL that says how full each day is: [marks](#how-full-the-days-are) (iOS 16+). |
| `data:` | | The input's own data, merged. |

In the app the input is read-only, so neither the keyboard nor the web
view's picker opens; a tap opens the sheet. Done writes the value in the
input's own format (`2026-12-11`, `09:15`, `2026-12-11T09:15`) with
bubbling `input` and `change` events. A field that isn't `required` also
gets **Clear**, which empties it. Values have no time zone, like the
web's: they are read and shown in the phone's.

### How full the days are

`marks:` is a URL with `{month}` in it. The calendar asks for each month it
shows, and draws a short line under each day, as full as the day:

```erb
<%= form.date_field :day, data: Bridgekit::DatePicker.data(immediate: true, marks: month_path("{month}")) %>
```

```ruby
get "months/:month", to: "months#show", as: :month  # /months/2026-12

render json: { "2026-12-30": 0.6, "2026-12-31": 1 }  # 0 is an empty line; a day left out has none
```

Material's calendar on Android has no room for it, and browsers keep their own.

## Web fallback

The plain input, with the browser's picker.

## Messages

Web → native:

```json
{ "mode": "datetime", "value": "2026-12-11T09:15", "min": "2026-12-11T09:00", "minuteInterval": 15, "title": "Starts", "clearable": true, "locale": "it" }
```

`locale` is the page's `lang`; `immediate`, `today` and
`marks` (`true`) come only when set.

Native → web, the reply: `{ "status": "picked", "value": "2026-12-11T09:30" }`,
`{ "status": "cleared" }` or `{ "status": "cancelled" }`. With `marks`, it is
first `{ "status": "month", "value": "2026-12" }` for each month shown, and
the web sends a `marks` event, `{ "days": { "2026-12-30": 0.6 } }`.

## Native rendering

- **iOS:** `UIDatePicker` (`.inline` for dates, `.wheels` for times) in a
  sheet as tall as the picker, with Cancel, Done and Clear, in the page's
  language. With `immediate:`, a `UICalendarView` with Cancel and today.
- **Android:** `MaterialDatePicker` (days outside `min`/`max` can't be picked), then `MaterialTimePicker` for times; the time is rounded to the minute step and kept between `min` and `max`. Material's pickers have no Clear button, so Android never answers `cleared`.
