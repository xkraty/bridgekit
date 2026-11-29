# Joined to the app's importmap by Bridgekit::Engine. The app pins
# @hotwired/stimulus and @hotwired/hotwire-native-bridge itself; these modules
# import both by name.
pin "bridgekit", to: "bridgekit/index.js"
pin "bridgekit/confirm", to: "bridgekit/confirm.js"
pin_all_from Bridgekit::Engine.root.join("app/javascript/bridgekit/controllers"),
             under: "bridgekit/controllers", to: "bridgekit/controllers"
pin_all_from Bridgekit::Engine.root.join("app/javascript/bridgekit/helpers"),
             under: "bridgekit/helpers", to: "bridgekit/helpers"
