# The demo's catalogue: one page per bridgekit component, in the groups the
# index lists them. A page is app/views/components/<slug>.html.erb.
#
# constant: is the bridgekit class the page renders. A component from a
# release that isn't merged yet (0.11.0's calendar-event, subtitle and
# tab-badge) is listed as "coming" until that class exists, so this demo
# works on either side of the merge.
#
# component: is the bridge component a second page shows an option of
# (search-bottom shows search's), for its status and docs; the slug otherwise.
#
# web: is for a component the page draws itself, with no native half of its
# own (swipe): what the apps add, shown in place of "registered".
class DemoComponent < Data.define(:slug, :name, :group, :summary, :checks, :setup, :constant, :web, :component)
  GROUPS = [
    "Navigation bar and screen",
    "Feedback",
    "Contacts",
    "Device",
    "Account and security",
    "Payments",
    "App"
  ].freeze

  def self.all
    @all ||= CATALOGUE.map { |attributes| new(**{ setup: nil, constant: nil, web: nil, component: attributes[:slug] }.merge(attributes)) }
  end

  def self.find(slug)
    all.find { |component| component.slug == slug } or raise ActionController::RoutingError, "No demo for #{slug}"
  end

  def self.by_group
    all.group_by(&:group).sort_by { |group, _| GROUPS.index(group) || GROUPS.size }
  end

  # False for a component of a release this checkout doesn't have yet.
  def available?
    constant.nil? || Bridgekit.const_defined?(constant, false)
  end

  def to_param = slug

  CATALOGUE = [
    # Navigation bar and screen
    { slug: "title-menu", name: "Title menu", group: "Navigation bar and screen",
      summary: "The navigation bar title as a dropdown.",
      checks: [ "The title has a chevron and opens a native menu.", "The selected person has a checkmark, and each a quieter count of bookings.",
                "Picking one replaces the screen (no back step).", "“Sign out” is red and clicks a button on the page.",
                "“Leading” moves the menu to the left of the bar, with no title in the middle; “María del Carmen Rodríguez” truncates before the buttons on the right, the chevron stays.",
                "Three buttons on the right then; the one of List and Grid that is on looks selected." ] },
    { slug: "segments", name: "Segments", group: "Navigation bar and screen",
      summary: "Up to three segmented buttons as the title.",
      checks: [ "Day / Week / Month in the navigation bar.", "Switching loads only the content below, in a Turbo Frame: the screen and its segments stay put.", "Pull to refresh keeps the segment you picked; back leaves the page." ] },
    { slug: "segments-bar", name: "Segments bar", group: "Navigation bar and screen", constant: "SegmentsBar",
      summary: "Up to five sections in a bar under the title.",
      checks: [ "The title stays; Profile / History / Purchases sit right under it.", "Scrolling goes behind the bar, and the first card starts under it.", "Switching loads only the content below: the bar stays and moves its selection." ] },
    { slug: "nav-button", name: "Nav buttons", group: "Navigation bar and screen",
      summary: "Buttons on both sides of the navigation bar.",
      checks: [ "Cancel on the left, Save and a ⋯ on the right.", "Save submits the form and greys out while it does.",
                "The ⋯ opens a native menu: Duplicate, and Delete in red, which asks first." ] },
    { slug: "fab", name: "Floating button", group: "Navigation bar and screen",
      summary: "The page's primary action as a floating button.",
      checks: [ "A round + button above the tab bar.", "Tapping it follows the page's link.", "The extended variant shows a label." ] },
    { slug: "tab-action", name: "Tab action", group: "Navigation bar and screen",
      summary: "iOS 26's round button beside the tab bar; the fab elsewhere.",
      checks: [ "iOS 26: a round sparkles button trailing the tab bar.", "Before iOS 26 and on Android: a floating button instead." ] },
    { slug: "toolbar", name: "Toolbar", group: "Navigation bar and screen",
      summary: "A detail screen's actions along the bottom.",
      checks: [ "Call and Message as a group, a ⋯ menu, Move apart as the primary.", "The page's own buttons are hidden." ] },
    { slug: "search", name: "Search", group: "Navigation bar and screen",
      summary: "A native search bar that drives the page's search form.",
      checks: [ "A search bar under the title (iOS) or a search action (Android).", "Typing filters the list without leaving the screen." ] },
    { slug: "search-bottom", name: "Search at the bottom", group: "Navigation bar and screen", component: "search",
      summary: "The same search as a button in the bottom toolbar (iOS 26).",
      checks: [ "iPhone with iOS 26: a round search button at the bottom right. It opens into the field, above the keyboard.",
                "Typing filters the list without leaving the screen; ✕ closes the search and shows every fruit again.",
                "Before iOS 26 and on an iPad the bar is under the title; Android keeps its search action.",
                "It needs a screen without the tab bar, as this one is." ] },
    { slug: "logo", name: "Logo", group: "Navigation bar and screen",
      summary: "An image in place of the title, light and dark.",
      checks: [ "The bridgekit mark replaces the title.", "It changes in dark mode." ] },
    { slug: "share", name: "Share", group: "Navigation bar and screen",
      summary: "A share button in the bar, or the share sheet from the page.",
      checks: [ "A share icon on the right of the bar opens the share sheet with this page's URL.",
                "The page's “Share bridgekit on GitHub” button shares that link instead." ] },
    { slug: "subtitle", name: "Subtitle", group: "Navigation bar and screen", constant: "Subtitle",
      summary: "A line under the native title.",
      checks: [ "Today's date under the title (iOS 26+ and Android)." ] },
    { slug: "tab-badge", name: "Tab badge", group: "Navigation bar and screen", constant: "TabBadge",
      summary: "A badge on one of the app's tabs.",
      checks: [ "The buttons set and clear a badge on the Inbox tab." ] },
    { slug: "tabs", name: "Tabs", group: "Navigation bar and screen", constant: "Tabs",
      summary: "The app's tab bar from Rails, or none.",
      checks: [ "“Admin” swaps the two tabs for five, with this page's tab selected.", "“No tabs” takes the bar away, like a sign-in page; “Main” brings it back.",
                "Every tab of a new menu starts at its first page.", "Close and open the app: the last menu shows at once." ] },
    { slug: "overscroll", name: "Overscroll", group: "Navigation bar and screen", constant: "Overscroll",
      summary: "The colours behind the page past its edges (iOS).",
      checks: [ "Pull down at the top: indigo behind the page. Pull up at the end: orange.", "Leave the page: the others keep their own background.", "Android stretches the page instead." ] },
    { slug: "menu", name: "Menu", group: "Navigation bar and screen",
      summary: "A native menu on any element: a pill, a card.",
      checks: [ "The ⋯ pill opens a native menu from itself.", "A long press on the card opens its menu; a tap follows its link." ] },
    { slug: "section-index", name: "Section index", group: "Navigation bar and screen",
      summary: "An A–Z strip beside a long list.",
      checks: [ "In the apps the strip is native, on the right edge: tap a letter to jump, drag to scrub.", "A selection haptic per letter; empty letters are dimmed and land on the nearest one.", "VoiceOver or TalkBack: one control, swipe up or down through the letters." ] },
    { slug: "pager", name: "Pager", group: "Navigation bar and screen", constant: "Pager",
      summary: "Swiping sideways between days, weeks or clients.",
      checks: [ "Swipe left for tomorrow, right for yesterday: the next day is already there, under your finger.",
                "The heading above and the navigation bar stay still; only the day slides.",
                "A tick as the day turns. A short drag springs back.",
                "Two weeks from today either way it ends: the day resists and springs back.",
                "Scroll down first, then swipe: the days above stay, and the new day opens at the same hour.",
                "Tap a day above, or pick a date: it slides in from the right side.",
                "The row of hours, the slider and the swipe row keep their own sideways drags.",
                "Scroll to the end and keep pulling up: let go once the arrow is full, and the next person's day comes in at the same hour. Pull down at the top to go back.",
                "Tap a booking and move it to another day: Save comes back to this same screen, on that day, and Back then leaves it.",
                "Pull to refresh keeps the day (on the first person: elsewhere pulling down is the person above); back leaves the page." ] },
    { slug: "swipe", name: "Swipe actions", group: "Navigation bar and screen", constant: "Swipe",
      web: "Drawn by the page, so rows and actions change without an app release. The app adds the haptic and the native confirm.",
      summary: "Actions under a list row, shown by dragging it sideways.",
      checks: [ "Swipe a row left for Call and Delete; right for Pin. Up and down still scrolls.", "A tick as a swipe arms an action; a long swipe right runs Pin.", "Delete asks with the native confirm dialog, in red.", "Opening one row closes the other; a tap anywhere closes it." ] },

    # Feedback
    { slug: "confirm", name: "Confirm", group: "Feedback",
      summary: "Every data-turbo-confirm as a native dialog.",
      checks: [ "A native alert with a custom button title.", "The destructive one is an action sheet (iOS) with a red button." ] },
    { slug: "toast", name: "Toast", group: "Feedback",
      summary: "A flash as a native toast.",
      checks: [ "A capsule under the navigation bar (iOS) or a Snackbar (Android).", "The error style, with an error haptic." ] },
    { slug: "haptic", name: "Haptic", group: "Feedback",
      summary: "Haptics on taps and events.",
      checks: [ "Each button plays its haptic (on a real phone; the simulator has none)." ] },
    { slug: "review", name: "Review", group: "Feedback",
      summary: "Asks for the store's rating prompt.",
      checks: [ "iOS shows the prompt in debug builds (the OS decides in TestFlight and the App Store).",
                "Android shows it only for an app installed from Play." ] },

    # Contacts
    { slug: "contact-picker", name: "Contact picker", group: "Contacts",
      summary: "Fills form fields from a contact.",
      checks: [ "The button opens the system contact picker, no permission asked.", "Name, phone and email fill in." ] },
    { slug: "contacts", name: "Contacts", group: "Contacts",
      summary: "The address book for the page to list.",
      checks: [ "A permission prompt the first time.", "The contacts listed with their phones.",
                "iOS limited access: “Add more contacts” shows." ],
      setup: "iOS: NSContactsUsageDescription (set in the demo). Android: READ_CONTACTS (declared in the demo)." },
    { slug: "add-contact", name: "Add contact", group: "Contacts",
      summary: "Saves a person to the address book; a vCard in browsers.",
      checks: [ "The system's new-contact card, filled in.", "In a browser the link downloads a .vcf." ] },
    { slug: "save-contact", name: "Save contact", group: "Contacts",
      summary: "Saves a contact without a screen, unless the phone has its number.",
      checks: [ "Asking shows the permission prompt once.", "Saving answers “saved”, and the contact is in the address book.",
                "Saving again answers “exists”.", "iOS limited access: the system's new-contact card opens." ],
      setup: "iOS: NSContactsUsageDescription (set in the demo). Android: READ_CONTACTS and WRITE_CONTACTS (declared in the demo)." },

    # Device
    { slug: "scan", name: "Scan", group: "Device",
      summary: "Reads a QR code or a barcode.",
      checks: [ "The camera opens with a frame to aim with, the camera around it dimmed.",
                "The QR code shown on another screen is outlined, turns solid with a haptic, and is read.",
                "The value fills the field and submits.", "“Scan and visit” opens the page the QR code points to." ],
      setup: "A real phone (no camera in the simulator). iOS: NSCameraUsageDescription (set in the demo). " \
             "Android: CAMERA (declared in the demo)." },
    { slug: "document-scan", name: "Document scan", group: "Device",
      summary: "Scans pages into a file input as a PDF.",
      checks: [ "The document scanner opens and finds the page's edges.", "Upload shows the PDF's name and size." ],
      setup: "A real phone (no camera in the simulator)." },
    { slug: "location", name: "Location", group: "Device",
      summary: "The phone's position, once, into fields.",
      checks: [ "A “while using the app” prompt the first time.", "Latitude, longitude and accuracy fill in." ],
      setup: "Simulator: Features › Location to set one. iOS: NSLocationWhenInUseUsageDescription (set in the demo)." },
    { slug: "maps", name: "Maps", group: "Device",
      summary: "A place opens in Apple Maps, Google Maps or Waze.",
      checks: [ "With several maps apps installed, a choice; else straight to the one.", "Directions start a route from here." ] },
    { slug: "preview", name: "Preview", group: "Device",
      summary: "A file link opens in the system viewer, with share.",
      checks: [ "The PDF opens in Quick Look (iOS) or the viewer you pick (Android).", "Its share button works, with the file name given." ] },
    { slug: "date-picker", name: "Date picker", group: "Device",
      summary: "Date and time fields with a native picker and a minute step.",
      checks: [ "Each field opens a native picker in a sheet.", "The 15-minute field only offers :00, :15, :30, :45.",
                "“Jump to a day” closes with one tap on iOS, where a line under each day says how full it is, in every month." ] },
    { slug: "autocomplete", name: "Autocomplete", group: "Device",
      summary: "A form field that picks one of many, with search.",
      checks: [ "The sheet opens at half height and drags to full.", "Typing searches; the first field asks the server, the second the page.",
                "Closing the sheet, with Android's Back too, keeps the note you typed." ] },
    { slug: "calendar-event", name: "Add to calendar", group: "Device", constant: "CalendarEvent",
      summary: "Adds an event to the phone's calendar through the system editor.",
      checks: [ "The system's event editor, filled in.", "In a browser the link downloads an .ics file." ] },
    { slug: "keyboard", name: "Keyboard", group: "Device",
      summary: "Turns off iOS's ↑ ↓ Done bar above the keyboard.",
      checks: [ "On iOS no accessory bar above the keyboard on this page.", "Other pages keep it." ] },
    { slug: "theme", name: "Theme", group: "Device",
      summary: "Forces light or dark mode from the page.",
      checks: [ "Light and Dark switch the whole app; System follows the phone." ] },

    # Account and security
    { slug: "sign-in", name: "Sign in", group: "Account and security",
      summary: "Sign in with Apple and Google natively; the id token is posted to the server.",
      checks: [ "Apple: the system sheet, then this page shows the token's claims.", "Google: Google's page in a sheet, then the claims.",
                "Apple's button is hidden on Android." ],
      setup: "Apple: a paid team and the Sign in with Apple capability (on in the demo's entitlements). " \
             "Google: OAuth client ids from Google Cloud, set in the shells' local config. See demo/README.md." },
    { slug: "verify", name: "Verify", group: "Account and security",
      summary: "Face ID, Touch ID or the passcode before a click or submit.",
      checks: [ "The biometric prompt before the link opens.", "Cancelling it keeps you on the page." ],
      setup: "Simulator: Features › Face ID › Enrolled, then Matching / Non-matching Face. iOS: NSFaceIDUsageDescription (set in the demo)." },
    { slug: "lock", name: "Lock", group: "Account and security",
      summary: "Locks the app behind Face ID or a fingerprint after a while away.",
      checks: [ "Turn it on, leave the app for 10 seconds, come back: the lock screen.", "Turn it off again here." ] },
    { slug: "push", name: "Push", group: "Account and security",
      summary: "Asks for push permission and POSTs the device token.",
      checks: [ "The permission prompt.", "The token shows on this page after a reload.",
                "Send a push to it from Apple's Push Notifications console or Firebase.",
                "A push with a \"url\" opens that page when tapped; the badge buttons set the app icon's badge." ],
      setup: "iOS: a real phone, a paid team and the Push Notifications capability (in the demo's entitlements). " \
             "Android: a Firebase project's google-services.json in demo/android/app/. See demo/README.md." },
    { slug: "permissions", name: "Permissions", group: "Account and security",
      summary: "What the person allowed, for CSS, and a way to Settings.",
      checks: [ "Each permission's status (granted, denied, undetermined…).", "“Open Settings” opens the app's page in Settings." ] },

    # Payments
    { slug: "stripe-payment", name: "Stripe payment", group: "Payments", constant: "StripePayment",
      summary: "Stripe's native payment sheet, configured by the server.",
      checks: [ "“Pay €12.00” opens Stripe's sheet: cards, Google Pay on Android, Link.",
                "Test card 4242 4242 4242 4242, any future date and CVC: the page shows the payment succeeded.",
                "4000 0027 6000 3184 asks for 3D Secure and comes back to the app.", "Closing the sheet keeps you here." ],
      setup: "Stripe test keys: STRIPE_SECRET_KEY and STRIPE_PUBLISHABLE_KEY in the server's environment. Apple Pay needs a merchant id (not set in the demo)." },
    { slug: "stripe-onboarding", name: "Stripe onboarding", group: "Payments", constant: "StripeOnboarding",
      summary: "Stripe Connect's account onboarding, full screen and native.",
      checks: [ "“Get paid” opens Stripe's onboarding over the page.", "Test data: phone 000 000 0000, code 000-000, any test values Stripe suggests.",
                "Closing it comes back here and shows the account's state." ],
      setup: "Stripe test keys with Connect enabled on the account. iOS: NSCameraUsageDescription (set in the demo)." },

    # App
    { slug: "shortcuts", name: "Shortcuts", group: "App",
      summary: "The app icon's quick actions, set by the page.",
      checks: [ "Long press the app icon: “Scan a code” and “Date picker”.", "Tapping one opens that page." ] },
    { slug: "app-update", name: "App update", group: "App",
      summary: "The app's version for the page, and an update banner below a minimum.",
      checks: [ "The app's version and build show.", "With minimum 99.0 the update banner shows.",
                "With the alert, a native alert asks Update or Later; after Later it doesn't ask again until the app relaunches.",
                "Required has no Later and asks on every page." ] }
  ].freeze
end
