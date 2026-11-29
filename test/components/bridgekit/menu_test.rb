require "test_helper"

module Bridgekit
  class MenuTest < ViewComponent::TestCase
    test "with a trigger it renders a details disclosure the menu controller owns" do
      render_inline(Menu.new(title: "10:30 Haircut")) do |menu|
        menu.with_trigger(class: "pill", aria: { label: "Actions" }) { "⋯" }
        menu.with_item title: "Move", href: "/bookings/1/edit", icon: "calendar"
        menu.with_item title: "Cancel booking", click: "#cancel", destructive: true
      end

      assert_selector "details[data-controller='bridgekit--menu'][data-bridge-title='10:30 Haircut']"
      assert_selector "details > summary.pill[aria-label='Actions'][data-bridgekit--menu-target='trigger']", text: "⋯"
      assert_selector "details > nav[data-bridgekit--menu-target='list'] a[data-bridgekit--menu-target='item'][data-bridge-ios-icon='calendar']", visible: :all
      assert_selector "nav button[data-bridge-destructive='true']", visible: :all
    end

    test "with an anchor it renders the items as a nav for browsers" do
      render_inline(Menu.new(anchor: "#booking_12", on: :long_press, cancel: "Close")) do |menu|
        menu.with_item title: "Move", href: "/bookings/12/edit"
      end

      assert_selector "div[data-controller='bridgekit--menu'][data-bridgekit--menu-anchor-value='#booking_12'][data-bridgekit--menu-on-value='long-press'][data-bridge-cancel='Close'] > nav a"
      assert_no_selector "details"
    end

    test "a tap menu leaves on: out" do
      render_inline(Menu.new(anchor: "#row")) { |menu| menu.with_item title: "Move", href: "/" }

      assert_no_selector "[data-bridgekit--menu-on-value]"
    end

    test "renders nothing without items" do
      render_inline(Menu.new(anchor: "#row"))

      assert_no_selector "div"
    end

    test "needs exactly one of a trigger and an anchor" do
      assert_raises(ArgumentError) { render_inline(Menu.new) { |menu| menu.with_item title: "Move", href: "/" } }
      assert_raises(ArgumentError) do
        render_inline(Menu.new(anchor: "#row")) do |menu|
          menu.with_trigger { "⋯" }
          menu.with_item title: "Move", href: "/"
        end
      end
    end

    test "rejects an unknown on:" do
      assert_raises(ArgumentError) { Menu.new(anchor: "#row", on: :hover) }
    end
  end
end
