require "test_helper"

module Bridgekit
  class HapticTest < ViewComponent::TestCase
    test "data plays the type on click by default" do
      assert_equal({ controller: "bridgekit--haptic", action: "click->bridgekit--haptic#play",
                     "bridgekit--haptic-type-value": "success" }, Haptic.data)
    end

    test "data plays on another event and keeps the element's own controllers and actions" do
      data = Haptic.data(:error, on: "turbo:submit-end", data: { controller: "form", action: "input->form#save", testid: "f" })

      assert_equal "bridgekit--haptic form", data[:controller]
      assert_equal "turbo:submit-end->bridgekit--haptic#play input->form#save", data[:action]
      assert_equal "error", data[:"bridgekit--haptic-type-value"]
      assert_equal "f", data[:testid]
    end

    test "on: :connect plays once when the element appears, with no action" do
      data = Haptic.data(:success, on: :connect)

      assert_nil data[:action]
      assert_equal true, data[:"bridgekit--haptic-on-connect-value"]
    end

    test "wraps its block in a span that plays on click" do
      render_inline(Haptic.new(type: :selection, class: "chip")) { "<button>Day</button>".html_safe }

      assert_selector "span.chip[data-controller='bridgekit--haptic'][data-bridgekit--haptic-type-value='selection'] button", text: "Day"
      assert_selector "span[data-action='click->bridgekit--haptic#play']"
    end

    test "a connect haptic without content is a hidden element" do
      render_inline Haptic.new(type: :error, on: :connect)

      assert_selector "span[hidden][data-bridgekit--haptic-on-connect-value='true']", visible: :hidden
    end

    test "rejects an unknown type" do
      assert_raises(ArgumentError) { Haptic.data(:rumble) }
    end
  end
end
