require "test_helper"

module Bridgekit
  class PushTest < ViewComponent::TestCase
    test "renders a hidden element that sends the token to the url" do
      render_inline Push.new(url: "/notification_tokens")

      assert_selector "div[hidden][data-controller='bridgekit--push'][data-bridgekit-requires='push'][data-bridgekit--push-url-value='/notification_tokens']", visible: :hidden
      assert_no_selector "div[data-bridgekit--push-ask-value]", visible: :hidden
      assert_no_selector "div[data-bridgekit--push-authorization-url-value]", visible: :hidden
    end

    test "takes the authorization url, the param and ask: false" do
      render_inline Push.new(url: "/tokens", authorization_url: "/tokens/authorization", param: "device", ask: false)

      assert_selector "div[data-bridgekit--push-authorization-url-value='/tokens/authorization'][data-bridgekit--push-param-value='device'][data-bridgekit--push-ask-value='false']", visible: :hidden
    end

    test "a block shows, in the apps only" do
      render_inline(Push.new(url: "/tokens", ask: false, class: "card", data: { controller: "card", bridgekit_requires: "permissions" })) { "<button>Turn on</button>".html_safe }

      assert_selector "div.card:not([hidden])[data-controller='bridgekit--push card'][data-bridgekit-requires='push permissions'] button"
    end

    test "ask_data asks on a click, keeping the button's own actions" do
      assert_equal({ action: "click->bridgekit--push#ask click->card#close" }, Push.ask_data(data: { action: "click->card#close" }))
    end

    test "badge: goes to the native side as a count" do
      render_inline Push.new(url: "/tokens", badge: 3)
      assert_selector "div[data-bridgekit--push-badge-value='3']", visible: :hidden

      render_inline Push.new(url: "/tokens")
      assert_no_selector "div[data-bridgekit--push-badge-value]", visible: :hidden

      assert_raises(ArgumentError) { Push.new(badge: -1) }
    end
  end
end
