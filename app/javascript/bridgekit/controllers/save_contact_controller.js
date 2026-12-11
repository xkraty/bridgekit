// The web half of the "save-contact" bridge component: saves a contact to
// the phone's address book without a screen, and asks for the permission
// that takes. Native halves:
// ios/Sources/Bridgekit/SaveContactComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/SaveContactComponent.kt.
// Rendered by Bridgekit::SaveContact; contract in docs/components/save-contact.md.
//
// Web → native:
//   "save"  add-contact's contact; never asks for permission
//   "ask"   {}  asks for permission, if the phone can still ask
// Native → web, the replies:
//   to "save"  { status: "saved" | "exists" | "cancelled" | "denied" | "unavailable" }
//   to "ask"   { status: "authorized" | "limited" | "denied" }
//
// Saves when it connects with a contact-value (not on a Turbo cache
// preview), and dispatches bridgekit--save-contact:result or :access with
// { status }. Browsers never load it.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

const RESULTS = [ "saved", "exists", "cancelled", "denied", "unavailable" ]
const ACCESS = [ "authorized", "limited", "denied" ]

export default class extends BridgeComponent {
  static component = "save-contact"
  static values = { contact: Object }

  connect() {
    super.connect()
    if (!this.hasContactValue || document.documentElement.hasAttribute("data-turbo-preview")) return

    this.send("save", this.contactValue, ({ data }) => {
      this.dispatch("result", { detail: { status: RESULTS.includes(data?.status) ? data.status : "unavailable" } })
    })
  }

  // Leaves the click alone, so a checkbox or a submit button does its thing.
  ask() {
    this.send("ask", {}, ({ data }) => {
      this.dispatch("access", { detail: { status: ACCESS.includes(data?.status) ? data.status : "denied" } })
    })
  }
}
