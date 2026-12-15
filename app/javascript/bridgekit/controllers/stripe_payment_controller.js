// The web half of the "stripe-payment" bridge component: a pay button that
// opens Stripe's native payment sheet. Native halves:
// ios/Sources/BridgekitStripe/StripePaymentComponent.swift and
// android/bridgekit-stripe/src/main/java/dev/bridgekit/stripe/StripePaymentComponent.kt.
// Rendered by Bridgekit::StripePayment; contract in docs/components/stripe-payment.md.
//
// On submit: POSTs the form to its action asking for JSON (the server
// creates the intent and answers with the sheet's configuration, or
// { redirect }), then
// Web → native:
//   "pay"  { publishableKey, paymentIntent | setupIntent, customer?, … }
// Native → web, the reply:
//   { status: "completed" | "canceled" | "failed" | "unavailable", error? }
//
// Each outcome dispatches bridgekit--stripe-payment:result { status, error? };
// on "completed", unless that is cancelled, the page visits success-url
// (or reloads).
//
// Browsers never load it (a BridgeComponent loads only where the app
// advertises "stripe-payment"): there the form is hidden, or with
// fallback: posts as an ordinary form.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { nextVisit, paymentReply, paymentSheet, redirectOf, requestJSON } from "bridgekit/helpers/stripe"

export default class extends BridgeComponent {
  static component = "stripe-payment"
  static values = { successUrl: String }

  #busy = false

  async pay(event) {
    event.preventDefault()
    if (this.#busy) return
    // Read before the buttons are disabled: a disabled submitter isn't sent.
    const body = new FormData(this.element, event.submitter)
    this.#setBusy(true)

    let data
    try {
      data = await requestJSON(this.element.action, body, { token: csrfToken() })
    } catch (error) {
      return this.#finish({ status: "failed", error: error.message })
    }
    const redirect = redirectOf(data)
    if (redirect) return this.#finish({ status: "redirected" }, redirect)

    const sheet = paymentSheet(data)
    if (sheet.error) return this.#finish({ status: "failed", error: sheet.error })
    this.send("pay", sheet, ({ data }) => this.#finish(paymentReply(data)))
  }

  disconnect() {
    this.#setBusy(false)
    super.disconnect()
  }

  #finish(reply, redirect = null) {
    this.#setBusy(false)
    const result = this.dispatch("result", { detail: reply, cancelable: true })
    if (result.defaultPrevented) return
    if (reply.status === "failed") {
      // The page didn't handle it: say so, rather than a button that does nothing.
      console.warn("bridgekit stripe-payment:", reply.error)
      window.alert(reply.error || "Something went wrong. Please try again.")
    }
    const url = redirect || nextVisit(reply, this.successUrlValue, window.location.href, "completed")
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
