// Registers bridgekit's Stimulus controllers and its Turbo confirm hook. In
// the app's app/javascript/controllers/index.js:
//
//   import { registerBridgekit } from "bridgekit"
//   registerBridgekit(application)
import ClickController from "bridgekit/controllers/click_controller"
import ContactPickerController from "bridgekit/controllers/contact_picker_controller"
import ContactsController from "bridgekit/controllers/contacts_controller"
import SegmentsController from "bridgekit/controllers/segments_controller"
import TitleMenuController from "bridgekit/controllers/title_menu_controller"
import { installConfirm } from "bridgekit/confirm"

export const controllers = {
  "bridgekit--click": ClickController,
  "bridgekit--contact-picker": ContactPickerController,
  "bridgekit--contacts": ContactsController,
  "bridgekit--segments": SegmentsController,
  "bridgekit--title-menu": TitleMenuController
}

// `confirm: false` leaves Turbo's confirm hook alone. `turbo:` is for an app
// that doesn't expose Turbo as window.Turbo (turbo-rails does).
export function registerBridgekit(application, { confirm = true, turbo } = {}) {
  for (const [identifier, controller] of Object.entries(controllers)) {
    application.register(identifier, controller)
  }
  if (confirm) installConfirm(turbo ? { turbo } : undefined)
}

export { installConfirm }
