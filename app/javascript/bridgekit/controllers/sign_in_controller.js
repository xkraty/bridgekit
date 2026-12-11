// The web half of the "sign-in" bridge component: a form whose button signs
// in with Apple or Google natively, then posts the id token to the server,
// which verifies it and signs the person in. Native halves:
// ios/Sources/Bridgekit/SignInComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/SignInComponent.kt.
// Rendered by Bridgekit::SignIn; contract in docs/components/sign-in.md.
//
// Web → native:
//   "sign-in"  { provider: "apple" | "google", nonce? }
// Native → web, the reply:
//   { status: "signed-in" | "cancelled" | "failed" | "unavailable",
//     provider?, idToken?, authorizationCode?, nonce?, email?, givenName?, familyName?, error? }
//
// On each reply: dispatches bridgekit--sign-in:result; on a sign-in, adds
// the token as hidden fields and submits the form, so Turbo follows the
// server's redirect as with any sign-in form.
//
// Browsers never load it (a BridgeComponent loads only where the app
// advertises "sign-in"), and bridgekit.css hides its form there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { providerAvailable, signInFields, signInReply } from "bridgekit/helpers/sign_in"

export default class extends BridgeComponent {
  static component = "sign-in"
  static values = { provider: String, nonce: String, scope: String }

  #signedIn = false

  connect() {
    super.connect()
    if (!providerAvailable(this.providerValue, navigator.userAgent)) this.element.hidden = true
  }

  signIn(event) {
    // The submit that carries the token goes through to Turbo.
    if (this.#signedIn) return
    event.preventDefault()
    const submitter = event.submitter
    this.send("sign-in", { provider: this.providerValue, nonce: this.nonceValue || undefined }, ({ data }) => {
      const reply = signInReply(data)
      this.dispatch("result", { detail: reply })
      if (reply.status === "signed-in") this.#submit(reply, submitter)
    })
  }

  #submit(reply, submitter) {
    this.element.querySelectorAll("[data-bridgekit-sign-in-field]").forEach(input => input.remove())
    for (const [ name, value ] of signInFields(reply, this.scopeValue)) {
      const input = document.createElement("input")
      Object.assign(input, { type: "hidden", name, value })
      input.dataset.bridgekitSignInField = ""
      this.element.append(input)
    }
    this.#signedIn = true
    try {
      this.element.requestSubmit(submitter?.form === this.element ? submitter : undefined)
    } finally {
      this.#signedIn = false
    }
  }
}
