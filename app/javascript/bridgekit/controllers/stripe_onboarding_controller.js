// The web half of the "stripe-onboarding" bridge component: a button that
// opens Stripe Connect's account onboarding natively. Native halves:
// ios/Sources/BridgekitStripe/StripeOnboardingComponent.swift and
// android/bridgekit-stripe/src/main/java/dev/bridgekit/stripe/StripeOnboardingComponent.kt.
// Rendered by Bridgekit::StripeOnboarding; contract in docs/components/stripe-onboarding.md.
//
// On submit: POSTs the form to its action asking for JSON (the server
// creates an Account Session and answers with its client secret and the
// onboarding's options, or { redirect }), then
// Web → native:
//   "present" { publishableKey, clientSecret, title?, collect?, appearance?, … }
//   "secret"  { clientSecret }  a fresh session, when native asked for one
// Native → web, replies to "present":
//   { status: "needs-secret" }  Stripe wants a new session: the form is
//                               posted again and its clientSecret sent back
//   { status: "exited" | "failed" | "unavailable", error? }  the end
//
// The end dispatches bridgekit--stripe-onboarding:result { status, error? };
// on "exited", unless that is cancelled, the page visits return-url (or
// reloads), where the server reads the account's state.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { nextVisit, onboardingReply, onboardingSession, redirectOf, requestJSON } from "bridgekit/helpers/stripe"

export default class extends BridgeComponent {
  static component = "stripe-onboarding"
  static values = { returnUrl: String }

  #busy = false
  #body = null

  async open(event) {
    event.preventDefault()
    if (this.#busy) return
    // Read before the buttons are disabled: a disabled submitter isn't sent.
    this.#body = new FormData(this.element, event.submitter)
    this.#setBusy(true)

    let data
    try {
      data = await this.#request()
    } catch (error) {
      return this.#finish({ status: "failed", error: error.message })
    }
    const redirect = redirectOf(data)
    if (redirect) return this.#finish({ status: "redirected" }, redirect)

    const session = onboardingSession(data)
    if (session.error) return this.#finish({ status: "failed", error: session.error })
    this.send("present", session, ({ data }) => {
      const reply = onboardingReply(data)
      if (reply.status === "needs-secret") this.#refresh()
      else this.#finish(reply)
    })
  }

  disconnect() {
    this.#setBusy(false)
    super.disconnect()
  }

  // A new Account Session for the onboarding already open. null tells
  // native there is none, and it shows Stripe's error.
  async #refresh() {
    let clientSecret = null
    try {
      clientSecret = onboardingSession(await this.#request()).clientSecret ?? null
    } catch (error) {
      console.warn("bridgekit stripe-onboarding:", error.message)
    }
    this.send("secret", { clientSecret })
  }

  #request() {
    return requestJSON(this.element.action, this.#body, { token: csrfToken() })
  }

  #finish(reply, redirect = null) {
    this.#setBusy(false)
    const result = this.dispatch("result", { detail: reply, cancelable: true })
    if (result.defaultPrevented) return
    if (reply.status === "failed") {
      // The page didn't handle it: say so, rather than a button that does nothing.
      console.warn("bridgekit stripe-onboarding:", reply.error)
      window.alert(reply.error || "Something went wrong. Please try again.")
    }
    const url = redirect || nextVisit(reply, this.returnUrlValue, window.location.href, "exited")
    if (url) visit(url, url === window.location.href)
  }

  #setBusy(busy) {
    this.#busy = busy
    this.element.toggleAttribute("aria-busy", busy)
    for (const button of this.element.querySelectorAll("button[type=submit], input[type=submit]")) {
      if (busy) {
        button.dataset.bridgekitWasDisabled = button.disabled
        button.disabled = true
      } else if ("bridgekitWasDisabled" in button.dataset) {
        button.disabled = button.dataset.bridgekitWasDisabled === "true"
        delete button.dataset.bridgekitWasDisabled
      }
    }
  }
}

function csrfToken() {
  return document.querySelector('meta[name="csrf-token"]')?.content
}

function visit(url, reload) {
  if (window.Turbo?.visit) window.Turbo.visit(url, reload ? { action: "replace" } : {})
  else window.location.assign(url)
}
