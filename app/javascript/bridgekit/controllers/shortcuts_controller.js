// The web half of the "shortcuts" bridge component: sets the app icon's
// quick actions (long press on the home screen) from the page, such as "New
// booking" or "Today", or clears them on sign-out. Native halves:
// ios/Sources/Bridgekit/ShortcutsComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ShortcutsComponent.kt.
// Rendered by Bridgekit::Shortcuts; contract in docs/components/shortcuts.md.
//
// Web → native:
//   "set"  { items: [{ title, url, subtitle?, icon? }] }  at most 4; [] clears
// No reply. Opening one is the app's to route (see the docs).
//
// Browsers never load it.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { shortcutItems } from "bridgekit/helpers/app"

export default class extends BridgeComponent {
  static component = "shortcuts"
  static values = { items: Array }

  connect() {
    super.connect()
    if (document.documentElement.hasAttribute("data-turbo-preview")) return
    this.send("set", { items: shortcutItems(this.itemsValue, window.location.href) })
  }
}
