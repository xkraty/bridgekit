require "test_helper"

module Bridgekit
  class LocationTest < ViewComponent::TestCase
    test "renders a button the location controller owns, with its fields" do
      render_inline Location.new(label: "Use my location", fields: { latitude: "#lat", longitude: "#lng" })

      button = page.find("button[type='button'][data-controller='bridgekit--location'][data-action='bridgekit--location#locate']", text: "Use my location")
      assert_equal({ "latitude" => "#lat", "longitude" => "#lng" }, JSON.parse(button["data-bridgekit--location-fields-value"]))
      assert_nil button["data-bridgekit--location-precise-value"]
    end

    test "asks for an approximate position when told" do
      render_inline Location.new(label: "Near me", precise: false)

      assert_selector "button[data-bridgekit--location-precise-value='false']"
      assert_no_selector "button[data-bridgekit--location-fields-value]"
    end

    test "refuses fields it can't fill" do
      assert_raises(ArgumentError) { Location.new(fields: { altitude: "#alt" }) }
    end
  end
end
