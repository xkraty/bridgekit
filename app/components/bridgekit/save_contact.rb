module Bridgekit
  # Saves a contact to the phone's address book without a screen, as soon as
  # the page shows it, unless the phone already has its number. For an app
  # whose user agreed to it. Contract: docs/components/save-contact.md.
  #
  #   <%= render Bridgekit::SaveContact.new(contact: { given_name: "Rita", phone: "+34600123456" }) %>
  #
  # Without a contact it saves nothing, and only asks for permission, from a
  # control inside it (a "save my customers to this phone" switch):
  #
  #   <%= render Bridgekit::SaveContact.new(data: { action: "bridgekit--save-contact:access->switch#set" }) do %>
  #     <%= button_tag "Turn on", type: :button, data: Bridgekit::SaveContact.ask_data %>
  #   <% end %>
  #
  # contact: takes the same fields as Bridgekit::AddContact, and needs a
  # phone. Hidden in browsers and in app builds without the native half.
  class SaveContact < ViewComponent::Base
    CONTROLLER = "bridgekit--save-contact"

    # The data: hash for a control inside the element that asks for permission.
    def self.ask_data(data: nil)
      data = (data || {}).to_h
      data.merge(action: DataAttributes.join("click->#{CONTROLLER}#ask", data[:action]))
    end

    def initialize(contact: nil, tag: :div, **html_attributes)
      @contact = AddContact.new(contact:).payload if contact
      raise ArgumentError, "A contact to save needs a phone" if @contact && @contact[:phones].blank?

      @tag = tag
      @html_attributes = html_attributes
    end

    def call
      content_tag(@tag, content, hidden: content.blank? || nil, **@html_attributes.except(:data), data:)
    end

    private
      def data
        own = @html_attributes[:data]
        # A contact is saved once: Turbo's cached copy of the page goes without it.
        DataAttributes.merge(own, controller: CONTROLLER, contact: @contact&.to_json)
                      .merge(bridgekit_requires: DataAttributes.join("save-contact", own&.dig(:bridgekit_requires)))
                      .merge(@contact ? { turbo_temporary: true } : {})
      end
  end
end
