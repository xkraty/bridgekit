module Bridgekit
  # The element that reads the phone's address book for the page, with the
  # person's permission. Contract: docs/components/contacts.md.
  #
  #   <%= render Bridgekit::Contacts.new(data: { action: "bridgekit--contacts:loaded->import#show" }) do %>
  #     … the page's own checklist, empty until the contacts arrive …
  #   <% end %>
  #
  # It reads when it connects; read: false waits for a bridgekit--contacts#read
  # action instead. The result arrives as bridgekit--contacts:loaded (or
  # :denied) on this element, and its status (loading, authorized, limited,
  # denied) as data-bridgekit--contacts-status-value for CSS.
  #
  # Hidden in browsers and in app builds without the native half.
  class Contacts < ViewComponent::Base
    CONTROLLER = "bridgekit--contacts"

    def initialize(read: true, tag: :div, **html_attributes)
      @read, @tag = read, tag
      @html_attributes = html_attributes
    end

    def call
      content_tag(@tag, content, **attributes)
    end

    private
      def attributes
        data = @html_attributes.fetch(:data, {})

        @html_attributes.merge(
          data: data.merge(
            controller: [ CONTROLLER, data[:controller] ].compact.join(" "),
            "#{CONTROLLER}-read-value": @read.to_s
          )
        )
      end
  end
end
