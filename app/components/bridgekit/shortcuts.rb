module Bridgekit
  # Sets the app icon's quick actions (a long press on the home screen) from
  # the page: "New booking", "Today". Render it on a page every signed-in
  # person sees, and with no items on sign-out to clear them. Contract:
  # docs/components/shortcuts.md.
  #
  #   <%= render Bridgekit::Shortcuts.new(items: [
  #         { title: "New booking", href: new_booking_path, icon: "plus" },
  #         { title: "Today", href: agenda_path(date: :today), icon: "calendar" }
  #       ]) if authenticated? %>
  #   <%= render Bridgekit::Shortcuts.new(items: []) %>   on the signed-out page
  #
  # Each item: title:, href: (on the app's own site), subtitle:, icon: (an
  # app asset, else an SF Symbol; a Material symbol name on Android). At most
  # four. The app routes a tapped one (see the docs). Renders an empty,
  # hidden element.
  class Shortcuts < ViewComponent::Base
    CONTROLLER = "bridgekit--shortcuts"
    MAX = 4

    def initialize(items:, **html_attributes)
      items = Array(items).map { |item| item.to_h.symbolize_keys }
      raise ArgumentError, "Shortcuts shows at most #{MAX} items" if items.size > MAX
      raise ArgumentError, "Each shortcut needs a title: and an href:" if items.any? { |item| item[:title].blank? || item[:href].blank? }

      @items = items.map { |item| item.slice(:title, :href, :subtitle, :icon).compact_blank }
      @html_attributes = html_attributes
    end

    def call
      tag.div(hidden: true, **@html_attributes.except(:data),
              data: DataAttributes.merge(@html_attributes[:data], controller: CONTROLLER, items: @items.to_json))
    end
  end
end
