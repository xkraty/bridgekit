import { Controller } from "@hotwired/stimulus"

// Prints the bridgekit events named in data-log-events-value (space
// separated) that bubble up to this element, so a page shows what the app
// answered: <div data-controller="log" data-log-events-value="bridgekit--location:located">
export default class extends Controller {
  static targets = ["output"]
  static values = { events: String }

  connect() {
    this.listener = (event) => this.print(event)
    this.names.forEach((name) => this.element.addEventListener(name, this.listener))
  }

  disconnect() {
    this.names.forEach((name) => this.element.removeEventListener(name, this.listener))
  }

  get names() {
    return this.eventsValue.split(/\s+/).filter(Boolean)
  }

  print(event) {
    if (!this.hasOutputTarget) return
    const line = document.createElement("li")
    const name = document.createElement("strong")
    name.textContent = event.type.replace(/^bridgekit--/, "")
    const detail = document.createElement("code")
    detail.textContent = JSON.stringify(event.detail, (key, value) => (value instanceof Response ? `HTTP ${value.status}` : value instanceof File ? `${value.name} (${value.size} bytes)` : value))
    line.append(name, " ", detail)
    this.outputTarget.prepend(line)
    this.outputTarget.hidden = false
  }
}
