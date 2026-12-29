module Bridgekit
  # Up to three segmented buttons at the top of the screen, for switching
  # between views of the same thing (Day / Week). Contract:
  # docs/components/segments.md.
  #
  #   <%= render Bridgekit::Segments.new(label: "View") do |segments| %>
  #     <% segments.with_item title: "Day", href: day_path, selected: true %>
  #     <% segments.with_item title: "Week", href: week_path %>
  #   <% end %>
  #
  # Switching always replaces the history entry: the back button leaves the
  # screen, it does not walk back through the segments.
  #
  # frame: names a <turbo-frame> on the page: switching then loads only that
  # frame from the item's href, so the screen and its segments stay put
  # instead of a new visit replacing the screen.
  #
  #   <%= render Bridgekit::Segments.new(label: "View", frame: "calendar") do |segments| %>
  #     ...
  #   <% end %>
  #   <%= turbo_frame_tag "calendar" do %>...<% end %>
  class Segments < Picker
    LIMIT = 3

    def self.bridge_controller
      "bridgekit--segments"
    end

    def initialize(frame: nil, **options)
      super(**options)
      @frame = frame.presence
    end

    def before_render
      limit = self.class::LIMIT
      raise ArgumentError, "#{self.class.name.demodulize} takes up to #{limit} items, got #{items.size}" if items.size > limit
    end

    private
      # A frame switch selects and keeps its URL by itself
      # (frame_segments_controller.js): a
      # Turbo action on a frame link would turn it into a full visit, which
      # Hotwire Native answers with a new screen.
      def item_action(_requested)
        :replace unless @frame
      end

      def item_options(options)
        return options unless @frame

        callers = options.fetch(:data, {}).to_h.transform_keys(&:to_sym)
        action = DataAttributes.join("bridgekit--frame-segments#select", callers[:action])
        options.merge(data: { turbo_frame: @frame }.merge(callers, action:))
      end

      def root_attributes
        return super unless @frame

        super.tap do |attributes|
          attributes[:data][:controller] = [ attributes[:data][:controller], "bridgekit--frame-segments" ].join(" ")
        end
      end
  end
end
