// The web half of the "tabs" bridge component: the app's tab bar, or none.
// Native halves: ios/Sources/Bridgekit/TabsComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/TabsComponent.kt. Rendered
// by Bridgekit::Tabs; contract in docs/components/tabs.md.
//
// Web → native:
//   "set"  { name, url, tabs: [{ title, url, iosIcon, androidIcon }] }  on
//          connect, on a cache restore and when the menu changes. No tabs:
//          no tab bar. `url` is the page's own.
// No reply. The menu is the app's, not the page's: leaving the page keeps
// it. Inert in browsers, where the element is hidden.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { tabsPayload } from "bridgekit/helpers/tabs"

export default class extends BridgeComponent {
  static component = "tabs"
  static values = { menu: Object }

  #connected = false

  connect() {
    super.connect()
    this.#connected = true
    this.#send()
  }

  disconnect() {
    this.#connected = false
    super.disconnect()
  }

  // A Turbo morph that changes the menu; connect sends the first one.
  menuValueChanged() {
    if (this.#connected) this.#send()
  }

  #send() {
    this.send("set", tabsPayload(this.menuValue, window.location.href))
  }
}
