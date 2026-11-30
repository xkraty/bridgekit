module Bridgekit
  # The switch for locking the app behind Face ID, Touch ID, a fingerprint
  # or the passcode. The lock itself is native and per phone. Contract:
  # docs/components/lock.md.
  #
  #   <%= render Bridgekit::Lock.new(title: "Unlock Example", button: "Unlock", after: 1.minute) do %>
  #     <%= check_box_tag :lock, "1", false, data: Bridgekit::Lock.toggle_data %> Lock with Face ID
  #   <% end %>
  #
  #   <%= button_to "Sign out", session_path, method: :delete, form: { data: Bridgekit::Lock.disable_data } %>
  #
  # The strings are stored on the phone for the lock screen, so they come in
  # the person's language. Hidden in browsers and in app builds without the
  # native half.
  class Lock < ViewComponent::Base
    CONTROLLER = "bridgekit--lock"
    AFTER = 0..3600

    # The data: hash for the checkbox inside: checked when the lock is on,
    # and its change turns it on or off.
    def self.toggle_data(data: nil)
      data = (data || {}).to_h
      data.merge(
        "#{CONTROLLER}-target": DataAttributes.join("toggle", data[:"#{CONTROLLER}-target"]),
        action: DataAttributes.join("change->#{CONTROLLER}#toggle", data[:action])
      )
    end

    # The data: hash for the sign-out form: the lock turns off once the
    # sign-out succeeded, not on a click a confirm may still cancel.
    def self.disable_data(data: nil)
      DataAttributes.merge(data, controller: CONTROLLER, action: "turbo:submit-end->#{CONTROLLER}#disable", status: false)
    end

    def initialize(title: nil, button: nil, after: nil, tag: :div, **html_attributes)
      @title, @button, @tag = title, button, tag
      @after = after&.to_i&.clamp(AFTER)
      @html_attributes = html_attributes
    end

    def call
      content_tag(@tag, content, **@html_attributes.except(:data), data:)
    end

    private
      # bridgekit's controller and values beside the caller's, and
      # data-bridgekit-requires="lock" so bridgekit.css hides it outside the apps.
      def data
        own = @html_attributes[:data]
        DataAttributes.merge(own, controller: CONTROLLER, title: @title, button: @button, after: @after)
                      .merge(bridgekit_requires: DataAttributes.join("lock", own&.dig(:bridgekit_requires)))
      end
  end
end
