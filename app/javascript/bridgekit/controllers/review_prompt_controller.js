// Copied from joemasilotti/bridge-components (MIT, Copyright (c) 2025 Joseph Masilotti),
// web/controllers/review_prompt_controller.js at 444ca73. See THIRD_PARTY_NOTICES.md.

import { BridgeComponent } from "@hotwired/hotwire-native-bridge"

export default class extends BridgeComponent {
  static component = "review-prompt"

  prompt(event) {
    event.stopImmediatePropagation()
    event.preventDefault()
    this.#promptForReview()
  }

  #promptForReview() {
    this.send("prompt")
  }
}
