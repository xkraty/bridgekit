module Bridgekit
  # A button that opens the system contact picker and fills form fields with
  # the contact picked. Contract: docs/components/contact-picker.md.
  #
  #   <%= render Bridgekit::ContactPicker.new(label: "Elegir de mis contactos",
  #         fields: { name: "#customer_name", phone: "#customer_phone", email: "#customer_email" }) %>
  #
  # fields: maps a contact field (name, given_name, family_name, phone,
  # email) to a CSS selector, looked up inside the button's form first. A
  # block is the button's content, instead of label:.
  #
  # There is no web version: the button is hidden in browsers and in app
  # builds without the native half (bridgekit.css), so a form must work
  # without it.
  class ContactPicker < ViewComponent::Base
    FIELDS = %i[name given_name family_name phone email].freeze
    CONTROLLER = "bridgekit--contact-picker"

    def initialize(fields:, label: nil, **html_attributes)
      unknown = fields.keys.map(&:to_sym) - FIELDS
      raise ArgumentError, "Unknown contact fields: #{unknown.join(", ")} (known: #{FIELDS.join(", ")})" if unknown.any?
      raise ArgumentError, "ContactPicker needs at least one field" if fields.empty?

      @fields, @label = fields, label
      @html_attributes = html_attributes
    end

    def call
      tag.button(type: "button", **attributes) { content.presence || @label }
    end

    private
      def attributes
        data = @html_attributes.fetch(:data, {})

        @html_attributes.merge(
          data: data.merge(
            controller: [ CONTROLLER, data[:controller] ].compact.join(" "),
            action: [ "#{CONTROLLER}#pick", data[:action] ].compact.join(" "),
            "#{CONTROLLER}-fields-value": @fields.to_h { |field, selector| [ field.to_s.camelize(:lower), selector ] }.to_json
          )
        )
      end
  end
end
