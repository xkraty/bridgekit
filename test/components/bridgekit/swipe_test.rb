require "test_helper"

module Bridgekit
  class SwipeTest < ViewComponent::TestCase
    test "the content is the surface, with the actions on their sides, inert while closed" do
      render_swipe

      assert_selector ".bridgekit-swipe[data-controller~='bridgekit--swipe'] > .bridgekit-swipe__surface[data-bridgekit--swipe-target='surface']", text: "Rita"
      assert_selector ".bridgekit-swipe__side--leading[inert][data-bridgekit--swipe-target='leading'] a[href='/book']", text: "Book"
      assert_selector ".bridgekit-swipe__side--trailing[inert] a[href='tel:123']", text: "Call"
    end

    test "the surface takes the pointer and swallows a drag's click" do
      render_swipe

      actions = page.find(".bridgekit-swipe__surface")["data-action"].split
      assert_includes actions, "pointerdown->bridgekit--swipe#down"
      assert_includes actions, "click->bridgekit--swipe#swallow:capture"
    end

    test "arming plays a selection haptic in the apps, another type, or none" do
      render_swipe
      root = page.find(".bridgekit-swipe")
      assert_equal "bridgekit--haptic bridgekit--swipe-gesture bridgekit--swipe", root["data-controller"]
      assert_includes root["data-action"], "bridgekit--swipe:armed->bridgekit--haptic#play"
      assert_includes root["data-action"], "bridgekit--swipe:opened@window->bridgekit--swipe#closeUnlessMine"

      render_inline(Swipe.new(haptic: nil)) { "Row" }
      assert_equal "bridgekit--swipe", page.find(".bridgekit-swipe")["data-controller"]
    end

    test "a full leading action and a tone" do
      render_swipe

      assert_selector "a.bridgekit-swipe__action--accent[data-full][data-bridgekit--swipe-target='action']", text: "Book"
      assert_selector "a.bridgekit-swipe__action--default:not([data-full])", text: "Call"
    end

    test "a non-GET action is a button_to whose form asks the native confirm, destructive when danger" do
      render_inline(Swipe.new) do |swipe|
        swipe.with_trailing_action label: "Delete", href: "/people/1", method: :delete, tone: :danger, confirm: "Delete Rita?"
        "Rita"
      end

      form = page.find("form.bridgekit-swipe__form[action='/people/1']")
      assert_equal "Delete Rita?", form["data-turbo-confirm"]
      assert_equal "true", form["data-turbo-confirm-destructive"]
      assert_selector "form input[name='_method'][value='delete']", visible: false
      assert_selector "form button.bridgekit-swipe__action--danger[data-bridgekit--swipe-target='action']", text: "Delete"
    end

    test "a block is the action's icon, hidden from screen readers" do
      render_inline(Swipe.new) do |swipe|
        swipe.with_trailing_action(label: "Call", href: "tel:1") { "☎" }
        "Rita"
      end

      assert_selector "a .bridgekit-swipe__icon[aria-hidden='true']", text: "☎"
    end

    test "an unknown tone raises" do
      assert_raises(ArgumentError) { Swipe::Action.new(label: "X", href: "/", tone: :purple) }
    end

    test "only a row with leading actions keeps iOS 26's back swipe off" do
      render_inline(Swipe.new(haptic: nil)) do |swipe|
        swipe.with_trailing_action label: "Call", href: "tel:1"
        "Row"
      end
      assert_equal "bridgekit--swipe", page.find(".bridgekit-swipe")["data-controller"]

      render_swipe
      assert_includes page.find(".bridgekit-swipe")["data-controller"].split, "bridgekit--swipe-gesture"
    end

    test "no side without actions" do
      render_inline(Swipe.new) { "Row" }
      assert_no_selector ".bridgekit-swipe__side"
    end

    private
      def render_swipe
        render_inline(Swipe.new) do |swipe|
          swipe.with_leading_action label: "Book", href: "/book", tone: :accent, full: true
          swipe.with_trailing_action label: "Call", href: "tel:123"
          "Rita"
        end
      end
  end
end
