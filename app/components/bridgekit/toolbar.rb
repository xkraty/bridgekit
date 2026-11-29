module Bridgekit
  # Native buttons in a bar along the bottom of the screen, for a detail
  # screen's actions. Contract: docs/components/toolbar.md.
  #
  #   <%= render Bridgekit::Toolbar.new(label: "Booking actions") do |bar| %>
  #     <% bar.with_button title: "Call", icon: "phone", href: "tel:+34600000000" %>
  #     <% bar.with_button title: "Move", icon: "calendar", href: new_booking_move_path(@booking), primary: true %>
  #     <% bar.with_more_item title: "Cancel booking", href: new_booking_cancellation_path(@booking), destructive: true %>
  #   <% end %>
  #
  # Buttons take an Item's options (title:, href: or click:, icon:, action:)
  # and need an icon: the title is the accessibility label, or shown with
  # label: true (beside the icon on Android, instead of it on iOS). Up to three
  # buttons share one group at the leading end; primary: true puts one apart
  # at the trailing end. More items go in a "⋯" menu at the end of the group,
  # and may be destructive. A native button is disabled while its element (or
  # click: target) is disabled.
  #
  # The <nav> is the web fallback, hidden where the app draws the toolbar.
  class Toolbar < ViewComponent::Base
    CONTROLLER = "bridgekit--toolbar"
    LIMIT = 3

    renders_many :buttons, ->(primary: false, label: false, icon: nil, ios_icon: icon, android_icon: icon, **options) do
      raise ArgumentError, "Toolbar button #{options[:title].inspect} needs an icon (icon:, or ios_icon: and android_icon:)" if ios_icon.blank? || android_icon.blank?
      raise ArgumentError, "Toolbar buttons can't be destructive; put #{options[:title].inspect} in with_more_item" if options[:destructive]

      placement = primary ? :primary : :bar
      raise ArgumentError, "Toolbar takes one primary button" if placement == :primary && (placements[:primary] += 1) > 1
      raise ArgumentError, "Toolbar takes up to #{LIMIT} buttons besides the primary one" if placement == :bar && (placements[:bar] += 1) > LIMIT

      options[:data] = (options[:data] || {}).merge(bridge_label: "true") if label
      item(placement, ios_icon:, android_icon:, **options)
    end

    renders_many :more_items, ->(**options) { item(:more, **options) }

    # more: is the "⋯" button's accessibility label.
    def initialize(label: nil, more: "More", **html_attributes)
      @label = label
      @more = more
      @html_attributes = html_attributes
    end

    def render?
      buttons? || more_items?
    end

    def call
      tag.nav(**@html_attributes, aria: { label: @label }.merge(@html_attributes.fetch(:aria, {})),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, more: @more)) do
        safe_join(buttons + more_items)
      end
    end

    private
      def placements
        @placements ||= Hash.new(0)
      end

      def item(placement, **options)
        Item.new(target: CONTROLLER, **options, data: (options[:data] || {}).merge(bridge_placement: placement.to_s))
      end
  end
end
