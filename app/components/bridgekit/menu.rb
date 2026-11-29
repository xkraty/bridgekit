module Bridgekit
  # A native menu on any element: a "⋯" pill, a list row, a card. Contract:
  # docs/components/menu.md.
  #
  #   <%= render Bridgekit::Menu.new(title: "10:30 Haircut") do |menu| %>
  #     <% menu.with_trigger(class: "pill", aria: { label: "Actions" }) { "⋯" } %>
  #     <% menu.with_item title: "Move", href: edit_booking_path(@booking), icon: "calendar" %>
  #     <% menu.with_item title: "Cancel booking", click: "#cancel-booking", destructive: true %>
  #   <% end %>
  #
  # With a trigger it renders a <details> disclosure: its <summary> is the
  # trigger and the items are the list it opens, which works in browsers
  # with no JavaScript. anchor: (a CSS selector) attaches the menu to an
  # element of the page's instead, and the items render as a plain <nav>
  # for browsers. on: :long_press keeps a tap's own action (a card's link)
  # and opens the menu on a long press.
  #
  # cancel: labels the Cancel button iOS before 17.4 adds to the menu (an
  # action sheet there); the package's English "Cancel" otherwise.
  #
  # In a shell with the component the list is hidden and the native menu
  # opens from the trigger or anchor; the chosen item's element is clicked.
  class Menu < ViewComponent::Base
    CONTROLLER = "bridgekit--menu"
    ONS = %i[tap long_press].freeze

    renders_one :trigger, ->(**html_attributes, &block) do
      content_tag(:summary, **html_attributes.except(:data), data: (html_attributes[:data] || {}).merge("#{CONTROLLER}-target": "trigger"), &block)
    end

    renders_many :items, ->(**options) { Item.new(target: CONTROLLER, **options) }

    def initialize(title: nil, anchor: nil, on: :tap, label: nil, cancel: nil, **html_attributes)
      raise ArgumentError, "Unknown menu trigger: on: #{on.inspect} (known: #{ONS.join(", ")})" unless ONS.include?(on.to_sym)

      @title, @anchor, @on, @label, @cancel = title, anchor, on.to_sym, label, cancel
      @html_attributes = html_attributes
    end

    def render?
      items?
    end

    def before_render
      raise ArgumentError, "A menu needs a trigger (with_trigger) or an anchor:, not both" unless trigger? ^ @anchor.present?
    end

    def call
      content_tag(@anchor ? :div : :details, **root_attributes) do
        safe_join([ trigger, tag.nav(safe_join(items), aria: { label: @label || @title }, data: { "#{CONTROLLER}-target": "list" }) ].compact)
      end
    end

    private
      def root_attributes
        @html_attributes.merge(
          data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, anchor: @anchor, on: (@on.to_s.dasherize if @on != :tap))
            .merge(bridge_title: @title, bridge_cancel: @cancel).compact
        )
      end
  end
end
