module Bridgekit
  # The colours behind the page when it is pulled past its top or bottom
  # edge, so a dark header doesn't bounce over white. iOS only: Android
  # stretches the page instead of showing what is behind it. Contract:
  # docs/components/overscroll.md.
  #
  #   <%= render Bridgekit::Overscroll.new(top: "#1E293B", bottom: "#FFFFFF") %>
  #   <%= render Bridgekit::Overscroll.new(top: { light: "#F8FAFC", dark: "#0F172A" }) %>
  #
  # A colour is a hex, the name of a colour the app ships, or a hash of the
  # two modes. bottom: is top:'s unless given.
  class Overscroll < ViewComponent::Base
    CONTROLLER = "bridgekit--overscroll"

    def initialize(top:, bottom: top, **html_attributes)
      @top, @top_dark = modes(top)
      @bottom, @bottom_dark = modes(bottom)
      @html_attributes = html_attributes
    end

    def call
      tag.div(hidden: true, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER,
                                         top: @top, top_dark: @top_dark, bottom: @bottom, bottom_dark: @bottom_dark))
    end

    private
      def modes(color)
        light, dark = color.is_a?(Hash) ? color.symbolize_keys.values_at(:light, :dark) : color
        raise ArgumentError, "an overscroll colour is a hex, a name or { light:, dark: }, not #{color.inspect}" if light.blank?

        [ light.to_s, dark.presence&.to_s ]
      end
  end
end
