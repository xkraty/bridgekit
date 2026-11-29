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
  # title: is the native control's label (default: the selected item's
  # title); action: is every href item's Turbo action (:replace visits
  # without leaving a back step), overridable per item.
  class TitleMenu < Picker
    def self.bridge_controller
      "bridgekit--title-menu"
    end

    def initialize(title: nil, label: nil, action: nil, **html_attributes)
      super(title:, label:, **html_attributes)
      @action = action
    end

    private
      def item_action(requested)
        requested || @action
      end
  end
end
