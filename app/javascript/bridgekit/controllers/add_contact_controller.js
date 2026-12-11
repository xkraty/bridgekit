// The web half of the "add-contact" bridge component: a link that offers to
// save a person or a business to the phone's address book, on the system's
// new-contact card. Native halves:
// ios/Sources/Bridgekit/AddContactComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/AddContactComponent.kt.
// Rendered by Bridgekit::AddContact; contract in docs/components/add-contact.md.
//
// Web → native:
//   "add"  { givenName?, familyName?, organization?, jobTitle?, phones?, emails?, url?, note?,
//            address?: { street?, city?, postalCode?, region?, country? } }
// Native → web, the reply:
//   { status: "saved" | "cancelled" | "unavailable" }
//
// Dispatches bridgekit--add-contact:result with { status }. Browsers never
// load it: there the link downloads the contact as a vCard.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

const STATUSES = [ "saved", "cancelled", "unavailable" ]

export default class extends BridgeComponent {
  static component = "add-contact"
  static values = { contact: Object }

  add(event) {
    event.preventDefault()
    this.send("add", this.contactValue, ({ data }) => {
      this.dispatch("result", { detail: { status: STATUSES.includes(data?.status) ? data.status : "unavailable" } })
    })
  }
}
