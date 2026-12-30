// The web half of the "swipe-gesture" bridge component: tells the app a row
// that opens with a swipe to the right is on the page, so iOS 26's back
// swipe from anywhere on the screen doesn't take that swipe. Native half:
// ios/Sources/Bridgekit/SwipeGestureComponent.swift (Android's back gesture
// is the edge's only, so it has none). Bridgekit::Swipe adds it to a row with
// leading actions, and Segments with swipe: to itself, off on its first
// segment; contract in docs/components/swipe.md.
//
// Web → native:
//   "connect"    {}  sent when the row connects, or off goes
//   "disconnect" {}  sent when it goes, or off comes
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "swipe-gesture"

  static values = { off: Boolean }

  connect() {
    super.connect()
    this.connected = true
    this.offValueChanged()
  }

  disconnect() {
    super.disconnect()
    this.connected = false
    this.#hold(false)
  }

  // Stimulus also calls this before connect.
  offValueChanged() {
    if (this.connected) this.#hold(!this.offValue)
  }

  #holding = false

  // Native counts connects against disconnects, so each goes once.
  #hold(holding) {
    if (holding === this.#holding) return

    this.#holding = holding
    this.send(holding ? "connect" : "disconnect")
  }
}
