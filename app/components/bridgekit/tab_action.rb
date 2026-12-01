module Bridgekit
  # The app's one special action as the round button iOS 26 draws apart,
  # beside the floating tab bar (where Music and the App Store keep Search).
  # Contract: docs/components/tab-action.md.
  #
  #   <%= render Bridgekit::TabAction.new(title: "Assistant", icon: "sparkles", href: assistant_path) %>
  #
  # Where the phone can't draw that button (iOS before 26, a screen without
  # a tab bar, Android) it draws the fab instead. The link (or a button
  # clicking click:) is the web fallback, styled by the app through class:
  # and friends; in a shell with the component it is hidden and the native
  # button clicks it. title: is the accessibility label.
  #
  # ios_tint: names a colour in the app's asset catalog (a colour set, so it
  # can differ by day and night): the icon is drawn in it, as is, instead of
  # in the tab bar's tint. ios_icon_size: draws the icon that many points
  # tall, for a mark bigger than a tab's icon.
  class TabAction < ViewComponent::Base
    CONTROLLER = "bridgekit--tab-action"

    def initialize(title:, icon: nil, ios_icon: icon, android_icon: icon, ios_tint: nil, ios_icon_size: nil, **item_options)
      raise ArgumentError, "TabAction #{title.inspect} needs an icon (icon:, or ios_icon: and android_icon:)" if ios_icon.blank? || android_icon.blank?

      @item = Item.new(target: CONTROLLER, title:, ios_icon:, android_icon:, **item_options)
      @ios_tint = ios_tint
      @ios_icon_size = ios_icon_size
    end

    def call
      tag.div(data: { controller: CONTROLLER, bridge_ios_tint: @ios_tint, bridge_ios_icon_size: @ios_icon_size }) do
        render(content? ? @item.with_content(content) : @item)
      end
    end
  end
end
