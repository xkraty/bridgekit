module Bridgekit
  # Native buttons in the navigation bar, up to two a side. Contract:
  # docs/components/nav-button.md.
  #
  #   <%= render Bridgekit::NavButtons.new do |bar| %>
  #     <% bar.with_button title: "Cancel", href: customers_path, side: :left %>
  #     <% bar.with_button title: "Save", click: "#save-customer" %>
  #   <% end %>
  #
  # Buttons take an Item's options (title:, href: or click:, icon:, action:)
  # and side: (:right, the default, or :left). A button with an icon shows
  # the icon, with title: as its accessibility label. The native button is
  # disabled while its element (or click: target) is disabled.
  #
  # The <nav> is the web fallback, hidden where the app draws the buttons.
  class NavButtons < ViewComponent::Base
    CONTROLLER = "bridgekit--nav-button"
    SIDES = %i[left right].freeze
    LIMIT = 2

    renders_many :buttons, ->(side: :right, **options) do
      raise ArgumentError, "Unknown nav button side: #{side.inspect} (known: #{SIDES.join(", ")})" unless SIDES.include?(side.to_sym)
      raise ArgumentError, "NavButtons takes up to #{LIMIT} buttons a side" if (sides[side.to_sym] += 1) > LIMIT

      Item.new(target: CONTROLLER, **options, data: (options[:data] || {}).merge(bridge_side: side.to_s))
    end

    def initialize(label: nil, **html_attributes)
      @label = label
      @html_attributes = html_attributes
    end

    def render?
      buttons?
    end

    def call
      tag.nav(**@html_attributes, aria: { label: @label }.merge(@html_attributes.fetch(:aria, {})),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER)) do
        safe_join(buttons)
      end
    end

    private
      def sides
        @sides ||= Hash.new(0)
      end
  end
end
