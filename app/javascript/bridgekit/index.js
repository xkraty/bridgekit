// Registers bridgekit's Stimulus controllers and its Turbo confirm hook. In
// the app's app/javascript/controllers/index.js:
//
//   import { registerBridgekit } from "bridgekit"
//   registerBridgekit(application)
import AddContactController from "bridgekit/controllers/add_contact_controller"
import AppUpdateController from "bridgekit/controllers/app_update_controller"
import AutocompleteController from "bridgekit/controllers/autocomplete_controller"
import AutocompleteWebController from "bridgekit/controllers/autocomplete_web_controller"
import CalendarEventController from "bridgekit/controllers/calendar_event_controller"
import ClickController from "bridgekit/controllers/click_controller"
import FrameSegmentsController from "bridgekit/controllers/frame_segments_controller"
import ContactPickerController from "bridgekit/controllers/contact_picker_controller"
import ContactsController from "bridgekit/controllers/contacts_controller"
import DatePickerController from "bridgekit/controllers/date_picker_controller"
import DocumentScanController from "bridgekit/controllers/document_scan_controller"
import FabController from "bridgekit/controllers/fab_controller"
import HapticController from "bridgekit/controllers/haptic_controller"
import KeyboardController from "bridgekit/controllers/keyboard_controller"
import LocationController from "bridgekit/controllers/location_controller"
import LockController from "bridgekit/controllers/lock_controller"
import LogoController from "bridgekit/controllers/logo_controller"
import MapsController from "bridgekit/controllers/maps_controller"
import MenuController from "bridgekit/controllers/menu_controller"
import NavButtonController from "bridgekit/controllers/nav_button_controller"
import OverscrollController from "bridgekit/controllers/overscroll_controller"
import PagerController from "bridgekit/controllers/pager_controller"
import PagerWebController from "bridgekit/controllers/pager_web_controller"
import PermissionsController from "bridgekit/controllers/permissions_controller"
import PreviewController from "bridgekit/controllers/preview_controller"
import PushController from "bridgekit/controllers/push_controller"
import ReviewController from "bridgekit/controllers/review_controller"
import SaveContactController from "bridgekit/controllers/save_contact_controller"
import ScanController from "bridgekit/controllers/scan_controller"
import SearchController from "bridgekit/controllers/search_controller"
import SectionIndexController from "bridgekit/controllers/section_index_controller"
import SectionIndexWebController from "bridgekit/controllers/section_index_web_controller"
import SwipeController from "bridgekit/controllers/swipe_controller"
import SwipeGestureController from "bridgekit/controllers/swipe_gesture_controller"
import SegmentsBarController from "bridgekit/controllers/segments_bar_controller"
import SegmentsController from "bridgekit/controllers/segments_controller"
import SegmentsSwipeController from "bridgekit/controllers/segments_swipe_controller"
import ShareController from "bridgekit/controllers/share_controller"
import ShortcutsController from "bridgekit/controllers/shortcuts_controller"
import SignInController from "bridgekit/controllers/sign_in_controller"
import StripeLinkController from "bridgekit/controllers/stripe_link_controller"
import StripeOnboardingController from "bridgekit/controllers/stripe_onboarding_controller"
import StripePaymentController from "bridgekit/controllers/stripe_payment_controller"
import SubtitleController from "bridgekit/controllers/subtitle_controller"
import TabActionController from "bridgekit/controllers/tab_action_controller"
import TabBadgeController from "bridgekit/controllers/tab_badge_controller"
import TabsController from "bridgekit/controllers/tabs_controller"
import ThemeController from "bridgekit/controllers/theme_controller"
import TitleMenuController from "bridgekit/controllers/title_menu_controller"
import ToastController from "bridgekit/controllers/toast_controller"
import ToolbarController from "bridgekit/controllers/toolbar_controller"
import VerifyController from "bridgekit/controllers/verify_controller"
import { installConfirm } from "bridgekit/confirm"

export const controllers = {
  "bridgekit--add-contact": AddContactController,
  "bridgekit--app-update": AppUpdateController,
  "bridgekit--autocomplete": AutocompleteController,
  "bridgekit--autocomplete-web": AutocompleteWebController,
  "bridgekit--calendar-event": CalendarEventController,
  "bridgekit--click": ClickController,
  "bridgekit--frame-segments": FrameSegmentsController,
  "bridgekit--contact-picker": ContactPickerController,
  "bridgekit--contacts": ContactsController,
  "bridgekit--date-picker": DatePickerController,
  "bridgekit--document-scan": DocumentScanController,
  "bridgekit--fab": FabController,
  "bridgekit--haptic": HapticController,
  "bridgekit--keyboard": KeyboardController,
  "bridgekit--location": LocationController,
  "bridgekit--lock": LockController,
  "bridgekit--logo": LogoController,
  "bridgekit--maps": MapsController,
  "bridgekit--menu": MenuController,
  "bridgekit--nav-button": NavButtonController,
  "bridgekit--overscroll": OverscrollController,
  "bridgekit--pager": PagerController,
  "bridgekit--pager-web": PagerWebController,
  "bridgekit--permissions": PermissionsController,
  "bridgekit--preview": PreviewController,
  "bridgekit--push": PushController,
  "bridgekit--review": ReviewController,
  "bridgekit--save-contact": SaveContactController,
  "bridgekit--scan": ScanController,
  "bridgekit--search": SearchController,
  "bridgekit--section-index": SectionIndexController,
  "bridgekit--section-index-web": SectionIndexWebController,
  "bridgekit--swipe": SwipeController,
  "bridgekit--swipe-gesture": SwipeGestureController,
  "bridgekit--segments": SegmentsController,
  "bridgekit--segments-swipe": SegmentsSwipeController,
  "bridgekit--segments-bar": SegmentsBarController,
  "bridgekit--share": ShareController,
  "bridgekit--shortcuts": ShortcutsController,
  "bridgekit--sign-in": SignInController,
  "bridgekit--stripe-link": StripeLinkController,
  "bridgekit--stripe-onboarding": StripeOnboardingController,
  "bridgekit--stripe-payment": StripePaymentController,
  "bridgekit--subtitle": SubtitleController,
  "bridgekit--tab-action": TabActionController,
  "bridgekit--tab-badge": TabBadgeController,
  "bridgekit--tabs": TabsController,
  "bridgekit--theme": ThemeController,
  "bridgekit--title-menu": TitleMenuController,
  "bridgekit--toast": ToastController,
  "bridgekit--toolbar": ToolbarController,
  "bridgekit--verify": VerifyController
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
