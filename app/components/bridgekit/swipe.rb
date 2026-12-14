module Bridgekit
  # Swipe actions on any content (a list row, a card), as iOS lists have
  # them. Contract: docs/components/swipe.md.
  #
  #   <%= render Bridgekit::Swipe.new do |swipe| %>
  #     <% swipe.with_leading_action label: "Book", href: new_booking_path(person), tone: :accent, full: true %>
  #     <% swipe.with_trailing_action label: "Call", href: "tel:#{person.phone}", tone: :info %>
  #     <% swipe.with_trailing_action label: "Delete", href: person_path(person), method: :delete, tone: :danger,
  #                            confirm: "Delete #{person.name}?" %>
  #     …the row…
  #   <% end %>
  #
  # Drag the content sideways and the actions underneath show. Let go past
  # half of them and they stay open; tap one, or tap the content (or anywhere
  # else) to close. Past all of them the content resists like a rubber band.
  # A leading action with full: runs on a long swipe: it stretches across and
  # runs when let go. Only a sideways drag is taken: up and down stays the
  # page's scroll, and a drag from the screen's left edge stays the back
  # gesture. One open at a time on the page.
  #
  # The rows and their actions are the server's, like the rest of the page:
  # changing them needs no app release. The apps add what makes it feel
  # native: a selection haptic as a swipe arms an action (haptic: nil for
  # none), and the native confirm dialog for an action's confirm:.
  #
  # Closed, the actions are inert, so keep them reachable elsewhere too (the
  # item's own page, a Bridgekit::Menu on long press) for keyboards and
  # screen readers. A block given to with_leading_action or with_trailing_action is the
  # action's icon, above its label.
  class Swipe < ViewComponent::Base
    CONTROLLER = "bridgekit--swipe"
    ARMED = "#{CONTROLLER}:armed".freeze
    GESTURE = "bridgekit--swipe-gesture"

    renders_many :leading_actions, ->(**options) { Action.new(**options) }
    renders_many :trailing_actions, ->(**options) { Action.new(**options) }

    def initialize(haptic: :selection, **html_attributes)
      @haptic = haptic
      @html_attributes = html_attributes
    end

    def call
      tag.div(**@html_attributes.except(:data, :class), class: [ "bridgekit-swipe", @html_attributes[:class] ], data:) do
        safe_join([
          tag.div(content, class: "bridgekit-swipe__surface", data: { "#{CONTROLLER}-target": "surface", action: surface_actions }),
          side(:leading, leading_actions),
          side(:trailing, trailing_actions)
        ].compact)
      end
    end

    private
      def side(edge, actions)
        return if actions.empty?

        tag.div(safe_join(actions), class: "bridgekit-swipe__side bridgekit-swipe__side--#{edge}", inert: true,
                data: { "#{CONTROLLER}-target": edge.to_s })
      end

      def data
        data = DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER,
                                    action: "#{CONTROLLER}:opened@window->#{CONTROLLER}#closeUnlessMine")
        # A swipe to the right is the row's, not iOS 26's back swipe.
        data = DataAttributes.merge(data, controller: GESTURE) if leading_actions.any?
        @haptic ? Haptic.data(@haptic, on: ARMED, data:) : data
      end

      def surface_actions
        %w[down move up cancel].map { |event| "pointer#{event}->#{CONTROLLER}##{event}" }
          .push("click->#{CONTROLLER}#swallow:capture").join(" ")
      end
  end
end
