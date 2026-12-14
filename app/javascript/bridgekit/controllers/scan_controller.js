// The web half of the "scan" bridge component: a button that opens the
// camera to read a QR code or a barcode, then fills a field, submits the
// form or visits the URL the code holds. Native halves:
// ios/Sources/Bridgekit/ScanComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/ScanComponent.kt.
// Rendered by Bridgekit::Scan; contract in docs/components/scan.md.
//
// Web → native:
//   "scan"  { formats: ["qr", "ean13", …], viewfinder? }  no formats: every format;
//           viewfinder: false (no frame) or { aspect, width, radius, color, dim, hint }
// Native → web, the reply:
//   { status: "scanned" | "cancelled" | "denied" | "unavailable", value?, format? }
//
// On each reply: dispatches bridgekit--scan:result with the reply; on a scan
// also bridgekit--scan:scanned (cancelable), then fills field-value, submits
// the form (submit-value) or visits the code's URL (visit-value).
//
// Browsers never load it (a BridgeComponent loads only where the app
// advertises "scan"), and bridgekit.css hides its element there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { fillFields } from "bridgekit/helpers/contacts"
import { scanReply, scanRequest, visitableURL } from "bridgekit/helpers/scan"

export default class extends BridgeComponent {
  static component = "scan"
  static values = { field: String, formats: Array, submit: Boolean, visit: Boolean, viewfinder: String }

  scan(event) {
    event?.preventDefault()
    this.send("scan", scanRequest(this.formatsValue, this.viewfinderValue), ({ data }) => this.#apply(scanReply(data)))
  }

  #apply(reply) {
    this.dispatch("result", { detail: reply })
    if (reply.status !== "scanned") return
    if (this.dispatch("scanned", { detail: reply, cancelable: true }).defaultPrevented) return

    const form = this.element.closest("form")
    if (this.fieldValue) fillFields({ value: this.fieldValue }, reply, { scope: form, root: document })

    const url = this.visitValue && visitableURL(reply.value, window.location.origin)
    if (url) {
      window.Turbo ? window.Turbo.visit(url) : window.location.assign(url)
    } else if (this.submitValue && form) {
      form.requestSubmit()
    }
  }
}
