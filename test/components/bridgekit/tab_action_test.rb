require "test_helper"

module Bridgekit
  class TabActionTest < ViewComponent::TestCase
    test "renders the link the native button clicks inside the tab-action controller" do
      render_inline TabAction.new(title: "Assistant", icon: "sparkles", href: "/assistant", class: "round")

      assert_selector "div[data-controller='bridgekit--tab-action'] a.round[href='/assistant']", text: "Assistant"
      link = page.find("a.round")
      assert_equal "item", link["data-bridgekit--tab-action-target"]
      assert_equal "Assistant", link["data-bridge-title"]
      assert_equal "sparkles", link["data-bridge-ios-icon"]
      assert_equal "sparkles", link["data-bridge-android-icon"]
    end

    test "ios_tint: and ios_icon_size: ride on the wrapper" do
      render_inline TabAction.new(title: "Assistant", icon: "mark", href: "/assistant", ios_tint: "brand", ios_icon_size: 30)

      assert_selector "div[data-controller='bridgekit--tab-action'][data-bridge-ios-tint='brand'][data-bridge-ios-icon-size='30']"
    end

    test "without them the wrapper carries neither" do
      render_inline TabAction.new(title: "Assistant", icon: "mark", href: "/assistant")

      assert_no_selector "[data-bridge-ios-tint], [data-bridge-ios-icon-size]"
    end

    test "click: renders a button and per-platform icons" do
      render_inline TabAction.new(title: "Compose", ios_icon: "square.and.pencil", android_icon: "edit", click: "#compose")

      assert_selector "button[data-bridgekit--click-selector-value='#compose'][data-bridge-ios-icon='square.and.pencil'][data-bridge-android-icon='edit']"
    end

    test "a block is the web label" do
      render_inline(TabAction.new(title: "Assistant", icon: "mark", href: "/assistant", aria: { label: "Assistant" })) { "Λ" }

      assert_selector "a[data-bridge-title='Assistant'][aria-label='Assistant']", text: "Λ"
    end

    test "needs an icon on both platforms" do
      assert_raises(ArgumentError) { TabAction.new(title: "Assistant", href: "/assistant") }
      assert_raises(ArgumentError) { TabAction.new(title: "Assistant", ios_icon: "mark", href: "/assistant") }
    end
  end
end
