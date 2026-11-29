require "test_helper"

module Bridgekit
  class KeyboardTest < ViewComponent::TestCase
    test "toolbar: false renders a hidden element that turns the toolbar off" do
      render_inline Keyboard.new(toolbar: false)

      assert_selector "div[hidden][data-controller='bridgekit--keyboard'][data-bridgekit--keyboard-toolbar-value='false']", visible: :hidden
    end

    test "toolbar: true renders nothing, so a layout can pass a per-page value" do
      render_inline Keyboard.new(toolbar: true)

      assert_no_selector "div", visible: :all
    end
  end
end
