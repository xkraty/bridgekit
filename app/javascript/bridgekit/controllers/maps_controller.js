// The web half of the "maps" bridge component: a link to a place that opens
// in the person's maps app (Apple Maps, Google Maps or Waze), with a choice
// when several are installed. Native halves:
// ios/Sources/Bridgekit/MapsComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/MapsComponent.kt.
// Rendered by Bridgekit::MapsLink; contract in docs/components/maps.md.
//
// Web → native:
//   "open"  { address?, latitude?, longitude?, name?, directions? }
// No reply.
//
// Browsers never load it: there the link opens Google Maps on the web.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "maps"
  static values = { place: Object }

  open(event) {
    event.preventDefault()
    const { x, y, width, height } = this.element.getBoundingClientRect()
    this.send("open", { ...this.placeValue, rect: { x, y, width, height } })
  }
}
