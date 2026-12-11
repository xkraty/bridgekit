require_relative "boot"

require "rails"
require "action_controller/railtie"
require "action_view/railtie"
require "propshaft"

Bundler.require(*Rails.groups)

module BridgekitDemo
  # A page per bridgekit component, for trying each one in the iOS and
  # Android demo shells (demo/ios, demo/android) and in a browser. No
  # database: what the demo keeps (a push token, a signed-in name) lives in
  # the session or in memory.
  class Application < Rails::Application
    config.load_defaults 8.1
    config.eager_load = false
    config.secret_key_base = "bridgekit-demo-not-secret"
    config.session_store :cookie_store, key: "_bridgekit_demo"
    # A phone on the Wi-Fi reaches the Mac by its IP or .local name.
    config.hosts.clear
    config.logger = ActiveSupport::Logger.new($stdout)
    config.log_level = :info
  end
end
