// The web half of the "calendar-event" bridge component: a button that adds
// an event to the phone's calendar through the system's editor. Native
// halves: ios/Sources/Bridgekit/CalendarEventComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/CalendarEventComponent.kt.
// Rendered by Bridgekit::CalendarEvent; contract in docs/components/calendar-event.md.
//
// Web → native:
//   "add"  { title, start, end?, allDay?, location?, notes?, url? }
// Native → web, as the reply to "add":
//   { status: "saved" | "cancelled" | "denied" | "opened" | "unavailable" }
//   iOS knows whether the person saved; Android only that the editor opened.
//
// Each reply dispatches bridgekit--calendar-event:<status> { status }.
// Browsers never load it: the link to the .ics file (ics:) is the web
// version, and without one bridgekit.css hides the button.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { calendarPayload, calendarStatus } from "bridgekit/helpers/calendar"

export default class extends BridgeComponent {
  static component = "calendar-event"
  static values = { event: Object }

  add(event) {
    const payload = calendarPayload(this.eventValue)
    if (!payload) return
    event?.preventDefault()
    this.send("add", payload, ({ data }) => {
      const status = calendarStatus(data)
      this.dispatch(status, { detail: { status } })
    })
  }
}
