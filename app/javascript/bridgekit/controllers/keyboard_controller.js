// The web half of the "keyboard" bridge component: turns off iOS's input
// accessory toolbar (↑ ↓ Done) while this page shows. Native halves:
// ios/Sources/Bridgekit/KeyboardComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/KeyboardComponent.kt (a
// no-op: Android has no such toolbar). Rendered by Bridgekit::Keyboard;
// contract in docs/components/keyboard.md.
//
// Web → native:
//   "connect"    { toolbar: false }  sent on connect and on a cache restore
//   "disconnect" the toolbar comes back
// No reply.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "keyboard"
  static values = { toolbar: { type: Boolean, default: true } }

  connect() {
    super.connect()
    this.send("connect", { toolbar: this.toolbarValue })
  }

  disconnect() {
    super.disconnect()
    this.send("disconnect")
  }
}
