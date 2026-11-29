// The web half of the "contact-picker" bridge component: a button that opens
// the system contact picker and fills form fields from the contact picked.
// Native halves: ios/Sources/Bridgekit/ContactPickerComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ContactPickerComponent.kt.
// Rendered by Bridgekit::ContactPicker; contract in docs/components/contact-picker.md.
//
// Web → native:
//   "pick"  { fields: ["name", "givenName", "familyName", "phone", "email"] }
//           only the fields the page maps, so the native side knows whether
//           to ask which phone or which email
// Native → web, as the reply to "pick" (none when the picker is cancelled):
//   { name?, givenName?, familyName?, phone?, email? }
//
// There is no web version: bridgekit.css hides the button everywhere except
// in a shell that registered "contact-picker", and in browsers this
// controller doesn't load at all.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { fillFields, requestedFields } from "bridgekit/helpers/contacts"

export default class extends BridgeComponent {
  static component = "contact-picker"
  static values = { fields: Object }

  pick(event) {
    event.preventDefault()
    this.send("pick", { fields: requestedFields(this.fieldsValue) }, ({ data }) => {
      fillFields(this.fieldsValue, data, { scope: this.element.closest("form"), root: document })
      this.dispatch("picked", { detail: { contact: data } })
    })
  }
}
