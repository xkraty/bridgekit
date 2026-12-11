module Bridgekit
  # What the person allowed the app (notifications, contacts, camera,
  # location), set on the element for CSS, and a way to the app's page in
  # Settings. Contract: docs/components/permissions.md.
  #
  #   <%= render Bridgekit::Permissions.new(class: "notifications-off") do %>
  #     <p>Notifications are off for this app.</p>
  #     <%= button_tag "Open Settings", type: :button, data: Bridgekit::Permissions.settings_data %>
  #   <% end %>
  #
  # Each status lands on the element as data-bridgekit--permissions-<name>-value.
  # Hidden in browsers and in app builds without the native half.
  class Permissions < ViewComponent::Base
    CONTROLLER = "bridgekit--permissions"

    # The data: hash for a button inside the element that opens Settings.
    def self.settings_data(data: nil)
      data = (data || {}).to_h
      data.merge(action: DataAttributes.join("click->#{CONTROLLER}#settings", data[:action]))
    end

    def initialize(tag: :div, **html_attributes)
      @tag = tag
      @html_attributes = html_attributes
    end

    def call
      content_tag(@tag, content, **@html_attributes.except(:data), data:)
    end

    private
      def data
        own = @html_attributes[:data]
        DataAttributes.merge(own, controller: CONTROLLER)
                      .merge(bridgekit_requires: DataAttributes.join("permissions", own&.dig(:bridgekit_requires)))
      end
  end
end
