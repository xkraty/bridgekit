require "test_helper"

module Bridgekit
  class AppUpdateTest < ViewComponent::TestCase
    test "wraps the banner in an element hidden until the app is out of date" do
      render_inline(AppUpdate.new(minimum: "1.4.0", app_store_id: 6450000000, class: "banner")) { "<p>Update</p>".html_safe }

      element = page.find("div.banner[hidden][data-controller='bridgekit--app-update']", visible: :all)
      assert_equal "1.4.0", element["data-bridgekit--app-update-minimum-value"]
      assert_equal "6450000000", element["data-bridgekit--app-update-app-store-id-value"]
    end

    test "takes a minimum per platform" do
      render_inline AppUpdate.new(minimum: { ios: "1.4.0", android: "1.3.2", web: "9" })

      assert_equal({ "ios" => "1.4.0", "android" => "1.3.2" },
                   JSON.parse(page.find("div", visible: :all)["data-bridgekit--app-update-minimum-value"]))
    end

    test "update_data opens the store, keeping the button's own actions" do
      assert_equal({ action: "click->bridgekit--app-update#update" }, AppUpdate.update_data)
      assert_equal({ action: "click->bridgekit--app-update#update click->x#y" }, AppUpdate.update_data(data: { action: "click->x#y" }))
    end
  end
end
