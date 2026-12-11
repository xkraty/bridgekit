require "test_helper"

module Bridgekit
  class SubtitleTest < ViewComponent::TestCase
    test "renders a hidden element the subtitle controller owns" do
      render_inline Subtitle.new(" Thu 11 Dec ")

      assert_selector "div[hidden][data-controller='bridgekit--subtitle'][data-bridgekit--subtitle-text-value='Thu 11 Dec']", visible: :all
    end

    test "a blank subtitle renders nothing" do
      render_inline Subtitle.new(nil)

      assert_no_selector "div", visible: :all
    end
  end
end
