# Hotwire Native's path configuration. Each shell bundles a copy for its
# first launch and fetches this one after.
class ConfigurationsController < ApplicationController
  def show
    render json: {
      settings: {},
      rules: [
        { patterns: [ ".*" ], properties: { context: "default", pull_to_refresh_enabled: true } },
        { patterns: [ "^/$" ], properties: { presentation: "replace_root" } },
        # PagerRouteDecisionHandler: these pages are shown by the pager that is open.
        { patterns: [ "^/components/pager(\\?|$)" ], properties: { pager: true } }
      ]
    }
  end
end
