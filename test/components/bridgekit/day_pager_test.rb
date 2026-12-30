require "test_helper"

module Bridgekit
  class DayPagerTest < ActiveSupport::TestCase
    test "the day and the address of any day" do
      data = DayPager.data(date: Date.new(2026, 12, 31), url: "/days/%7Bdate%7D?scope=team", data: { controller: "agenda" })

      assert_equal "bridgekit--day-pager agenda", data[:controller]
      assert_equal "2026-12-31", data[:"bridgekit--day-pager-date-value"]
      assert_equal "/days/{date}?scope=team", data[:"bridgekit--day-pager-url-value"]
    end

    test "an address without a place for the date raises" do
      assert_raises(ArgumentError) { DayPager.data(date: Date.current, url: "/days") }
    end

    test "a link shows its day, a field the one picked in it" do
      link = DayPager.show("2026-12-31", data: { action: "agenda#mark", turbo_frame: "day" })

      assert_equal "click->bridgekit--day-pager#show agenda#mark", link[:action]
      assert_equal "2026-12-31", link[:"bridgekit--day-pager-date-param"]
      assert_equal "day", link[:turbo_frame]
      assert_equal({ action: "change->bridgekit--day-pager#show" }, DayPager.show)
    end

    test "marks the day the native pages stand in for" do
      assert_equal({ controller: "pager", "bridgekit--day-pager-target": "page" }, DayPager.page(data: { controller: "pager" }))
    end
  end
end
