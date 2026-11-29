require "test_helper"

module Bridgekit
  class ToolbarTest < ViewComponent::TestCase
    test "renders the items as a nav the toolbar controller owns, buttons first" do
      render_bar

      assert_selector "nav[data-controller='bridgekit--toolbar'][aria-label='Actions'][data-bridgekit--toolbar-more-value='More']"
      assert_selector "nav a[href='tel:1'][data-bridge-placement='bar'][data-bridge-ios-icon='phone'][data-bridgekit--toolbar-target='item']", text: "Call"
      assert_selector "nav a[href='/move'][data-bridge-placement='primary']", text: "Move"
      assert_selector "nav button[data-bridge-placement='more'][data-bridge-destructive='true'][data-bridgekit--click-selector-value='#cancel']", text: "Cancel"
      assert_equal %w[Call Move Cancel], page.all("[data-bridgekit--toolbar-target='item']").map(&:text)
    end

    test "takes the more button's label" do
      render_inline(Toolbar.new(more: "Más")) { |bar| bar.with_more_item title: "Borrar", href: "/" }

      assert_selector "nav[data-bridgekit--toolbar-more-value='Más']"
    end

    test "label: true asks for that button's title, and only that one's" do
      render_inline(Toolbar.new) do |bar|
        bar.with_button title: "Call", icon: "phone", href: "tel:1"
        bar.with_button title: "Book", icon: "plus", href: "/new", primary: true, label: true
      end

      assert_selector "a[data-bridge-title='Book'][data-bridge-label='true']"
      assert_selector "a[data-bridge-title='Call']:not([data-bridge-label])"
    end

    test "keeps the caller's data on a button" do
      render_inline(Toolbar.new) { |bar| bar.with_button title: "Call", icon: "phone", href: "tel:1", data: { testid: "call" } }

      assert_selector "a[data-testid='call'][data-bridge-placement='bar']"
    end

    test "renders nothing without items" do
      render_inline Toolbar.new

      assert_no_selector "nav"
    end

    test "a button needs an icon" do
      assert_raises(ArgumentError) do
        render_inline(Toolbar.new) { |bar| bar.with_button title: "Call", href: "tel:1" }
      end
    end

    test "a button can't be destructive" do
      assert_raises(ArgumentError) do
        render_inline(Toolbar.new) { |bar| bar.with_button title: "Delete", icon: "trash", href: "/", destructive: true }
      end
    end

    test "takes up to three buttons besides the primary one" do
      assert_raises(ArgumentError) do
        render_inline(Toolbar.new) do |bar|
          4.times { |n| bar.with_button title: "B#{n}", icon: "star", href: "/#{n}" }
        end
      end
    end

    test "takes one primary button" do
      assert_raises(ArgumentError) do
        render_inline(Toolbar.new) do |bar|
          2.times { |n| bar.with_button title: "P#{n}", icon: "plus", href: "/#{n}", primary: true }
        end
      end
    end

    private
      def render_bar
        render_inline(Toolbar.new(label: "Actions")) do |bar|
          bar.with_more_item title: "Cancel", click: "#cancel", destructive: true
          bar.with_button title: "Call", icon: "phone", href: "tel:1"
          bar.with_button title: "Move", icon: "calendar", href: "/move", primary: true
        end
      end
  end
end
