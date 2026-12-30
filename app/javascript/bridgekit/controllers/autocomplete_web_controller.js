// The web version of "autocomplete": the same field with its sheet drawn as a
// <dialog> of the page, for browsers and app builds without the component.
// Rendered by Bridgekit::Autocomplete; contract in
// docs/components/autocomplete.md. Where the app has the native sheet,
// bridgekit--autocomplete stops the click before it gets here.
import { Controller } from "@hotwired/stimulus"
import { AutocompleteField, OptionSearch } from "bridgekit/helpers/autocomplete"

export default class extends Controller {
  static targets = [ "dialog", "search", "list", "note" ]

  // Closed before Turbo caches the page, or it would come back open.
  disconnect() {
    this.close()
  }

  open(event) {
    event.preventDefault()
    const field = this.field = new AutocompleteField(this.element)
    this.value = field.value
    this.searchTarget.value = ""
    this.#show({ options: [] })
    this.options = new OptionSearch(field.config, results => this.#show(results))
    this.options.run("")
    this.dialogTarget.showModal()
    // With a mouse there is a keyboard too; on a phone it would cover the list.
    if (window.matchMedia?.("(pointer: fine)").matches) this.searchTarget.focus()
  }

  type() {
    this.options?.type(this.searchTarget.value)
  }

  choose({ currentTarget }) {
    const option = this.options?.find(currentTarget.dataset.value)
    this.close()
    if (!option) return
    this.field.choose(option)
    this.dispatch("picked", { detail: { option }, prefix: "bridgekit--autocomplete" })
  }

  close() {
    this.options?.stop()
    if (this.hasDialogTarget && this.dialogTarget.open) this.dialogTarget.close()
  }

  // However it closed (Escape too): nothing left to load, or in Turbo's cache.
  closed() {
    this.options?.stop()
    this.#show({ options: [] })
  }

  // The backdrop is the dialog itself; everything in it is a child.
  closeOutside({ target }) {
    if (target === this.dialogTarget) this.close()
  }

  // Up and down go through the field and the options. Enter in the field must
  // not submit the form around it.
  move(event) {
    if (event.key === "Enter" && event.target === this.searchTarget) event.preventDefault()
    if (event.key !== "ArrowDown" && event.key !== "ArrowUp") return
    event.preventDefault()
    const stops = [ this.searchTarget, ...this.listTarget.querySelectorAll("button") ]
    const next = stops.indexOf(document.activeElement) + (event.key === "ArrowDown" ? 1 : -1)
    stops[Math.min(Math.max(next, 0), stops.length - 1)].focus()
  }

  #show({ options, note = "" }) {
    this.listTarget.replaceChildren(...options.map(option => this.#row(option)))
    this.listTarget.hidden = options.length === 0
    this.listTarget.parentElement.scrollTop = 0
    this.noteTarget.textContent = note
  }

  #row(option) {
    const button = element("button", "option", { type: "button", "aria-pressed": String(option.value === this.value) })
    button.dataset.value = option.value
    button.addEventListener("click", event => this.choose(event))
    if (option.image) {
      button.append(element("img", "avatar", { src: option.image, alt: "", loading: "lazy" }))
    } else if (option.initials) {
      const initials = element("span", "avatar", { "aria-hidden": "true" }, option.initials)
      if (option.color) initials.style.backgroundColor = option.color
      button.append(initials)
    }
    const words = element("span", "words")
    words.append(element("span", "name", {}, option.title))
    if (option.subtitle) words.append(element("span", "subtitle", {}, option.subtitle))
    button.append(words)

    const item = document.createElement("li")
    item.append(button)
    return item
  }
}

function element(name, part, attributes = {}, text = "") {
  const node = document.createElement(name)
  node.className = `bridgekit-autocomplete__${part}`
  for (const [ key, value ] of Object.entries(attributes)) node.setAttribute(key, value)
  if (text) node.textContent = text
  return node
}
