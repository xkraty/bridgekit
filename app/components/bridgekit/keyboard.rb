module Bridgekit
  # Turns off iOS's input accessory toolbar (↑ ↓ Done) above the keyboard on
  # this page, e.g. a chat. Contract: docs/components/keyboard.md.
  #
  #   <%= render Bridgekit::Keyboard.new(toolbar: false) %>
  #
  # toolbar: true (the default, what the page gets anyway) renders nothing,
  # so a layout can pass a per-page value. Android draws no such toolbar.
  class Keyboard < ViewComponent::Base
    CONTROLLER = "bridgekit--keyboard"

    def initialize(toolbar: true, **html_attributes)
      @toolbar = toolbar
      @html_attributes = html_attributes
    end

    def render?
      !@toolbar
    end

    def call
      tag.div(hidden: true, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, toolbar: @toolbar))
    end
  end
end
