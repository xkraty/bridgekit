require "test_helper"

module Bridgekit
  class PermissionsTest < ViewComponent::TestCase
    test "wraps the app's markup in an element only the apps show" do
      render_inline(Permissions.new(class: "off")) { "<p>Notifications are off.</p>".html_safe }

      assert_selector "div.off[data-controller='bridgekit--permissions'][data-bridgekit-requires='permissions'] p"
    end

    test "adds the caller's controllers and requirements, and takes another tag" do
      render_inline Permissions.new(tag: :section, data: { controller: "card", bridgekit_requires: "push" })

      assert_selector "section[data-controller='bridgekit--permissions card'][data-bridgekit-requires='permissions push']"
    end

    test "settings_data opens Settings on a click, keeping the button's own actions" do
      assert_equal({ action: "click->bridgekit--permissions#settings" }, Permissions.settings_data)
      assert_equal({ action: "click->bridgekit--permissions#settings click->card#close" },
                   Permissions.settings_data(data: { action: "click->card#close" }))
    end
  end
end
