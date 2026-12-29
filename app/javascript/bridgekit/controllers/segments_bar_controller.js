// The web half of the "segments-bar" bridge component: up to five segments
// in a bar under the title, which stays. Native halves:
// ios/Sources/Bridgekit/SegmentsBarComponent.swift and
// android/bridgekit/src/main/java/dev/bridgekit/SegmentsBarComponent.kt.
// Rendered by Bridgekit::SegmentsBar; contract in docs/components/segments-bar.md.
//
// The messages are segments' own (segments_controller.js), under another
// component name: an app build without it keeps the web version.
import SegmentsController from "bridgekit/controllers/segments_controller"

export default class extends SegmentsController {
  static component = "segments-bar"
  static limit = 5
}
