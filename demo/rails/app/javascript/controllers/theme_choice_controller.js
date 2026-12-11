import { Controller } from "@hotwired/stimulus"

// Sets bridgekit--theme's value on the element beside it: the theme
// controller sends the change to the app.
export default class extends Controller {
  static targets = ["theme"]

  choose({ params: { theme } }) {
    this.themeTarget.setAttribute("data-bridgekit--theme-theme-value", theme)
  }
}
