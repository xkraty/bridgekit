require "test_helper"

module Bridgekit
  class LogoTest < ViewComponent::TestCase
    test "renders a hidden element with both images and the label" do
      render_inline Logo.new(light: "https://example.test/logo.png", dark: "https://example.test/logo-dark.png", label: "Example")

      assert_selector "div[hidden][data-controller='bridgekit--logo']" \
                      "[data-bridgekit--logo-light-value='https://example.test/logo.png']" \
                      "[data-bridgekit--logo-dark-value='https://example.test/logo-dark.png']" \
                      "[data-bridgekit--logo-label-value='Example']", visible: :hidden
    end

    test "dark and label are optional" do
      render_inline Logo.new(light: "/logo.png")

      assert_selector "div[data-bridgekit--logo-light-value='/logo.png']", visible: :hidden
      assert_no_selector "[data-bridgekit--logo-dark-value], [data-bridgekit--logo-label-value]", visible: :all
    end

    test "needs a light image" do
      assert_raises(ArgumentError) { Logo.new(light: "") }
    end
  end
end
