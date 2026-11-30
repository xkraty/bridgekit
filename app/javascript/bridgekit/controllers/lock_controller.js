// The web half of the "lock" bridge component: the switch for locking the
// app behind Face ID, Touch ID, a fingerprint or the passcode. The lock itself
// is native and per phone. Native halves: ios/Sources/Bridgekit/LockComponent.swift
// and android/bridgekit/src/main/java/dev/bridgekit/LockComponent.kt.
// Rendered by Bridgekit::Lock (and Bridgekit::Lock.disable_data on the
// sign-out form); contract in docs/components/lock.md.
//
// Web → native, each answered with a reply:
//   "connect"  { title?, button?, after? }  refreshes the stored strings while on
//   "enable"   { title, button, after }     asks for Face ID first
//   "disable"  {}
// Native → web, the reply to each:
//   { available, kind, enabled, after }
//
// The reply sets kind-value, enabled-value and available-value (for CSS),
// checks or unchecks every toggle target (disabled where the phone can't
// lock), and dispatches bridgekit--lock:status { available, kind, enabled }.
//
// Browsers never load it (a BridgeComponent loads only where the app
// advertises "lock"), and bridgekit.css hides Bridgekit::Lock's element there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { lockPayload, lockReply } from "bridgekit/helpers/lock"

export default class extends BridgeComponent {
  static component = "lock"
  static targets = ["toggle"]
  static values = {
    title: String,
    button: String,
    after: { type: Number, default: 60 },
    status: { type: Boolean, default: true },
    available: Boolean,
    enabled: Boolean,
    kind: String
  }

  connect() {
    super.connect()
    // The sign-out button's element (disable_data) has nothing to show.
    if (this.statusValue) this.send("connect", this.#payload, reply => this.#apply(reply))
  }

  toggleTargetConnected(toggle) {
    toggle.checked = this.enabledValue
    toggle.disabled = !this.availableValue
  }

  // A toggle's change: on or off as it now reads.
  toggle(event) {
    if (event.target.checked) this.enable()
    else this.disable()
  }

  enable() {
    this.send("enable", this.#payload, reply => this.#apply(reply))
  }

  // From a toggle, or from the sign-out form's turbo:submit-end, where only
  // a successful sign-out turns it off.
  disable(event) {
    if (event?.type === "turbo:submit-end" && !event.detail?.success) return
    this.send("disable", {}, reply => this.#apply(reply))
  }

  get #payload() {
    return lockPayload({ title: this.titleValue, button: this.buttonValue, after: this.afterValue })
  }

  #apply({ data }) {
    const status = lockReply(data)
    this.availableValue = status.available
    this.enabledValue = status.enabled
    this.kindValue = status.kind
    this.toggleTargets.forEach(toggle => this.toggleTargetConnected(toggle))
    this.dispatch("status", { detail: status })
  }
}
