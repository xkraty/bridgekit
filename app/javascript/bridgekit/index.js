// Registers bridgekit's Stimulus controllers. In the app's
// app/javascript/controllers/index.js:
//
//   import { registerBridgekit } from "bridgekit"
//   registerBridgekit(application)
import ClickController from "bridgekit/controllers/click_controller"
import SegmentsController from "bridgekit/controllers/segments_controller"
import TitleMenuController from "bridgekit/controllers/title_menu_controller"

export const controllers = {
  "bridgekit--click": ClickController,
  "bridgekit--segments": SegmentsController,
  "bridgekit--title-menu": TitleMenuController
}

export function registerBridgekit(application) {
  for (const [identifier, controller] of Object.entries(controllers)) {
    application.register(identifier, controller)
  }
}
