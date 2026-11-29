// The web half of the "toast" bridge component: a short message as a native
// toast. Native halves: ios/Sources/Bridgekit/ToastComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ToastComponent.kt.
// Rendered by Bridgekit::Toast; contract in docs/components/toast.md.
//
// Web → native:
//   "show"  { message, style: "default" | "error", duration }  (seconds, 1–10)
// No reply.
//
// Shows once per element, when it connects: a toast in the layout for each
// flash, or one a Turbo Stream appends. Not again from Turbo's cache. In
// browsers this never loads and the element is the page's own flash;
// bridgekit.css hides it in a shell that registered "toast".
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { once } from "bridgekit/helpers/once"
import { toastPayload } from "bridgekit/helpers/native"

export default class extends BridgeComponent {
  static component = "toast"
  static values = { message: String, style: String, duration: Number }

  connect() {
    super.connect()
    if (once(this.element, "toast")) this.show()
  }

  show(event) {
    event?.preventDefault()
    const { messageValue: message, styleValue: style, durationValue: duration } = this
    const payload = toastPayload({ message, style, duration }, this.element.textContent)
    if (payload.message) this.send("show", payload)
  }
}
