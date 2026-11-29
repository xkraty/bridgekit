// Clicks another element: the web fallback of an item given `click:`. A plain
// Stimulus controller (not a bridge one), so it works in browsers too; in the
// apps the native control clicks the item, and this forwards the click.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { selector: String }

  click(event) {
    event.preventDefault()
    document.querySelector(this.selectorValue)?.click()
  }
}
