// The web half of the "haptic" bridge component: plays a haptic. Native
// halves: ios/Sources/Bridgekit/HapticComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/HapticComponent.kt.
// Rendered by Bridgekit::Haptic (or Bridgekit::Haptic.data on an element of
// the app's); contract in docs/components/haptic.md.
//
// Web → native:
//   "play"  { type: "success" | "warning" | "error" | "selection" | "light" | "medium" | "heavy" }
// No reply.
//
// The `play` action plays the element's type, or the action's
// data-bridgekit--haptic-type-param. on-connect-value plays it once when the
// element appears. Browsers never load this controller: nothing happens.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { once } from "bridgekit/helpers/once"
import { hapticType } from "bridgekit/helpers/native"

export default class extends BridgeComponent {
  static component = "haptic"
  static values = { type: { type: String, default: "success" }, onConnect: Boolean }

  connect() {
    super.connect()
    if (this.onConnectValue && once(this.element, "haptic")) this.play()
  }

  play(event) {
    this.send("play", { type: hapticType(event?.params?.type || this.typeValue) })
  }
}
