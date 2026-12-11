module Bridgekit
  # A button that opens the system's document scanner (edges found,
  # perspective fixed, several pages) and puts the scan into a file input,
  # as one PDF or as JPEGs. Contract: docs/components/document-scan.md.
  #
  #   <%= form.file_field :receipt, accept: "application/pdf,image/*" %>
  #   <%= render Bridgekit::DocumentScan.new(label: "Scan receipt", input: "#expense_receipt", filename: "receipt") %>
  #
  # input: is a CSS selector, looked up inside the button's form first; all
  # files go in if it is multiple, else the first. format: :pdf (default) or
  # :jpeg, one file per page. Hidden in browsers and in app builds without
  # the native half: the file input stays for those.
  class DocumentScan < ViewComponent::Base
    CONTROLLER = "bridgekit--document-scan"
    FORMATS = %i[pdf jpeg].freeze

    def initialize(label: nil, input: nil, format: :pdf, filename: nil, **html_attributes)
      raise ArgumentError, "DocumentScan format is :pdf or :jpeg, not #{format.inspect}" unless FORMATS.include?(format.to_sym)

      @label, @input, @format, @filename = label, input, format.to_sym, filename
      @html_attributes = html_attributes
    end

    def call
      tag.button(type: "button", **@html_attributes.except(:data), data:) { content.presence || @label }
    end

    private
      def data
        DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, action: "#{CONTROLLER}#scan",
                             input: @input, format: (@format.to_s unless @format == :pdf), filename: @filename)
      end
  end
end
