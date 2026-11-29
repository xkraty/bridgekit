module Bridgekit
  # The page's primary action as a native floating action button, above the
  # tab bar. Contract: docs/components/fab.md.
  #
  #   <%= render Bridgekit::Fab.new(title: "New booking", icon: "plus", href: new_booking_path) %>
  #
  # The link (or a button clicking click:) is the web fallback, styled by the
  # app through class: and friends; in a shell with the component it is
  # hidden and the native button clicks it. title: is the accessibility
  # label, and the visible label with extended: true.
  class Fab < ViewComponent::Base
    CONTROLLER = "bridgekit--fab"

    def initialize(title:, icon: nil, ios_icon: icon, android_icon: icon, extended: false, **item_options)
      raise ArgumentError, "Fab #{title.inspect} needs an icon (icon:, or ios_icon: and android_icon:)" if ios_icon.blank? || android_icon.blank?

      @item = Item.new(target: CONTROLLER, title:, ios_icon:, android_icon:, **item_options)
      @extended = extended
    end

    def call
      tag.div(data: { controller: CONTROLLER, bridge_extended: @extended.to_s }) do
        render(content? ? @item.with_content(content) : @item)
      end
    end
  end
end
