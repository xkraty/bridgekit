module Bridgekit
  # A haptic from the page: a tap's selection tick, a success buzz. Contract:
  # docs/components/haptic.md.
  #
  #   <%= button_to "Confirm", path, form: { data: Bridgekit::Haptic.data(:success) } %>
  #   <%= render Bridgekit::Haptic.new(type: :selection) do %> …clickable content… <% end %>
  #   <%= render Bridgekit::Haptic.new(type: :error, on: :connect) %>
  #
  # on: is the Stimulus event that plays it: :click (the default), :connect
  # (once, when the element appears) or any event name ("turbo:submit-end").
  # Nothing happens in browsers, so there is nothing to hide.
  class Haptic < ViewComponent::Base
    CONTROLLER = "bridgekit--haptic"
    TYPES = %i[success warning error selection light medium heavy].freeze

    # The data: hash that makes an element of the app's play a haptic, with
    # data: (the element's own) merged in.
    def self.data(type = :success, on: :click, data: nil)
      raise ArgumentError, "Unknown haptic: #{type.inspect} (known: #{TYPES.join(", ")})" unless TYPES.include?(type.to_sym)

      connect = on.to_s == "connect"
      DataAttributes.merge(data, controller: CONTROLLER, action: ("#{on}->#{CONTROLLER}#play" unless connect),
                       type: type.to_s, on_connect: (true if connect))
    end

    def initialize(type: :success, on: :click, tag: :span, **html_attributes)
      @data = self.class.data(type, on:, data: html_attributes.delete(:data))
      @tag, @on = tag, on.to_s
      @html_attributes = html_attributes
    end

    def call
      id = DataAttributes.fresh_id("haptic") if @on == "connect"
      content_tag(@tag, content, id:, hidden: (true if @on == "connect" && !content?), **@html_attributes, data: @data)
    end
  end
end
