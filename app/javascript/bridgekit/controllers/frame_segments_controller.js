// What the next screen's segments would have done, for Bridgekit::Segments
// given frame:. Its items load only a Turbo Frame, so no new page renders
// them: this selects the tapped item (data-bridge-selected resends the native
// control) and replaces the URL with its href, so a refresh or a return to the
// screen shows the same segment.
//
// A plain Stimulus controller (not a bridge one), so the web fallback works in
// browsers too; in the apps the native control clicks the item.
import { Controller } from "@hotwired/stimulus"
import { selectItem } from "bridgekit/helpers/items"

export default class extends Controller {
  select(event) {
    const item = event.currentTarget
    const frame = document.getElementById(item.dataset.turboFrame)
    if (event.defaultPrevented || !item.href || frame?.localName !== "turbo-frame") return

    // Loading the frame here rather than leaving the link to Turbo keeps the
    // selection, the URL and the frame's request in one place.
    event.preventDefault()
    selectItem([ ...this.element.querySelectorAll("[data-turbo-frame][href]") ], item)
    history.replaceState(history.state, "", item.href)
    frame.src = item.href
  }
}
