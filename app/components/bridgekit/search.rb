module Bridgekit
  # A native search bar in the navigation bar that drives the page's own
  # search form, like Contacts' or Mail's. Contract: docs/components/search.md.
  #
  #   <%= render Bridgekit::Search.new(frame: "people") do %>
  #     <%= form_with url: people_path, method: :get, role: "search" do |f| %>
  #       <%= f.search_field :q, value: @query, placeholder: "Name or phone" %>
  #     <% end %>
  #   <% end %>
  #   <%= turbo_frame_tag "people", target: "_top" do %> …the results… <% end %>
  #
  # The form is the search everywhere: the web keeps doing the searching. In
  # a shell with the component the form is hidden and the native bar types
  # into its field (the first search field, else the first visible one) and
  # submits it as you type. The bar's placeholder is the field's, so the
  # app's words, not bridgekit's.
  #
  # frame: names a <turbo-frame> holding the results: the apps load each
  # search into it, so the screen stays put and so does its search bar.
  # Without frame: each search submits the form, a visit (a new screen in the
  # apps); handle bridgekit--search:query yourself (preventDefault, then
  # filter in the page) for searching without the server.
  #
  # placement: :toolbar is a search button in the bottom toolbar, on an
  # iPhone with iOS 26 and a screen without a tab bar; elsewhere the search is
  # where it always is.
  class Search < ViewComponent::Base
    CONTROLLER = "bridgekit--search"
    PLACEMENTS = %i[title toolbar].freeze

    def initialize(frame: nil, delay: nil, placement: :title, **html_attributes)
      raise ArgumentError, "Search has no placement #{placement.inspect}" unless PLACEMENTS.include?(placement.to_sym)

      @placement = placement.to_sym
      @frame = frame
      @delay = delay
      @html_attributes = html_attributes
    end

    def call
      tag.div(content, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, frame: @frame, delay: @delay,
                                       placement: (@placement unless @placement == :title)))
    end
  end
end
