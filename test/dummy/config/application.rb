require "rails"
require "action_controller/railtie"
require "action_view/railtie"
require "propshaft"
require "importmap-rails"
require "bridgekit"

module Dummy
  # The smallest app that loads the engine the way a consumer does: Propshaft
  # for assets, importmap-rails for JavaScript.
  class Application < Rails::Application
    config.root = File.expand_path("..", __dir__)
    config.load_defaults Rails::VERSION::STRING.to_f
    config.eager_load = false
    config.logger = Logger.new(nil)
    config.secret_key_base = "bridgekit-test"
    config.hosts.clear
  end
end
