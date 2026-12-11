// The web half of the "location" bridge component: a button that asks for
// the phone's current position once and fills form fields with it, such as
// a check-in or an address form's "Use my location". Native halves:
// ios/Sources/Bridgekit/LocationComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/LocationComponent.kt.
// Rendered by Bridgekit::Location; contract in docs/components/location.md.
//
// Web → native:
//   "locate"  { precise }
// Native → web, the reply:
//   { status: "located" | "denied" | "unavailable", latitude?, longitude?, accuracy? }
//
// On each reply: dispatches bridgekit--location:result; when located, fills
// fields-value ({ latitude: "#lat", … }, inside the button's form first) and
// dispatches bridgekit--location:located with the position. Browsers never
// load it, and bridgekit.css hides the button there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { fillFields } from "bridgekit/helpers/contacts"
import { locationReply } from "bridgekit/helpers/location"

export default class extends BridgeComponent {
  static component = "location"
  static values = { fields: Object, precise: { type: Boolean, default: true } }

  #locating = false

  locate(event) {
    event?.preventDefault()
    if (this.#locating) return
    this.#locating = true
    this.element.setAttribute("aria-busy", "true")

    this.send("locate", { precise: this.preciseValue }, ({ data }) => {
      this.#locating = false
      this.element.removeAttribute("aria-busy")
      const reply = locationReply(data)
      this.dispatch("result", { detail: reply })
      if (reply.status !== "located") return
      fillFields(this.fieldsValue, reply, { scope: this.element.closest("form"), root: document })
      this.dispatch("located", { detail: reply })
    })
  }
}
