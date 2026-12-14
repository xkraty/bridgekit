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
  # viewfinder: shapes the frame the camera shows to aim with:
  # { aspect: 2, width: 300, radius: 12, color: "#34c759", dim: 0.6,
  # hint: "Point at the ticket's QR code" }, any of them; false for no frame
  # (codes read anywhere). See VIEWFINDER for what each takes.
  #
  # There is no web version: the button is hidden in browsers and in app
  # builds without the native half (bridgekit.css).
  class Scan < ViewComponent::Base
    FORMATS = %i[qr aztec datamatrix pdf417 ean13 ean8 upce code128 code39 code93 codabar itf].freeze
    CONTROLLER = "bridgekit--scan"
    # The viewfinder's options: aspect (width / height, 0.2–5; square for
    # 2D codes and wide for barcodes when left out), width (points or dp, 80–400),
    # radius (points or dp, 0–40), color (#rgb or #rrggbb, the corner marks),
    # dim (0–1, how dark the camera around it is), hint (a line under it).
    VIEWFINDER = %i[aspect width radius color dim hint].freeze

    def initialize(label: nil, field: nil, formats: nil, submit: false, visit: false, viewfinder: true, **html_attributes)
      formats = Array(formats).map(&:to_sym)
      unknown = formats - FORMATS
      raise ArgumentError, "Unknown barcode formats: #{unknown.join(", ")} (known: #{FORMATS.join(", ")})" if unknown.any?

      @label, @field, @formats, @submit, @visit = label, field, formats, submit, visit
      @viewfinder = viewfinder_value(viewfinder)
      @html_attributes = html_attributes
    end

    def call
      tag.button(type: "button", **@html_attributes.except(:data), data:) { content.presence || @label }
    end

    private
      def data
        DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, action: "#{CONTROLLER}#scan",
                             field: @field, formats: @formats.presence&.to_json,
                             submit: @submit || nil, visit: @visit || nil, viewfinder: @viewfinder)
      end

      # nil for the default frame, "false" for none, else the options as JSON.
      def viewfinder_value(viewfinder)
        return if viewfinder == true || viewfinder.nil?
        return "false" if viewfinder == false
        raise ArgumentError, "viewfinder: takes true, false or a hash" unless viewfinder.respond_to?(:to_h)

        options = viewfinder.to_h.symbolize_keys
        unknown = options.keys - VIEWFINDER
        raise ArgumentError, "Unknown viewfinder options: #{unknown.join(", ")} (known: #{VIEWFINDER.join(", ")})" if unknown.any?
        if options[:color] && !options[:color].to_s.match?(/\A#(\h{3}|\h{6})\z/)
          raise ArgumentError, "viewfinder color: is #rgb or #rrggbb, not #{options[:color].inspect}"
        end

        options.compact.to_json unless options.compact.empty?
      end
  end
end
