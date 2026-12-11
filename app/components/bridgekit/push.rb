module Bridgekit
  # Push notifications: asks for permission, gets the phone's device token
  # and POSTs it to the server with the page's session. Contract:
  # docs/components/push.md.
  #
  #   <%= render Bridgekit::Push.new(url: notification_tokens_path) if authenticated? %>
  #
  #   <%= render Bridgekit::Push.new(url: notification_tokens_path, ask: false) do %>
  #     <%= button_tag "Turn on notifications", type: :button, data: Bridgekit::Push.ask_data %>
  #   <% end %>
  #
  # Each page view POSTs { notification_token: { token, platform, device,
  # authorization } } to url:. Hidden in browsers and in app builds without
  # the native half.
  class Push < ViewComponent::Base
    CONTROLLER = "bridgekit--push"

    # The data: hash for a "Turn on notifications" button inside the element.
    def self.ask_data(data: nil)
      data = (data || {}).to_h
      data.merge(action: DataAttributes.join("click->#{CONTROLLER}#ask", data[:action]))
    end

    def initialize(url: nil, authorization_url: nil, ask: true, param: nil, tag: :div, **html_attributes)
      @url, @authorization_url, @ask, @param, @tag = url, authorization_url, ask, param, tag
      @html_attributes = html_attributes
    end

    def call
      content_tag(@tag, content, hidden: content.blank? || nil, **@html_attributes.except(:data), data:)
    end

    private
      def data
        own = @html_attributes[:data]
        DataAttributes.merge(own, controller: CONTROLLER, url: @url, authorization_url: @authorization_url,
                                  ask: @ask ? nil : false, param: @param)
                      .merge(bridgekit_requires: DataAttributes.join("push", own&.dig(:bridgekit_requires)))
      end
  end
end
