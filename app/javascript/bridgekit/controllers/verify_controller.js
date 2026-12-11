// The web half of the "verify" bridge component: asks for Face ID, Touch ID
// or the phone's passcode before a click or a form submit goes ahead, such
// as deleting an account or showing a card number. Native halves:
// ios/Sources/Bridgekit/VerifyComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/VerifyComponent.kt.
// Put on an element by Bridgekit::Verify.data; contract in
// docs/components/verify.md.
//
// Web → native:
//   "verify"  { reason }
// Native → web, the reply:
//   { status: "verified" | "cancelled" | "failed" | "unavailable" }
//
// The click (or submit) is held; when verified it is replayed, so the link,
// button or form does what it always does. With no passcode on the phone
// ("unavailable") it goes ahead too, unless strict-value. Dispatches
// bridgekit--verify:result with { status }.
//
// It is a convenience, not a security boundary: the server must check what
// it would check anyway. Browsers never load it, so there the action just
// happens.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { verifyProceeds, verifyStatus } from "bridgekit/helpers/verify"

export default class extends BridgeComponent {
  static component = "verify"
  static values = { reason: String, strict: Boolean }

  #passing = false
  #pending = false

  click(event) {
    this.#hold(event, () => this.element.click())
  }

  submit(event) {
    const submitter = event.submitter
    this.#hold(event, () => this.element.requestSubmit(submitter?.form === this.element ? submitter : undefined))
  }

  #hold(event, replay) {
    if (this.#passing) return
    event.preventDefault()
    event.stopImmediatePropagation()
    if (this.#pending) return
    this.#pending = true

    this.send("verify", { reason: this.reasonValue }, ({ data }) => {
      this.#pending = false
      const status = verifyStatus(data)
      this.dispatch("result", { detail: { status } })
      if (!verifyProceeds(status, { strict: this.strictValue })) return

      this.#passing = true
      try { replay() } finally { this.#passing = false }
    })
  }
}
