require "test_helper"

module Bridgekit
  class FabTest < ViewComponent::TestCase
    test "renders the link the native button clicks inside the fab controller" do
      render_inline Fab.new(title: "New booking", icon: "plus", href: "/bookings/new", class: "fab")

      assert_selector "div[data-controller='bridgekit--fab'][data-bridge-extended='false'] a.fab[href='/bookings/new']", text: "New booking"
      link = page.find("a.fab")
      assert_equal "item", link["data-bridgekit--fab-target"]
      assert_equal "New booking", link["data-bridge-title"]
      assert_equal "plus", link["data-bridge-ios-icon"]
      assert_equal "plus", link["data-bridge-android-icon"]
    end

    test "extended: shows the title on the native button" do
      render_inline Fab.new(title: "New", icon: "plus", href: "/new", extended: true)

      assert_selector "div[data-bridge-extended='true']"
    end

    test "click: renders a button and per-platform icons" do
      render_inline Fab.new(title: "Compose", ios_icon: "square.and.pencil", android_icon: "edit", click: "#compose")

      assert_selector "button[data-bridgekit--click-selector-value='#compose'][data-bridge-ios-icon='square.and.pencil'][data-bridge-android-icon='edit']"
    end

    test "a block is the web label" do
      render_inline(Fab.new(title: "New", icon: "plus", href: "/new")) { "+" }

      assert_selector "a[data-bridge-title='New']", text: "+"
    end

    test "needs an icon on both platforms" do
      assert_raises(ArgumentError) { Fab.new(title: "New", href: "/new") }
      assert_raises(ArgumentError) { Fab.new(title: "New", ios_icon: "plus", href: "/new") }
    end
  end
end
