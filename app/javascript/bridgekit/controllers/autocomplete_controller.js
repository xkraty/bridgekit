// The web half of the "autocomplete" bridge component: a form field that
// picks one of many in a native sheet with a search field. Native halves:
// ios/Sources/Bridgekit/AutocompleteComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/AutocompleteComponent.kt.
// Rendered by Bridgekit::Autocomplete; contract in
// docs/components/autocomplete.md.
//
// Web → native:
//   "open"     { title, placeholder?, value }  value: the field's, "" for none
//   "results"  { query, options: [{ value, title, subtitle?, image?, initials?, color?, iosIcon?, androidIcon? }], note? }
//              after "open", and after each query; note: a line under the
//              options, or in their place when there are none
//   "close"    the page went away under the sheet
// Native → web, as replies to "open":
//   { status: "typing", query }     the search field's text changed
//   { status: "picked", value }     an option was tapped; the sheet closes
//   { status: "cancelled" }         the sheet was closed without a choice
//
// The page does the searching, with its own session; the app only draws. The
// form is under the sheet all along, so what was typed in it stays.
// Browsers never load this: bridgekit--autocomplete-web opens a <dialog>.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { AutocompleteField, OptionSearch } from "bridgekit/helpers/autocomplete"

export default class extends BridgeComponent {
  static component = "autocomplete"

  open(event) {
    // Not for the web half, which is on the same button.
    event.preventDefault()
    event.stopImmediatePropagation()
    const field = new AutocompleteField(this.element)
    if (field.disabled) return

    this.search?.stop()
    const { title, placeholder } = field.config
    const search = this.search = new OptionSearch(field.config, results => this.send("results", results))
    document.activeElement?.blur?.()
    this.send("open", { title, placeholder, value: field.value }, ({ data }) => this.#answer(data, field, search))
    search.run("")
  }

  disconnect() {
    super.disconnect()
    if (!this.search) return
    this.#finish()
    this.send("close")
  }

  #answer({ status, query, value }, field, search) {
    if (search !== this.search) return
    if (status === "typing") {
      search.type(query ?? "")
      return
    }
    const option = status === "picked" && search.find(value)
    this.#finish()
    if (!option) return
    field.choose(option)
    this.dispatch("picked", { detail: { option } })
  }

  #finish() {
    this.search?.stop()
    this.search = null
  }
}
