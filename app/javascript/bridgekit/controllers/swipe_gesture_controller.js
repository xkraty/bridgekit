// The web half of the "swipe-gesture" bridge component: tells the app a row
// that opens with a swipe to the right is on the page, so iOS 26's back
// swipe from anywhere on the screen doesn't take that swipe. Native half:
// ios/Sources/Bridgekit/SwipeGestureComponent.swift (Android's back gesture
// is the edge's only, so it has none). Bridgekit::Swipe adds it to a row with
// leading actions; contract in docs/components/swipe.md.
//
// Web → native:
//   "connect"    {}  sent when the row connects
//   "disconnect" {}  sent when it goes
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "swipe-gesture"

  connect() {
    super.connect()
    this.send("connect")
  }

  disconnect() {
    super.disconnect()
    this.send("disconnect")
  }
}
