// The web half of "stripe-link": stripe-onboarding's link mode. A button that
// opens a Stripe-hosted page (an Account Link) in the app's secure browser
// sheet, with no Stripe SDK in the app. Native halves:
// ios/Sources/Bridgekit/StripeLinkComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/StripeLinkComponent.kt.
// Rendered by Bridgekit::StripeOnboarding with link: true; contract in
// docs/components/stripe-onboarding.md.
//
// On submit: POSTs the form to its action asking for JSON (the server
// creates an Account Link and answers with Bridgekit::StripeOnboarding.link,
// or { redirect }), then
// Web → native:
//   "open" { url, callbackScheme }
// Native → web, the reply:
//   { status: "returned" | "closed" | "failed" | "unavailable", error? }
//
// The end dispatches bridgekit--stripe-link:result { status, error? }; on
// "returned" or "closed", unless that is cancelled, the page visits
// return-url (or reloads), where the server reads the account's state.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { linkReply, onboardingLink, redirectOf, requestJSON } from "bridgekit/helpers/stripe"

export default class extends BridgeComponent {
  static component = "stripe-link"
  static values = { returnUrl: String }

  #busy = false

  async open(event) {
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

    const link = onboardingLink(data)
    if (link.error) return this.#finish({ status: "failed", error: link.error })
    this.send("open", link, ({ data }) => this.#finish(linkReply(data)))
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
      console.warn("bridgekit stripe-link:", reply.error)
      window.alert(reply.error || "Something went wrong. Please try again.")
    }
    const back = reply.status === "returned" || reply.status === "closed"
    const url = redirect || (back ? this.returnUrlValue || window.location.href : null)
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
