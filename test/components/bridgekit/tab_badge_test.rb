require "test_helper"

module Bridgekit
  class TabBadgeTest < ViewComponent::TestCase
    test "renders a hidden element with the tab and the value" do
      render_inline TabBadge.new(tab: 1, value: 3)

      assert_selector "div[hidden][data-controller='bridgekit--tab-badge'][data-bridgekit--tab-badge-tab-value='1'][data-bridgekit--tab-badge-value-value='3']", visible: :all
    end

    test "nil and 0 clear the badge" do
      render_inline TabBadge.new(tab: 0, value: 0)
      assert_selector "div[data-bridgekit--tab-badge-value-value='']", visible: :all

      render_inline TabBadge.new(tab: 0)
      assert_selector "div[data-bridgekit--tab-badge-value-value='']", visible: :all
    end

    test "tab: is an index from 0" do
      assert_raises(ArgumentError) { TabBadge.new(tab: -1) }
      assert_raises(ArgumentError) { TabBadge.new(tab: "requests") }
    end
  end
end
