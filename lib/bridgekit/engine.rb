require "rails/engine"

module Bridgekit
  # Serves the Stimulus controllers through the app's importmap (the engine's
  # config/importmap.rb joins the app's) and the stylesheet through the asset
  # pipeline. The components under app/components/bridgekit autoload like any
  # engine's app/ directory.
  class Engine < ::Rails::Engine
    isolate_namespace Bridgekit

    initializer "bridgekit.importmap", before: "importmap" do |app|
      if app.config.respond_to?(:importmap)
        app.config.importmap.paths << root.join("config/importmap.rb")
        app.config.importmap.cache_sweepers << root.join("app/javascript")
      end
    end

    initializer "bridgekit.assets" do |app|
      if app.config.respond_to?(:assets)
        app.config.assets.paths << root.join("app/javascript")
        app.config.assets.paths << root.join("app/assets/stylesheets")
      end
    end
  end
end
