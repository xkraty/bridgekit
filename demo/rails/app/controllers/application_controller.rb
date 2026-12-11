class ApplicationController < ActionController::Base
  helper_method :native_platform, :native_components

  private
    # "iOS", "Android" or nil in a browser, from Hotwire Native's user agent.
    def native_platform
      request.user_agent.to_s[/Hotwire Native (iOS|Android)/, 1]
    end

    # The bridge components the shell registered, as its user agent lists them.
    def native_components
      request.user_agent.to_s[/bridge-components: \[([^\]]*)\]/, 1].to_s.split
    end
end
