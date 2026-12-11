module Bridgekit
  # A link to a place that opens in the person's maps app: Apple Maps,
  # Google Maps or Waze, whichever are installed, with a choice when there
  # are several. Contract: docs/components/maps.md.
  #
  #   <%= render Bridgekit::MapsLink.new(address: @salon.address, name: @salon.name) do %>
  #     <%= @salon.address %>
  #   <% end %>
  #   <%= render Bridgekit::MapsLink.new(latitude: 28.1235, longitude: -15.4363, name: "Salon", directions: true,
  #         label: "Directions", class: "btn") %>
  #
  # Give an address:, or latitude: and longitude: (name: labels the pin).
  # directions: true opens a route from where the person is. In browsers it
  # is a link to Google Maps, which works everywhere.
  class MapsLink < ViewComponent::Base
    CONTROLLER = "bridgekit--maps"

    def initialize(address: nil, latitude: nil, longitude: nil, name: nil, directions: false, label: nil, **html_attributes)
      if address.blank? && (latitude.nil? || longitude.nil?)
        raise ArgumentError, "MapsLink needs an address: or both latitude: and longitude:"
      end

      @address, @latitude, @longitude, @name = address.presence, latitude, longitude, name.presence
      @directions, @label = directions, label
      @html_attributes = html_attributes
    end

    def call
      tag.a(href: web_url, target: "_blank", rel: "noopener", **@html_attributes.except(:data), data:) do
        content.presence || @label || @name || @address
      end
    end

    # What the native half opens: the place as the messages carry it.
    def place
      { address: @address, latitude: @latitude&.to_f, longitude: @longitude&.to_f, name: @name, directions: @directions || nil }.compact
    end

    # Google Maps' cross-platform URL.
    def web_url
      query = @latitude && @longitude ? "#{@latitude},#{@longitude}" : [ @name, @address ].compact.join(", ")
      if @directions
        "https://www.google.com/maps/dir/?#{{ api: 1, destination: query }.to_query}"
      else
        "https://www.google.com/maps/search/?#{{ api: 1, query: query }.to_query}"
      end
    end

    private
      def data
        DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, action: "#{CONTROLLER}#open", place: place.to_json)
      end
  end
end
