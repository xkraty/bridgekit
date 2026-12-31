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
  # A link elsewhere on the page, such as a day in a week above the pager,
  # jumps to any page with Pager.show; position: says which way it slides.
  #
  #   <%= link_to date.day, day_path(date), data: Bridgekit::Pager.show %>
  #
  # Pulling past the end of the page can lead somewhere too, such as the same
  # day of the next person. with_above and with_below say where; without
  # them the page scrolls as ever.
  #
  #   <%= render Bridgekit::Pager.new(…) do |pager| %>
  #     <% pager.with_below label: "Luis", detail: "3 bookings", href: day_path(@day, person: luis) %>
  #
  # When its records change, a Turbo page refresh (broadcasts_refreshes) loads
  # the page that shows again, in place, and those the apps have ready.
  #
  # Each page turned plays haptic: (nil for none) in the apps.
  class Pager < ViewComponent::Base
    CONTROLLER = "bridgekit--pager"
    WEB_CONTROLLER = "bridgekit--pager-web"

    # The page past the top, and the one past the bottom. A nil href: is none.
    renders_one :above, ->(label:, href:, detail: nil) { pull_link(:above, href, label, detail) }
    renders_one :below, ->(label:, href:, detail: nil) { pull_link(:below, href, label, detail) }

    # data: for a link that shows its page in the pager id:, or, with url:,
    # for a field that picks one (a date): {value} in it becomes the field's.
    def self.show(id: "pager", url: nil, data: nil)
      (data || {}).to_h.merge({ bridgekit_pager_show: id, bridgekit_pager_url: url&.gsub(/%7Bvalue%7D/i, "{value}") }.compact)
    end

    def initialize(label: nil, id: "pager", position: nil, previous: nil, next: nil, previous_label: "Previous", next_label: "Next",
                   pull_label: "Keep pulling for", release_label: "Let go for", haptic: :selection, **html_attributes)
      @label = label
      @id = id
      @position = position
      @previous = previous.presence
      @next = binding.local_variable_get(:next).presence # next is a keyword
      @previous_label = previous_label
      @next_label = next_label
      @pull_label = pull_label
      @release_label = release_label
      @haptic = haptic
      @html_attributes = html_attributes
    end

    def call
      content_tag(:"turbo-frame", id: @id, target: "_top") do
        body = page # first: the block says what is above and below
        tag.div(safe_join([ nav, body ].compact), **@html_attributes.except(:data, :aria, :class),
                role: "group", class: [ "bridgekit-pager", @html_attributes[:class] ],
                aria: { label: @label }.compact.merge((@html_attributes[:aria] || {}).to_h), data:)
      end
    end

    private
      def nav
        links = [ link(:previous, @previous, @previous_label), above&.to_s.presence, below&.to_s.presence, link(:next, @next, @next_label) ].compact
        tag.div(safe_join(links), class: "bridgekit-pager__nav", data: { "#{CONTROLLER}-target": "nav" }) if links.any?
      end

      def link(side, href, label)
        return unless href

        tag.a(label, href:, rel: side == :previous ? "prev" : "next", class: "bridgekit-pager__link bridgekit-pager__link--#{side}",
              data: { "#{CONTROLLER}-target": side.to_s, turbo_action: "replace", action: "#{WEB_CONTROLLER}#turn" })
      end

      def pull_link(side, href, label, detail)
        return if href.blank?

        tag.a(label, href:, class: "bridgekit-pager__link bridgekit-pager__link--#{side}",
              data: { "#{CONTROLLER}-target": side.to_s, detail: detail.presence, turbo_action: "replace",
                      action: "#{WEB_CONTROLLER}#turn", "#{WEB_CONTROLLER}-fresh-param": true }.compact)
      end

      def page
        tag.div(content, class: "bridgekit-pager__page", data: { "#{CONTROLLER}-target": "page" })
      end

      def pull_labels
        above.to_s.present? || below.to_s.present? ? { pull: @pull_label, release: @release_label } : {}
      end

      def data
        # Inside a Segments frame that swipes, the swipe is the pager's.
        data = DataAttributes.merge({ swipe: "off" }.merge(@html_attributes[:data].to_h), controller: WEB_CONTROLLER)
        DataAttributes.merge(data, controller: CONTROLLER, haptic: @haptic&.to_s, position: @position, **pull_labels,
                                   action: "#{WEB_CONTROLLER}:turning->#{CONTROLLER}#turning #{WEB_CONTROLLER}:refreshing->#{CONTROLLER}#refreshing " \
                                           "#{WEB_CONTROLLER}:failed->#{CONTROLLER}#failed")
      end
  end
end
