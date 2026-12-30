// The web half of the "date-picker" bridge component: a date, time or
// date-and-time field that opens the system's picker in a sheet, with a
// minute step (every 15 minutes) and the field's min and max. Native
// halves: ios/Sources/Bridgekit/DatePickerComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/DatePickerComponent.kt. Put on an <input> by Bridgekit::DatePicker.data; contract in
// docs/components/date-picker.md.
//
// Web → native:
//   "pick"  { mode: "date" | "time" | "datetime", value?, min?, max?, minuteInterval, title?, clearable,
//            locale?, immediate?, today?, marks? }
//   "marks" { days: { "2026-12-30": 0.6 } }  how full the days of a month asked for are
// Native → web, the reply:
//   { status: "picked" | "cleared" | "cancelled", value? }  value as the input writes it
//   { status: "month", value: "2026-12" }  with marks, each month the sheet shows, before the answer
//
// In the app the input is read-only and a tap doesn't focus it, so the web
// view's own picker and the keyboard stay away (iOS opens its picker for a
// focused date input even when it is read-only, under the sheet, and keeps
// the native bar disabled while it is up). A tap opens the sheet; the value picked is written
// with bubbling input and change events. Browsers never load it, so the
// input is a plain date field there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { datePickerRequest, datePickerValue, dayMarks, marksURL } from "bridgekit/helpers/date_picker"

const MARK = "data-bridgekit--date-picker-locked"
const keepUnfocused = event => event.preventDefault()

export default class extends BridgeComponent {
  static component = "date-picker"
  static values = { minuteInterval: Number, title: String, immediate: Boolean, today: String, marks: String }

  #wasReadOnly = false

  connect() {
    super.connect()
    // Ours, not the page's, when marked: connect runs again on the same input
    // (native:restore), and a page Turbo cached keeps the read-only it had.
    this.#wasReadOnly = this.element.readOnly && !this.element.hasAttribute(MARK)
    if (this.#wasReadOnly) return
    this.element.readOnly = true
    this.element.setAttribute(MARK, "")
    this.element.addEventListener("mousedown", keepUnfocused)
  }

  disconnect() {
    this.element.readOnly = this.#wasReadOnly
    this.element.removeAttribute(MARK)
    this.element.removeEventListener("mousedown", keepUnfocused)
    super.disconnect()
  }

  pick(event) {
    if (this.#wasReadOnly || this.element.disabled) return
    const request = datePickerRequest(this.element, {
      minuteInterval: this.minuteIntervalValue, title: this.titleValue, immediate: this.immediateValue,
      today: this.todayValue, marks: this.marksValue, locale: this.element.closest("[lang]")?.lang
    })
    if (!request) return
    event.preventDefault()
    this.element.blur()

    this.send("pick", request, ({ data }) => {
      const marks = marksURL(this.marksValue, data)
      if (marks) return this.#mark(marks)

      const value = datePickerValue(data, request.mode)
      if (value === null) return
      this.element.value = value
      for (const type of [ "input", "change" ]) this.element.dispatchEvent(new Event(type, { bubbles: true }))
    })
  }
  // Without them the calendar is only plainer.
  async #mark(url) {
    try {
      const response = await fetch(url, { headers: { Accept: "application/json" } })
      if (response.ok) this.send("marks", { days: dayMarks(await response.json()) })
    } catch (error) {
      console.warn("date-picker: no marks from", url, error)
    }
  }
}
