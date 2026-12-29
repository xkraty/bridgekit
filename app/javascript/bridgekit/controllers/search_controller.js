// The web half of the "search" bridge component: a native search bar in the
// navigation bar drives the page's own search form. Native halves:
// ios/Sources/Bridgekit/SearchComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/SearchComponent.kt.
// Rendered by Bridgekit::Search; contract in docs/components/search.md.
//
// Web → native:
//   "connect"    { query, placeholder?, placement? }  the field's value and
//                placeholder, sent on connect and on a cache restore;
//                placement: "toolbar" for the bottom toolbar (iOS 26)
//   "disconnect" the bar goes
// Native → web, as the reply to "connect":
//   { query, submit? }  the bar's text as it changes; submit: true when the
//                keyboard's Search key was tapped
//
// A reply writes the query into the field and, after `delay` ms without
// another (at once on submit), dispatches bridgekit--search:query { query }.
// Unless that is cancelled, the form's GET request loads into the frame
// named by `frame` (the screen stays), else the form is submitted.
//
// Inert in browsers: a BridgeComponent only loads when the app advertises
// "search", and bridgekit.css hides the form only then.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { searchURL } from "bridgekit/helpers/native"

export default class extends BridgeComponent {
  static component = "search"
  static values = { frame: String, delay: { type: Number, default: 300 }, placement: String }

  connect() {
    super.connect() // replays the message when Turbo restores a cached page
    const field = this.#field
    if (!field) return

    const payload = { query: field.value }
    if (field.placeholder) payload.placeholder = field.placeholder
    if (this.placementValue) payload.placement = this.placementValue
    this.send("connect", payload, ({ data }) => this.#type(data))
  }

  disconnect() {
    clearTimeout(this.timer)
    super.disconnect()
    this.send("disconnect")
  }

  #type({ query = "", submit = false }) {
    const field = this.#field
    if (!field) return

    field.value = query
    clearTimeout(this.timer)
    if (submit) {
      this.#search()
    } else {
      this.timer = setTimeout(() => this.#search(), this.delayValue)
    }
  }

  #search() {
    const field = this.#field
    const query = this.dispatch("query", { detail: { query: field?.value ?? "" }, cancelable: true })
    if (query.defaultPrevented || !field?.form) return

    const form = field.form
    const frame = this.frameValue && document.getElementById(this.frameValue)
    if (frame && window.Turbo) {
      window.Turbo.visit(searchURL(form.action, new FormData(form)), { frame: this.frameValue })
    } else {
      form.requestSubmit()
    }
  }

  get #field() {
    return this.element.querySelector('input[type="search"]') ||
      this.element.querySelector('input:not([type="hidden"]):not([type="submit"])')
  }
}
