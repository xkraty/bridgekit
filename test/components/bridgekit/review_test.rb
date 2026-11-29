require "test_helper"

module Bridgekit
  class ReviewTest < ViewComponent::TestCase
    test "renders a hidden element that asks when it appears" do
      render_inline Review.new(id: "review")

      assert_selector "div#review[hidden][data-controller='bridgekit--review'][data-bridgekit--review-on-connect-value='true']", visible: :hidden
    end

    test "data asks on a tap on an element of the app's" do
      assert_equal({ controller: "bridgekit--review link", action: "bridgekit--review#request" },
                   Review.data(data: { controller: "link" }))
    end
  end
end
