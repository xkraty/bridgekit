// The web half of the "contacts" bridge component: reads the phone's
// address book, with the person's permission, and hands it to the page.
// Native halves: ios/Sources/Bridgekit/ContactsComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ContactsComponent.kt.
// Rendered by Bridgekit::Contacts; contract in docs/components/contacts.md.
//
// Web → native:
//   "read"  {}  asks for permission first if the phone hasn't been asked yet
//   "more"  {}  with limited access (iOS 18+), opens the system picker to
//               share more contacts; otherwise the same as "read"
// Native → web, as the reply to either:
//   { status: "authorized" | "limited" | "denied", contacts: [{ name, phones: [...] }] }
//   contacts with a name only, in the address book's order, mobile phone first
//
// Read-only: drawing the list is the page's job. This controller reads when
// it connects (unless read-value is false, or on a Turbo cache preview) and
// on its `read` action, offers more contacts on its `more` action, sets
// status-value ("loading", then the reply's status) for CSS, and dispatches
// bridgekit--contacts:loaded { contacts, status } or
// bridgekit--contacts:denied { status }.
//
// Browsers never load it (a BridgeComponent loads only where the app
// advertises "contacts"), and bridgekit.css hides its element there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { contactsReply } from "bridgekit/helpers/address_book"

export default class extends BridgeComponent {
  static component = "contacts"
  static values = { read: { type: Boolean, default: true }, status: String }

  connect() {
    super.connect()
    // Stimulus connects again when Turbo renders the page for real; the
    // cached preview shown before it would read the whole address book once
    // more for nothing.
    if (this.readValue && !document.documentElement.hasAttribute("data-turbo-preview")) this.read()
  }

  read(event) {
    this.#ask("read", event)
  }

  // "Añadir más contactos": show it only while the status is limited.
  more(event) {
    this.#ask("more", event)
  }

  #ask(name, event) {
    event?.preventDefault()
    this.statusValue = "loading"
    this.send(name, {}, ({ data }) => {
      const { status, contacts } = contactsReply(data)
      this.statusValue = status
      if (status === "denied") this.dispatch("denied", { detail: { status } })
      else this.dispatch("loaded", { detail: { status, contacts } })
    })
  }
}
