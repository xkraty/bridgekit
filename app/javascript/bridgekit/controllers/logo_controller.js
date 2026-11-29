// The web half of the "logo" bridge component: an image in place of the
// screen's native title. Native halves: ios/Sources/Bridgekit/LogoComponent.swift
// and android/bridgekit/src/main/java/dev/bridgekit/LogoComponent.kt.
// Rendered by Bridgekit::Logo; contract in docs/components/logo.md.
//
// Web → native:
//   "connect"    { light, dark, label? }  absolute image URLs (dark is light
//                when the page gave none); sent on connect and on a cache restore
//   "disconnect" the native side puts the plain title back
// No reply.
//
// Not sent while the page has a title-menu or segments: those take the
// title, and win. Inert in browsers, where the element is hidden and empty.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { logoPayload, titleTaken } from "bridgekit/helpers/native"

export default class extends BridgeComponent {
  static component = "logo"
  static values = { light: String, dark: String, label: String }

  connect() {
    super.connect()
    if (titleTaken(document)) return
    const { lightValue: light, darkValue: dark, labelValue: label } = this
    this.send("connect", logoPayload({ light, dark, label }, document.baseURI))
  }

  disconnect() {
    super.disconnect()
    this.send("disconnect")
  }
}
