module Bridgekit
  class NavButtons
    # A nav-bar button that opens a native menu of items: NavButtons#with_menu.
    #
    #   <% bar.with_menu title: "Actions" do |menu| %>
    #     <% menu.with_item title: "Edit", href: edit_booking_path(@booking), icon: "pencil" %>
    #     <% menu.with_item title: "Cancel booking", click: "#cancel-booking", destructive: true %>
    #   <% end %>
    #
    # In browsers it's a <details> disclosure: the <summary> is the button and
    # the items are the links and buttons it opens. In a shell the button is
    # a native one (an ellipsis unless icon: says otherwise, title: as its
    # label) and the chosen item's element is clicked.
    class Menu < ViewComponent::Base
      ITEM_TARGET = "bridgekit--nav-button-menu"
      IOS_ICON = "ellipsis"
      ANDROID_ICON = "bridgekit_more_vert"

      renders_many :items, ->(**options) { Item.new(target: ITEM_TARGET, **options) }

      def initialize(target:, title:, side:, icon: nil, ios_icon: icon || IOS_ICON, android_icon: icon || ANDROID_ICON,
                     color: nil, **html_attributes)
        @target, @title, @side = target, title, side
        @ios_icon, @android_icon, @color = ios_icon, android_icon, color.presence
        @html_attributes = html_attributes
      end

      def call
        content # runs the block, which adds the items
        raise ArgumentError, "The #{@title.inspect} menu needs items (menu.with_item)" unless items?

        tag.details(**@html_attributes, data: (@html_attributes[:data] || {}).to_h.merge(bridge_data)) do
          tag.summary(@title) + tag.div(safe_join(items))
        end
      end

      private
        def bridge_data
          {
            "#{@target}-target": "item",
            bridge_title: @title,
            bridge_ios_icon: @ios_icon,
            bridge_android_icon: @android_icon,
            bridge_side: @side.to_s,
            bridge_menu: "true",
            bridge_color: @color
          }.compact
        end
    end
  end
end
