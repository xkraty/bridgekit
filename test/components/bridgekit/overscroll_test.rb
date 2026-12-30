require "test_helper"

module Bridgekit
  class OverscrollTest < ViewComponent::TestCase
    PREFIX = "data-bridgekit--overscroll"

    test "renders both edges" do
      render_inline Overscroll.new(top: "#1E293B", bottom: { light: "#FFFFFF", dark: "#000000" })
      assert_selector "div[hidden][data-controller='bridgekit--overscroll'][#{PREFIX}-top-value='#1E293B'][#{PREFIX}-bottom-value='#FFFFFF'][#{PREFIX}-bottom-dark-value='#000000']", visible: :all
      assert_no_selector "[#{PREFIX}-top-dark-value]", visible: :all
    end

    test "bottom is top's unless given" do
      render_inline Overscroll.new(top: { light: "#FFF", dark: "Night" })
      assert_selector "div[#{PREFIX}-bottom-value='#FFF'][#{PREFIX}-bottom-dark-value='Night']", visible: :all
    end

    test "needs a colour" do
      assert_raises(ArgumentError) { Overscroll.new(top: nil) }
      assert_raises(ArgumentError) { Overscroll.new(top: { dark: "#000" }) }
    end
  end
end
