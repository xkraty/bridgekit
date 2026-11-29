// The web half of the "review" bridge component: asks the OS for its rating
// prompt, which the OS may or may not show. Native halves:
// ios/Sources/Bridgekit/ReviewComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ReviewComponent.kt.
// Rendered by Bridgekit::Review (or Bridgekit::Review.data on an element of
// the app's); contract in docs/components/review.md.
//
// Web → native:
//   "request"  {}
// No reply: neither OS says whether it showed anything.
//
// on-connect-value asks once when the element appears (not from Turbo's
// cache); the `request` action asks on a tap. The native side asks at most
// once per app launch.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { once } from "bridgekit/helpers/once"

export default class extends BridgeComponent {
  static component = "review"
  static values = { onConnect: Boolean }

  connect() {
    super.connect()
    if (this.onConnectValue && once(this.element, "review")) this.request()
  }

  request() {
    this.send("request", {})
  }
}
