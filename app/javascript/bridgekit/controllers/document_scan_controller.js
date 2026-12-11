// The web half of the "document-scan" bridge component: a button that opens
// the system's document scanner (edges found, perspective fixed) and puts
// the pages into a file input as one PDF, or as JPEGs. Native halves:
// ios/Sources/Bridgekit/DocumentScanComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/DocumentScanComponent.kt.
// Rendered by Bridgekit::DocumentScan; contract in docs/components/document-scan.md.
//
// Web → native:
//   "scan"  { format: "pdf" | "jpeg", filename }
// Native → web, the reply:
//   { status: "scanned" | "cancelled" | "denied" | "unavailable",
//     files?: [{ name, type, data }], pages? }  data in base64
//
// On a scan: the files go into input-value's <input type="file"> (all of
// them if it is multiple, else the first) with bubbling input and change
// events, and bridgekit--document-scan:scanned carries { files: [File],
// pages }. Every reply dispatches bridgekit--document-scan:result with its
// status. Browsers never load it, and bridgekit.css hides the button there.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"
import { base64Bytes, documentScanReply, documentScanRequest } from "bridgekit/helpers/document_scan"

export default class extends BridgeComponent {
  static component = "document-scan"
  static values = { input: String, format: String, filename: String }

  scan(event) {
    event?.preventDefault()
    const request = documentScanRequest({ format: this.formatValue, filename: this.filenameValue })
    this.send("scan", request, ({ data }) => this.#apply(documentScanReply(data)))
  }

  #apply(reply) {
    this.dispatch("result", { detail: { status: reply.status } })
    if (reply.status !== "scanned") return

    const files = reply.files.map(file => new File([ base64Bytes(file.data) ], file.name, { type: file.type }))
    const input = this.#input()
    if (input) {
      const transfer = new DataTransfer()
      for (const file of input.multiple ? files : files.slice(0, 1)) transfer.items.add(file)
      input.files = transfer.files
      for (const type of [ "input", "change" ]) input.dispatchEvent(new Event(type, { bubbles: true }))
    }
    this.dispatch("scanned", { detail: { files, pages: reply.pages } })
  }

  #input() {
    if (!this.inputValue) return null
    return this.element.closest("form")?.querySelector(this.inputValue) ?? document.querySelector(this.inputValue)
  }
}
