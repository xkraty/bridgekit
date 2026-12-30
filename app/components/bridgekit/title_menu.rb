module Bridgekit
  # The navigation bar title as a dropdown, for switching what the screen
  # shows (a person, a place, a filter). Contract: docs/components/title-menu.md.
  #
  #   <%= render Bridgekit::TitleMenu.new(action: :replace) do |menu| %>
  #     <% menu.with_item title: "Everyone", href: agenda_path, selected: @person.nil? %>
  #     <% @people.each do |person| %>
  #       <% menu.with_item title: person.name, href: agenda_path(person:), icon: "person", selected: person == @person %>
  #     <% end %>
  #     <% menu.with_item title: "Settings", click: "#settings-link" %>
  #   <% end %>
  #
  # An item's detail: is a second, quieter text ("3 bookings, 2 h free").
  # title: is the native control's label (default: the selected item's
  # title); action: is every href item's Turbo action (:replace visits
  # without leaving a back step), overridable per item; placement: puts the
  # native control in the middle of the bar (:center, the default) or on
  # its leading side (:leading), where a long title has room.
  class TitleMenu < Picker
    PLACEMENTS = %i[center leading].freeze

    def self.bridge_controller
      "bridgekit--title-menu"
    end

    def initialize(title: nil, label: nil, action: nil, placement: :center, **html_attributes)
      super(title:, label:, **html_attributes)
      @action = action
      @placement = placement.to_sym
      raise ArgumentError, "placement: must be one of #{PLACEMENTS.join(", ")}, not #{placement.inspect}" unless PLACEMENTS.include?(@placement)
    end

    private
      def root_attributes
        attributes = super
        attributes.merge(data: attributes[:data].merge(bridge_placement: @placement))
      end

      def item_action(requested)
        requested || @action
      end
  end
end
