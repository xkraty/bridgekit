module Bridgekit
  # A button that offers to save a person or a business to the phone's
  # address book: the system's new-contact card, filled in, which the
  # person can edit before saving. Contract: docs/components/add-contact.md.
  #
  #   <%= render Bridgekit::AddContact.new(label: "Add to contacts", class: "btn",
  #         contact: { given_name: @client.first_name, family_name: @client.last_name,
  #                    phone: @client.phone, email: @client.email, note: "Client since 2024" }) %>
  #
  # contact: takes given_name, family_name, organization, job_title, phone
  # and email (a string or an array), url, note and address (a hash of
  # street, city, postal_code, region, country). In browsers it is a link
  # that downloads the same contact as a vCard (.vcf).
  class AddContact < ViewComponent::Base
    CONTROLLER = "bridgekit--add-contact"
    FIELDS = %i[given_name family_name organization job_title phone email url note address].freeze
    ADDRESS = %i[street city postal_code region country].freeze

    def initialize(contact:, label: nil, filename: nil, **html_attributes)
      contact = contact.to_h.symbolize_keys
      unknown = contact.keys - FIELDS
      raise ArgumentError, "Unknown contact fields: #{unknown.join(", ")} (known: #{FIELDS.join(", ")})" if unknown.any?

      @contact, @label, @filename = contact, label, filename
      @html_attributes = html_attributes
    end

    def call
      tag.a(href: "data:text/vcard;charset=utf-8,#{ERB::Util.url_encode(vcard)}", download: filename,
            **@html_attributes.except(:data), data:) { content.presence || @label }
    end

    # The contact as the messages carry it: camelCase, phones and emails as
    # arrays, blanks left out.
    def payload
      address = @contact[:address].to_h.symbolize_keys.slice(*ADDRESS).transform_values(&:to_s).compact_blank
      {
        givenName: @contact[:given_name], familyName: @contact[:family_name],
        organization: @contact[:organization], jobTitle: @contact[:job_title],
        phones: Array(@contact[:phone]).compact_blank, emails: Array(@contact[:email]).compact_blank,
        url: @contact[:url], note: @contact[:note],
        address: address.presence&.transform_keys { |key| key.to_s.camelize(:lower) }
      }.transform_values { |value| value.is_a?(String) ? value.strip.presence : value }.compact_blank
    end

    # vCard 3.0, which iOS, Android and desktop address books all read.
    def vcard
      contact = payload
      address = contact[:address] || {}
      lines = [ "BEGIN:VCARD", "VERSION:3.0",
                "N:#{escape(contact[:familyName])};#{escape(contact[:givenName])};;;",
                "FN:#{escape(full_name(contact))}" ]
      lines << "ORG:#{escape(contact[:organization])}" if contact[:organization]
      lines << "TITLE:#{escape(contact[:jobTitle])}" if contact[:jobTitle]
      contact.fetch(:phones, []).each { |phone| lines << "TEL;TYPE=CELL:#{escape(phone)}" }
      contact.fetch(:emails, []).each { |email| lines << "EMAIL;TYPE=INTERNET:#{escape(email)}" }
      lines << "URL:#{escape(contact[:url])}" if contact[:url]
      if address.any?
        lines << "ADR;TYPE=WORK:;;#{%w[street city region postalCode country].map { |key| escape(address[key]) }.join(";")}"
      end
      lines << "NOTE:#{escape(contact[:note])}" if contact[:note]
      (lines << "END:VCARD").join("\r\n") + "\r\n"
    end

    private
      def data
        DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, action: "#{CONTROLLER}#add",
                                                      contact: payload.to_json)
      end

      def full_name(contact)
        [ contact[:givenName], contact[:familyName] ].compact.join(" ").presence || contact[:organization].to_s
      end

      def filename
        @filename || "#{full_name(payload).parameterize.presence || "contact"}.vcf"
      end

      def escape(value)
        value.to_s.gsub("\\", "\\\\\\\\").gsub("\n", "\\n").gsub(/([,;])/, "\\\\\\1")
      end
  end
end
