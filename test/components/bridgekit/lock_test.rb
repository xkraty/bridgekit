require "test_helper"

module Bridgekit
  class LockTest < ViewComponent::TestCase
    test "wraps the app's switch in an element only the apps show" do
      render_inline(Lock.new(title: "Unlock Example", button: "Try again", after: 2.minutes, class: "setting")) { "<input type='checkbox' id='lock'>".html_safe }

      assert_selector "div.setting[data-controller='bridgekit--lock'][data-bridgekit-requires='lock'] input#lock"
      assert_selector "div[data-bridgekit--lock-title-value='Unlock Example'][data-bridgekit--lock-button-value='Try again'][data-bridgekit--lock-after-value='120']"
    end

    test "leaves out what isn't given, so the native defaults apply" do
      render_inline Lock.new

      assert_selector "div[data-controller='bridgekit--lock']"
      assert_no_selector "div[data-bridgekit--lock-title-value]"
      assert_no_selector "div[data-bridgekit--lock-after-value]"
    end

    test "after is kept within an hour" do
      render_inline Lock.new(after: 2.hours)
      assert_selector "div[data-bridgekit--lock-after-value='3600']"

      render_inline Lock.new(after: -5)
      assert_selector "div[data-bridgekit--lock-after-value='0']"
    end

    test "adds the caller's controllers and requirements, and takes another tag" do
      render_inline Lock.new(tag: :li, data: { controller: "setting", bridgekit_requires: "haptic" })

      assert_selector "li[data-controller='bridgekit--lock setting'][data-bridgekit-requires='lock haptic']"
    end

    test "toggle_data wires a checkbox, keeping its own actions" do
      assert_equal({ "bridgekit--lock-target": "toggle", action: "change->bridgekit--lock#toggle click->setting#save" },
                   Lock.toggle_data(data: { action: "click->setting#save" }))
    end

    test "disable_data turns the lock off once the form's submission succeeded, without asking for its status" do
      assert_equal({ controller: "bridgekit--lock", action: "turbo:submit-end->bridgekit--lock#disable", "bridgekit--lock-status-value": false },
                   Lock.disable_data)
    end
  end
end
