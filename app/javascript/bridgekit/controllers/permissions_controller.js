// The web half of the "permissions" bridge component: what the person
// allowed the app (notifications, contacts, camera, location), for a
// settings screen, and the way to the app's page in Settings. Native halves:
// ios/Sources/Bridgekit/PermissionsComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/PermissionsComponent.kt.
// Rendered by Bridgekit::Permissions; contract in docs/components/permissions.md.
//
// Web → native:
//   "connect"     {}  answered now and each time the app is active again
//   "settings"    {}  opens the app's page in Settings
//   "disconnect"  {}
// Native → web, the reply to "connect":
//   { notifications, contacts, camera, location }, each
//   "granted" | "limited" | "denied" | "undetermined"
//
// Each answer sets <name>-value on the element (for CSS) and dispatches
// bridgekit--permissions:status with the four statuses.
//
// Browsers never load it (a BridgeComponent loads only where the app
// advertises "permissions"), and bridgekit.css hides its element there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { permissionsReply } from "bridgekit/helpers/push"

export default class extends BridgeComponent {
  static component = "permissions"
  static values = { notifications: String, contacts: String, camera: String, location: String }

  connect() {
    super.connect()
    this.send("connect", {}, ({ data }) => {
      const status = permissionsReply(data)
      Object.entries(status).forEach(([name, value]) => { this[`${name}Value`] = value })
      this.dispatch("status", { detail: status })
    })
  }

  disconnect() {
    this.send("disconnect", {})
    super.disconnect()
  }

  // A button inside the element (Bridgekit::Permissions.settings_data).
  settings(event) {
    event?.preventDefault()
    this.send("settings", {})
  }
}
