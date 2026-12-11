import { Controller } from "@hotwired/stimulus"

// Lists what bridgekit--contacts:loaded brings, like an app's import screen.
export default class extends Controller {
  static targets = ["list", "message"]

  show({ detail: { status, contacts } }) {
    this.messageTarget.textContent = `${contacts.length} contacts (${status})`
    this.listTarget.replaceChildren(...contacts.slice(0, 200).map((contact) => {
      const item = document.createElement("li")
      item.textContent = `${contact.name}: ${contact.phones.join(", ") || "no phone"}`
      return item
    }))
  }

  explain() {
    this.messageTarget.textContent = "No access to the contacts. Allow it in Settings."
    this.listTarget.replaceChildren()
  }
}
