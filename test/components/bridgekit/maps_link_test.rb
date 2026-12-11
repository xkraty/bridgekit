require "test_helper"

module Bridgekit
  class MapsLinkTest < ViewComponent::TestCase
    test "links to Google Maps for browsers and carries the place for the app" do
      render_inline MapsLink.new(address: "Calle Mayor 1, Las Palmas", name: "Salon Rita")

      link = page.find("a[data-controller='bridgekit--maps'][data-action='bridgekit--maps#open']", text: "Salon Rita")
      assert_equal "https://www.google.com/maps/search/?api=1&query=Salon+Rita%2C+Calle+Mayor+1%2C+Las+Palmas", link["href"]
      assert_equal({ "address" => "Calle Mayor 1, Las Palmas", "name" => "Salon Rita" }, JSON.parse(link["data-bridgekit--maps-place-value"]))
    end

    test "coordinates win for the web link; directions route there" do
      render_inline MapsLink.new(latitude: 28.1235, longitude: -15.4363, name: "Salon", directions: true, label: "Directions", class: "btn")

      link = page.find("a.btn", text: "Directions")
      assert_equal "https://www.google.com/maps/dir/?api=1&destination=28.1235%2C-15.4363", link["href"]
      assert_equal({ "latitude" => 28.1235, "longitude" => -15.4363, "name" => "Salon", "directions" => true },
                   JSON.parse(link["data-bridgekit--maps-place-value"]))
    end

    test "a block is the content" do
      render_inline(MapsLink.new(address: "Calle Mayor 1")) { "<span>Map</span>".html_safe }
      assert_selector "a span", text: "Map"
    end

    test "needs an address or both coordinates" do
      assert_raises(ArgumentError) { MapsLink.new(name: "Nowhere") }
      assert_raises(ArgumentError) { MapsLink.new(latitude: 1) }
    end
  end
end
