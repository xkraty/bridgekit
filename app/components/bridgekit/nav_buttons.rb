module Bridgekit
  # Native buttons in the navigation bar, up to two a side. Contract:
  # docs/components/nav-button.md.
  #
  #   <%= render Bridgekit::NavButtons.new do |bar| %>
  #     <% bar.with_button title: "Cancel", href: customers_path, side: :left %>
  #     <% bar.with_button title: "Save", form: "new_customer" %>
  #   <% end %>
  #
  # Buttons take an Item's options (title:, href: or click:, icon:, action:)
  # and side: (:right, the default, or :left). form: (a form's id) in place
  # of href:/click: makes a submit button: it clicks that form's submit, so
  # Turbo submits it as usual and the native button greys out while it does. A button with an icon shows
  # the icon, with title: as its accessibility label. The native button is
  # disabled while its element (or click: target) is disabled.
  #
  # The <nav> is the web fallback, hidden where the app draws the buttons.
  class NavButtons < ViewComponent::Base
    CONTROLLER = "bridgekit--nav-button"
    SIDES = %i[left right].freeze
    LIMIT = 2

    renders_many :buttons, ->(side: :right, form: nil, **options) do
      raise ArgumentError, "Unknown nav button side: #{side.inspect} (known: #{SIDES.join(", ")})" unless SIDES.include?(side.to_sym)
      raise ArgumentError, "NavButtons takes up to #{LIMIT} buttons a side" if (sides[side.to_sym] += 1) > LIMIT

      if form
        raise ArgumentError, "#{options[:title].inspect} takes form: instead of href: or click:, not with them" if options[:href] || options[:click]
        options[:click] = self.class.submit_selector(form)
      end

      Item.new(target: CONTROLLER, **options, data: (options[:data] || {}).merge(bridge_side: side.to_s))
    end

    # The submit of the form with this id: inside it, or outside it with a
    # form= attribute. The first in the document wins, as a click would.
    def self.submit_selector(form)
      id = form.to_s
      raise ArgumentError, "form: takes a form's id, not #{form.inspect}" unless id.match?(/\A[A-Za-z][\w-]*\z/)

      "form##{id} [type=submit], [type=submit][form=#{id}]"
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
