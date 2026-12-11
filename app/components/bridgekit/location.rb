module Bridgekit
  # A button that asks for the phone's current position once and fills form
  # fields with it: a check-in, an address form's "Use my location".
  # Contract: docs/components/location.md.
  #
  #   <%= render Bridgekit::Location.new(label: "Use my location",
  #         fields: { latitude: "#place_latitude", longitude: "#place_longitude" }) %>
  #
  # fields: maps latitude, longitude and accuracy (metres) to CSS selectors,
  # looked up inside the button's form first; with none, listen for
  # bridgekit--location:located. precise: false asks for an approximate
  # position (a few kilometres). Asks for "while using the app" permission
  # the first time. Hidden in browsers and in app builds without the native
  # half.
  class Location < ViewComponent::Base
    CONTROLLER = "bridgekit--location"
    FIELDS = %i[latitude longitude accuracy].freeze

    def initialize(label: nil, fields: {}, precise: true, **html_attributes)
      unknown = fields.keys.map(&:to_sym) - FIELDS
      raise ArgumentError, "Unknown location fields: #{unknown.join(", ")} (known: #{FIELDS.join(", ")})" if unknown.any?

      @label, @fields, @precise = label, fields, precise
      @html_attributes = html_attributes
    end

    def call
      tag.button(type: "button", **@html_attributes.except(:data), data:) { content.presence || @label }
    end

    private
      def data
        DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, action: "#{CONTROLLER}#locate",
                             fields: @fields.presence&.to_h&.to_json, precise: (false unless @precise))
      end
  end
end
