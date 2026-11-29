require "test_helper"

module Bridgekit
  class ToastTest < ViewComponent::TestCase
    test "renders the message as a status the toast controller owns" do
      render_inline Toast.new(message: "Booking saved", class: "flash")

      assert_selector "div.flash[role='status'][data-controller='bridgekit--toast']", text: "Booking saved"
      assert_selector "div[data-bridgekit--toast-message-value='Booking saved'][data-bridgekit--toast-style-value='default'][data-bridgekit--toast-duration-value='4']"
    end

    test "renders nothing for a blank message" do
      render_inline Toast.new(message: nil)
      assert_no_selector "div"

      render_inline Toast.new(message: "")
      assert_no_selector "div"
    end

    test "a block is the web flash and the native message comes from its text" do
      render_inline(Toast.new) { "<strong>Saved</strong>".html_safe }

      assert_selector "div[role='status'] strong", text: "Saved"
      assert_no_selector "div[data-bridgekit--toast-message-value]"
    end

    test "takes the error style and a duration" do
      render_inline Toast.new(message: "Couldn't save", style: :error, duration: 6)

      assert_selector "div[data-bridgekit--toast-style-value='error'][data-bridgekit--toast-duration-value='6']"
    end

    test "haptic: adds a haptic that plays when the toast appears" do
      render_inline Toast.new(message: "Couldn't save", style: :error, haptic: :error, data: { controller: "flash" })

      assert_selector "div[data-controller='bridgekit--toast bridgekit--haptic flash']"
      assert_selector "div[data-bridgekit--haptic-type-value='error'][data-bridgekit--haptic-on-connect-value='true']"
    end

    test "each render gets an id of its own, so a morph replaces it and it toasts again" do
      first = render_inline(Toast.new(message: "Saved")).at_css("div")["id"]
      second = render_inline(Toast.new(message: "Saved")).at_css("div")["id"]

      assert_match(/\Abridgekit-toast-\h+\z/, first)
      refute_equal first, second
    end

    test "keeps the caller's id" do
      render_inline Toast.new(message: "Saved", id: "flash")

      assert_selector "div#flash"
    end

    test "rejects an unknown style or a duration out of range" do
      assert_raises(ArgumentError) { Toast.new(message: "Hi", style: :warning) }
      assert_raises(ArgumentError) { Toast.new(message: "Hi", duration: 30) }
    end
  end
end
