module Bridgekit
  # Swiping sideways between pages of the same kind: days, weeks, clients,
  # photos. In the apps the content follows the finger and the next page is
  # already there; browsers get links either side. Contract:
  # docs/components/pager.md.
  #
  #   <%= render Bridgekit::Pager.new(
  #         label: l(@day, format: :long),
  #         previous: day_path(@day - 1), previous_label: "Previous day",
  #         next: day_path(@day + 1), next_label: "Next day") do %>
  #     …the day…
  #   <% end %>
  #
  # The server says what is on either side of this page, so the pages can be
  # anything with an order. Leave out previous: or next: at an end: the
  # content resists the swipe and springs back.
  #
  # The content sits in a <turbo-frame>, and turning the page loads only that
  # frame from the neighbour's URL, so the screen, and anything above the
  # pager, stays put. Every page renders its own Pager with the same id:.
  # Links and forms in the content still go to the whole page.
  #
  # Each page turned plays haptic: (nil for none) in the apps.
  class Pager < ViewComponent::Base
    CONTROLLER = "bridgekit--pager"
    WEB_CONTROLLER = "bridgekit--pager-web"

    def initialize(label: nil, id: "pager", previous: nil, next: nil, previous_label: "Previous", next_label: "Next",
                   haptic: :selection, **html_attributes)
      @label = label
      @id = id
      @previous = previous.presence
      @next = binding.local_variable_get(:next).presence # next is a keyword
      @previous_label = previous_label
      @next_label = next_label
      @haptic = haptic
      @html_attributes = html_attributes
    end

    def call
      content_tag(:"turbo-frame", id: @id, target: "_top") do
        tag.div(safe_join([ nav, page ].compact), **@html_attributes.except(:data, :aria, :class),
                role: "group", class: [ "bridgekit-pager", @html_attributes[:class] ],
                aria: { label: @label }.compact.merge((@html_attributes[:aria] || {}).to_h), data:)
      end
    end

    private
      def nav
        links = [ link(:previous, @previous, @previous_label), link(:next, @next, @next_label) ].compact
        tag.div(safe_join(links), class: "bridgekit-pager__nav", data: { "#{CONTROLLER}-target": "nav" }) if links.any?
      end

      def link(side, href, label)
        return unless href

        tag.a(label, href:, rel: side == :previous ? "prev" : "next", class: "bridgekit-pager__link bridgekit-pager__link--#{side}",
              data: { "#{CONTROLLER}-target": side.to_s, turbo_action: "replace", action: "#{WEB_CONTROLLER}#turn" })
      end

      def page
        tag.div(content, class: "bridgekit-pager__page", data: { "#{CONTROLLER}-target": "page" })
      end

      def data
        data = DataAttributes.merge(@html_attributes[:data], controller: WEB_CONTROLLER)
        DataAttributes.merge(data, controller: CONTROLLER, haptic: @haptic&.to_s,
                                   action: "#{WEB_CONTROLLER}:failed->#{CONTROLLER}#failed")
      end
  end
end
