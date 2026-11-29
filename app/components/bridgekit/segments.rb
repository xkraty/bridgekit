module Bridgekit
  # Up to three segmented buttons at the top of the screen, for switching
  # between views of the same thing (Día / Semana). Contract:
  # docs/components/segments.md.
  #
  #   <%= render Bridgekit::Segments.new(label: "Vista") do |segments| %>
  #     <% segments.with_item title: "Día", href: day_path, selected: true %>
  #     <% segments.with_item title: "Semana", href: week_path %>
  #   <% end %>
  #
  # Switching always replaces the history entry: the back button leaves the
  # screen, it does not walk back through the segments.
  class Segments < Picker
    LIMIT = 3

    def self.bridge_controller
      "bridgekit--segments"
    end

    def before_render
      raise ArgumentError, "Segments takes up to #{LIMIT} items, got #{items.size}" if items.size > LIMIT
    end

    private
      def item_action(_requested)
        :replace
      end
  end
end
