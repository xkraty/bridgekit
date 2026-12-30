require "test_helper"

module Bridgekit
  class SegmentsBarTest < ViewComponent::TestCase
    test "renders a nav its own controller owns" do
      render_inline(SegmentsBar.new(label: "Contact")) do |segments|
        segments.with_item title: "Profile", href: "/profile", selected: true
      end

      assert_selector "nav[data-controller='bridgekit--segments-bar'][aria-label='Contact']"
      assert_selector "a[data-bridgekit--segments-bar-target='item'][data-turbo-action='replace'][aria-current='page']"
    end

    test "frame: loads only that frame, without a Turbo action" do
      render_inline(SegmentsBar.new(frame: "section")) do |segments|
        segments.with_item title: "Profile", href: "/profile"
      end

      assert_selector "nav[data-controller='bridgekit--segments-bar bridgekit--frame-segments'][data-bridgekit--frame-segments-from-top-value='true']"
      assert_selector "a[data-turbo-frame='section'][data-action='bridgekit--frame-segments#select']"
      assert_no_selector "a[data-turbo-action]"
    end

    test "swipe: makes the frame swipe, and holds the back swipe off after the first segment" do
      [ [ 0, "true" ], [ 1, "false" ] ].each do |selected, off|
        render_inline(SegmentsBar.new(frame: "section", swipe: true)) do |segments|
          2.times { |n| segments.with_item title: "S#{n}", href: "/s/#{n}", selected: n == selected }
        end

        assert_selector "nav[data-controller='bridgekit--segments-bar bridgekit--frame-segments bridgekit--segments-swipe bridgekit--swipe-gesture']"
        assert_selector "nav[data-bridgekit--segments-swipe-frame-value='section'][data-bridgekit--swipe-gesture-off-value='#{off}']"
      end
    end

    test "swipe: is off by default and needs frame:" do
      render_inline(SegmentsBar.new(frame: "section")) { |segments| segments.with_item title: "A", href: "/a" }
      assert_no_selector "[data-controller*='swipe']"

      assert_raises(ArgumentError) { SegmentsBar.new(swipe: true) }
    end

    test "takes up to five items" do
      render_items(5)
      assert_selector "a", count: 5

      error = assert_raises(ArgumentError) { render_items(6) }
      assert_match "SegmentsBar takes up to 5", error.message
    end

    private
      def render_items(count)
        render_inline(SegmentsBar.new) do |segments|
          count.times { |n| segments.with_item title: "S#{n}", href: "/s/#{n}" }
        end
      end
  end
end
