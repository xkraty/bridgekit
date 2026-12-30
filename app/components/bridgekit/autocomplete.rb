module Bridgekit
  # A form field that picks one of many: a button that opens a sheet with a
  # search field and a list, and writes the choice into a hidden input. In the
  # apps the sheet is native; browsers, and app builds without the component,
  # get a <dialog> of the page. Contract: docs/components/autocomplete.md.
  #
  #   <%= render Bridgekit::Autocomplete.new(name: "contact[invited_by_id]", value: @coach&.id, text: @coach&.name,
  #         url: people_path(format: :json), title: "Invited by", placeholder: "Search by name",
  #         none: "Nobody", blank: "—", class: "row") do |field| %>
  #     <span>Invited by</span> <%= field.text_tag %>
  #   <% end %>
  #
  # The options come from url: (JSON, asked with q= as the person types) or
  # options: (an array of the same hashes, searched in the page). Each has a
  # value and a title, and may have a subtitle, an image (a URL) or initials
  # with a color, and an icon.
  #
  # The block is the button's content; text_tag is the part of it that shows
  # the choice. The other HTML attributes go on the button.
  class Autocomplete < ViewComponent::Base
    CONTROLLER = "bridgekit--autocomplete"
    WEB_CONTROLLER = "bridgekit--autocomplete-web"

    # value:, text: the choice the form starts with, and what the button shows for it.
    # none: the first row, which clears the field; without it a choice can only be changed.
    # blank: what the button shows with nothing chosen.
    # empty: shown when nothing matches ("%{query}" is what was typed); error: when url: can't be loaded.
    def initialize(name:, title:, url: nil, options: nil, value: nil, text: nil, none: nil, blank: none, id: nil,
                   placeholder: "Search", empty: "No results", error: "Couldn’t load the list", cancel: "Cancel",
                   delay: 250, **html_attributes)
      raise ArgumentError, "Autocomplete needs exactly one of url: or options:" unless url.nil? ^ options.nil?

      @name, @title, @value, @text, @blank, @cancel, @placeholder = name, title, value, text, blank, cancel, placeholder
      @id = id || name.to_s.parameterize(separator: "_")
      @config = { url:, options:, title:, placeholder:, none:, blank:, empty:, error:, delay: }.compact
      @html_attributes = html_attributes
    end

    # The element that shows the choice, kept up to date by the controllers.
    def text_tag(**attributes)
      tag.span(@text.presence || @blank, **attributes,
               data: (attributes[:data] || {}).to_h.merge("#{CONTROLLER}-target": "text"))
    end

    private
      def button_attributes
        data = (@html_attributes[:data] || {}).to_h
        # The native half first: where the app has it, it stops the click
        # before the web half sees it.
        action = DataAttributes.join("click->#{CONTROLLER}#open", "click->#{WEB_CONTROLLER}#open", data[:action])

        @html_attributes.merge(
          aria: { haspopup: "dialog" }.merge((@html_attributes[:aria] || {}).to_h),
          data: data.merge(action:, "#{CONTROLLER}-target": "button")
        )
      end
  end
end
