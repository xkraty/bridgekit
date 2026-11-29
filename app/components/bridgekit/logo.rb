module Bridgekit
  # An image in place of the screen's native title, for screens whose title
  # adds nothing. Contract: docs/components/logo.md.
  #
  #   <%= render Bridgekit::Logo.new(light: image_url("logo.png"), dark: image_url("logo-dark.png"), label: "Example") %>
  #
  # Raster images (PNG, JPEG), not SVG. label: is what VoiceOver and
  # TalkBack read, the screen's title by default. Renders a hidden, empty
  # element: on the web the page's own title or heading shows. A page with a
  # title-menu or segments keeps those, and the logo isn't sent.
  class Logo < ViewComponent::Base
    CONTROLLER = "bridgekit--logo"

    def initialize(light:, dark: nil, label: nil, **html_attributes)
      raise ArgumentError, "Logo needs a light: image URL" if light.blank?

      @light, @dark, @label = light, dark, label
      @html_attributes = html_attributes
    end

    def call
      tag.div(hidden: true, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER,
                                                                light: @light, dark: @dark.presence, label: @label.presence))
    end
  end
end
