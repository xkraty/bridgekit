module Bridgekit
  # A button that opens the camera to read a QR code or a barcode. The value
  # fills a field, and can submit the form or visit the URL the code holds.
  # Contract: docs/components/scan.md.
  #
  #   <%= render Bridgekit::Scan.new(label: "Scan ticket", field: "#ticket_code", submit: true) %>
  #   <%= render Bridgekit::Scan.new(label: "Scan", formats: %i[ean13 ean8 upce], field: "#product_barcode") %>
  #   <%= render Bridgekit::Scan.new(label: "Scan a QR code", visit: true) %>
  #
  # field: is a CSS selector, looked up inside the button's form first.
  # formats: narrows what is read (every format when left out). visit: goes
  # to the code's URL when it is on the app's own origin. A block is the
  # button's content, instead of label:.
  #
  # There is no web version: the button is hidden in browsers and in app
  # builds without the native half (bridgekit.css).
  class Scan < ViewComponent::Base
    FORMATS = %i[qr aztec datamatrix pdf417 ean13 ean8 upce code128 code39 code93 codabar itf].freeze
    CONTROLLER = "bridgekit--scan"

    def initialize(label: nil, field: nil, formats: nil, submit: false, visit: false, **html_attributes)
      formats = Array(formats).map(&:to_sym)
      unknown = formats - FORMATS
      raise ArgumentError, "Unknown barcode formats: #{unknown.join(", ")} (known: #{FORMATS.join(", ")})" if unknown.any?

      @label, @field, @formats, @submit, @visit = label, field, formats, submit, visit
      @html_attributes = html_attributes
    end

    def call
      tag.button(type: "button", **@html_attributes.except(:data), data:) { content.presence || @label }
    end

    private
      def data
        DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, action: "#{CONTROLLER}#scan",
                             field: @field, formats: @formats.presence&.to_json,
                             submit: @submit || nil, visit: @visit || nil)
      end
  end
end
