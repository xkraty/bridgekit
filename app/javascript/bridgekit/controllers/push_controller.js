// The web half of the "push" bridge component: asks for permission to send
// push notifications, gets this install's device token and POSTs it to the
// server with the page's session. Native halves:
// ios/Sources/Bridgekit/PushComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/PushComponent.kt.
// Rendered by Bridgekit::Push; contract in docs/components/push.md.
//
// Web → native, each answered with a reply:
//   "register"  {}  asks for permission if never asked, then registers
//   "status"    {}  never prompts; registers only if already allowed
//   "badge"     { count }  the app icon's badge (badge-value), no reply
// Native → web, the reply:
//   { authorization: "granted" | "denied" | "undetermined", platform, device, token? }
//
// On each reply: sets authorization-value (for CSS), dispatches
// bridgekit--push:status, and bridgekit--push:token when there is a token;
// then, unless that was cancelled, POSTs the token to url-value (or, with
// no token, the authorization to authorization-url-value) and dispatches
// bridgekit--push:sent or bridgekit--push:failed.
//
// Browsers never load it (a BridgeComponent loads only where the app
// advertises "push"), and bridgekit.css hides its element there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { pushReply, pushRequest } from "bridgekit/helpers/push"

export default class extends BridgeComponent {
  static component = "push"
  static values = {
    url: String,
    authorizationUrl: String,
    param: { type: String, default: "notification_token" },
    ask: { type: Boolean, default: true },
    authorization: String,
    badge: Number
  }

  connect() {
    super.connect()
    // The cache preview shown before the real page would send it twice.
    if (document.documentElement.hasAttribute("data-turbo-preview")) return
    this.send(this.askValue ? "register" : "status", {}, reply => this.#apply(reply))
    if (this.hasBadgeValue) this.send("badge", { count: Math.max(0, Math.round(this.badgeValue)) })
  }

  // A "Turn on notifications" button (Bridgekit::Push.ask_data).
  ask(event) {
    event?.preventDefault()
    this.send("register", {}, reply => this.#apply(reply))
  }

  #apply({ data }) {
    const reply = pushReply(data)
    this.authorizationValue = reply.authorization
    this.dispatch("status", { detail: { authorization: reply.authorization, platform: reply.platform, device: reply.device } })
    if (reply.token) {
      const event = this.dispatch("token", { detail: reply, cancelable: true })
      if (event.defaultPrevented) return
    }
    const request = pushRequest(reply, { url: this.urlValue, authorizationUrl: this.authorizationUrlValue, param: this.paramValue })
    if (request) this.#post(request)
  }

  async #post({ url, body }) {
    try {
      const response = await fetch(url, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content || ""
        },
        body: JSON.stringify(body)
      })
      // A redirect to a sign-in page comes back as a 200 after fetch follows
      // it, so a redirected answer doesn't count as sent.
      if (response.ok && !response.redirected) this.dispatch("sent", { detail: { response } })
      else this.dispatch("failed", { detail: { response } })
    } catch (error) {
      this.dispatch("failed", { detail: { error } })
    }
  }
}
