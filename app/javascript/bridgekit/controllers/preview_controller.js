// The web half of the "preview" bridge component: a link to a file (a PDF,
// an image, a spreadsheet) that opens in the system's viewer, with its
// share button, rather than in the web view. Native halves:
// ios/Sources/Bridgekit/PreviewComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/PreviewComponent.kt.
// Put on a link by Bridgekit::Preview.data; contract in docs/components/preview.md.
//
// Web → native:
//   "open"  { url, filename? }  url absolute
// Native → web, the reply:
//   { status: "shown" | "failed" }
//
// While the file downloads the link has aria-busy="true", for CSS.
// Dispatches bridgekit--preview:result with { status }. Browsers never load
// it: there the link is a plain link.
import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "preview"
  static values = { filename: String }

  open(event) {
    const href = this.element.href || this.element.getAttribute("href")
    if (!href) return
    event.preventDefault()
    if (this.element.getAttribute("aria-busy") === "true") return
    this.element.setAttribute("aria-busy", "true")

    const url = new URL(href, window.location.href).href
    this.send("open", { url, filename: this.filenameValue || undefined }, ({ data }) => {
      this.element.removeAttribute("aria-busy")
      this.dispatch("result", { detail: { status: data?.status === "shown" ? "shown" : "failed" } })
    })
  }
}
