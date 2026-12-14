module Bridgekit
  # An "Update the app" banner, shown only in app builds older than
  # minimum:, with a button to the store; and the app's version for the
  # page. Contract: docs/components/app-update.md.
  #
  #   <%= render Bridgekit::AppUpdate.new(minimum: "1.4.0", app_store_id: "6450000000", class: "banner") do %>
  #     <p>This version of the app is out of date.</p>
  #     <%= button_tag "Update", type: :button, data: Bridgekit::AppUpdate.update_data %>
  #   <% end %>
  #
  # minimum: is one version for both apps, or { ios: "1.4.0", android:
  # "1.3.2" }. app_store_id: is the app's Apple ID (the number in its App
  # Store link); Android opens Google Play's update for the app itself. The
  # element is hidden until the app says it is out of date, so browsers
  # never see it.
  #
  # alert: also asks with a native alert, Update and Later, once the app is
  # out of date: true for the default words, or a hash of title:, message:,
  # update:, later: and required: (no Later; asked on every page). Later
  # holds it off until the app next launches; the banner stays meanwhile,
  # so the block may be empty.
  class AppUpdate < ViewComponent::Base
    CONTROLLER = "bridgekit--app-update"

    # The data: hash for the "Update" button inside the element.
    def self.update_data(data: nil)
      data = (data || {}).to_h
      data.merge(action: DataAttributes.join("click->#{CONTROLLER}#update", data[:action]))
    end

    ALERT = { title: "Update available", message: "A new version of the app is ready. Update now to keep everything working.",
              update: "Update", later: "Later", required: false }.freeze

    def initialize(minimum: nil, app_store_id: nil, alert: nil, tag: :div, **html_attributes)
      @minimum = minimum.is_a?(Hash) ? minimum.to_h.transform_keys(&:to_s).slice("ios", "android").to_json : minimum&.to_s
      @alert = ALERT.merge(alert.is_a?(Hash) ? alert.to_h.symbolize_keys.slice(*ALERT.keys) : {}).to_json if alert
      @app_store_id, @tag = app_store_id&.to_s, tag
      @html_attributes = html_attributes
    end

    def call
      content_tag(@tag, content, hidden: true, **@html_attributes.except(:data),
                  data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER,
                                             minimum: @minimum, app_store_id: @app_store_id, alert: @alert))
    end
  end
end
