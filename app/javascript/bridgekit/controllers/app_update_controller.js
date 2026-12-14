// The web half of the "app-update" bridge component: tells the page which
// version of the app it runs in, shows the element (an "Update the app"
// banner) when that version is older than the minimum, and opens the
// store. Native halves: ios/Sources/Bridgekit/AppUpdateComponent.swift
// and
// android/bridgekit/src/main/java/dev/bridgekit/AppUpdateComponent.kt. Rendered by Bridgekit::AppUpdate; contract in
// docs/components/app-update.md.
//
// Web → native:
//   "status"  {}            answered with { platform: "ios" | "android", version, build }
//   "update"  { appStoreId? }  opens the app's page in the store (Android: Play's in-app update)
//   "alert"   { title, message, update, later, required, appStoreId? }
//             a native alert with Update (which updates) and Later, answered
//             with { action: "update" | "later" | "postponed" }
//
// On the answer: sets version-value and outdated-value, unhides the element
// when outdated, and dispatches bridgekit--app-update:status with
// { platform, version, build, outdated }. With an alert value, an outdated
// app also asks natively, and bridgekit--app-update:alert fires with the
// answer. Browsers never load it, and the element stays hidden there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { alertPayload, appUpdateStatus } from "bridgekit/helpers/app"

export default class extends BridgeComponent {
  static component = "app-update"
  static values = { minimum: String, appStoreId: String, alert: String, version: String, outdated: Boolean }

  connect() {
    super.connect()
    this.send("status", {}, ({ data }) => {
      const status = appUpdateStatus(data, this.#minimum())
      this.versionValue = status.version
      this.outdatedValue = status.outdated
      this.element.hidden = !status.outdated
      this.dispatch("status", { detail: status })
      if (status.outdated) this.#alert()
    })
  }

  update(event) {
    event?.preventDefault()
    this.send("update", { appStoreId: this.appStoreIdValue || undefined })
  }

  #alert() {
    const payload = alertPayload(this.alertValue, this.appStoreIdValue)
    if (!payload) return

    this.send("alert", payload, ({ data }) => this.dispatch("alert", { detail: { action: data?.action } }))
  }

  // A JSON { ios, android } or a plain version.
  #minimum() {
    try {
      const parsed = JSON.parse(this.minimumValue)
      return typeof parsed === "object" && parsed ? parsed : this.minimumValue
    } catch {
      return this.minimumValue
    }
  }
}
