// The web half of the "date-picker" bridge component: a date, time or
// date-and-time field that opens the system's picker in a sheet, with a
// minute step (every 15 minutes) and the field's min and max. Native
// halves: ios/Sources/Bridgekit/DatePickerComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/DatePickerComponent.kt. Put on an <input> by Bridgekit::DatePicker.data; contract in
// docs/components/date-picker.md.
//
// Web → native:
//   "pick"  { mode: "date" | "time" | "datetime", value?, min?, max?, minuteInterval, title?, clearable }
// Native → web, the reply:
//   { status: "picked" | "cleared" | "cancelled", value? }  value as the input writes it
//
// In the app the input is read-only (so the web view's own picker and the
// keyboard stay away) and a tap opens the sheet; the value picked is written
// with bubbling input and change events. Browsers never load it, so the
// input is a plain date field there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { datePickerRequest, datePickerValue } from "bridgekit/helpers/date_picker"

export default class extends BridgeComponent {
  static component = "date-picker"
  static values = { minuteInterval: Number, title: String }

  #wasReadOnly = false

  connect() {
    super.connect()
    this.#wasReadOnly = this.element.readOnly
    this.element.readOnly = true
  }

  disconnect() {
    this.element.readOnly = this.#wasReadOnly
    super.disconnect()
  }

  pick(event) {
    if (this.#wasReadOnly || this.element.disabled) return
    const request = datePickerRequest(this.element, { minuteInterval: this.minuteIntervalValue, title: this.titleValue })
    if (!request) return
    event.preventDefault()
    this.element.blur()

    this.send("pick", request, ({ data }) => {
      const value = datePickerValue(data, request.mode)
      if (value === null) return
      this.element.value = value
      for (const type of [ "input", "change" ]) this.element.dispatchEvent(new Event(type, { bubbles: true }))
    })
  }
}
