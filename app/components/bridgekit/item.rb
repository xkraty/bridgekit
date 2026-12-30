module Bridgekit
  # One choice in a TitleMenu or a Segments: the web fallback and the native
  # control's source at once.
  #
  # Renders a link for href:, or a button that clicks the element matching
  # click:. The native control reads the data-bridge-* attributes and, when a
  # choice is tapped, the web half clicks this element. So whatever the link
  # or the clicked element does (a Turbo visit, a form submit, a dialog) is
  # what the native control does, and permissions stay on the server: an item
  # left out of the HTML is left out of the native menu.
  class Item < ViewComponent::Base
    ACTIONS = %i[advance replace].freeze

    attr_reader :title, :href, :click

    def initialize(target:, title:, href: nil, click: nil, icon: nil, ios_icon: icon, android_icon: icon,
                   selected: false, destructive: false, action: nil, color: nil, detail: nil, **html_attributes)
      raise ArgumentError, "#{title.inspect} needs exactly one of href: or click:" unless href.nil? ^ click.nil?
      raise ArgumentError, "#{title.inspect} has an unknown action: #{action.inspect}" unless action.nil? || ACTIONS.include?(action.to_sym)

      @target, @title, @href, @click = target, title, href, click
      @ios_icon, @android_icon = ios_icon, android_icon
      @selected, @destructive, @action = selected, destructive, action&.to_sym
      @color = color.presence
      @detail = detail.presence
      @html_attributes = html_attributes
    end

    def selected?
      @selected
    end

    def call
      if href
        link_to(href, **attributes(turbo_action: @action, aria_current: "page")) { label }
      else
        tag.button(type: "button", **attributes(aria_current: "true", **click_controller)) { label }
      end
    end

    private
      def label
        content.presence || title
      end

      def attributes(aria_current:, **data)
        @html_attributes.merge(
          aria: { current: (aria_current if @selected) }.merge(@html_attributes.fetch(:aria, {})),
          data: merge_data(bridge_data.merge(data), @html_attributes.fetch(:data, {}))
        )
      end

      # The caller's data wins, except for the token lists bridgekit needs
      # too: a caller's own controller, action or target is added to
      # bridgekit's, not put in its place (a click: item would lose the
      # controller that forwards its click).
      def merge_data(own, callers)
        callers = callers.to_h.transform_keys(&:to_sym)
        joined = [ :controller, :action, :"#{@target}-target" ].to_h do |key|
          [ key, DataAttributes.join(own[key], callers[key]) ]
        end
        own.merge(callers).merge(joined.compact)
      end

      def bridge_data
        {
          "#{@target}-target": "item",
          bridge_title: title,
          bridge_ios_icon: @ios_icon,
          bridge_android_icon: @android_icon,
          bridge_selected: @selected.to_s,
          bridge_destructive: (@destructive.to_s if @destructive),
          bridge_color: @color,
          bridge_detail: @detail
        }
      end

      # A plain Stimulus controller, not a bridge one: it loads in browsers
      # too, so the web fallback button works there as well.
      def click_controller
        { controller: "bridgekit--click", action: "bridgekit--click#click", "bridgekit--click-selector-value": click }
      end
  end
end
