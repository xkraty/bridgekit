// The web half of the "subtitle" bridge component: a line under the
// screen's native title. Native halves: ios/Sources/Bridgekit/SubtitleComponent.swift
// (iOS 26+) and android/bridgekit/src/main/java/dev/bridgekit/SubtitleComponent.kt.
// Rendered by Bridgekit::Subtitle; contract in docs/components/subtitle.md.
//
// Web → native:
//   "connect"    { subtitle }  on connect, on a cache restore and when the text changes
//   "disconnect" the subtitle goes
// No reply. Inert in browsers, where the element is hidden.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "subtitle"
  static values = { text: String }

  #connected = false

  connect() {
    super.connect()
    this.#connected = true
    this.#send()
  }

  disconnect() {
    this.#connected = false
    super.disconnect()
    this.send("disconnect")
  }

  // A Turbo morph that changes the text; connect sends the first one.
  textValueChanged() {
    if (this.#connected) this.#send()
  }

  #send() {
    const subtitle = this.textValue.trim()
    if (subtitle) this.send("connect", { subtitle })
    else this.send("disconnect")
  }
}
