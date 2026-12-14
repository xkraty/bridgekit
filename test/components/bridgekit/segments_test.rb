require "test_helper"

module Bridgekit
  class SegmentsTest < ViewComponent::TestCase
    test "renders a nav the segments controller owns" do
      render_segments

      assert_selector "nav[data-controller='bridgekit--segments'][aria-label='View']"
      assert_selector "a[data-bridgekit--segments-target='item']", count: 2
    end

    test "switching always replaces the history entry" do
      render_inline(Segments.new) do |segments|
        segments.with_item title: "Day", href: "/day", action: :advance
      end

      assert_selector "a[data-turbo-action='replace']"
    end

    test "frame: loads only that frame, without a Turbo action" do
      render_inline(Segments.new(frame: "calendar")) do |segments|
        segments.with_item title: "Day", href: "/day"
      end

      assert_selector "nav[data-controller='bridgekit--segments bridgekit--frame-segments']"
      assert_selector "a[data-turbo-frame='calendar'][data-action='bridgekit--frame-segments#select']"
      assert_no_selector "a[data-turbo-action]"
    end

    test "marks the selected segment" do
      render_segments

      assert_selector "a[href='/day'][data-bridge-selected='true'][aria-current='page']"
      assert_selector "a[href='/week'][data-bridge-selected='false']"
    end

    test "takes up to three items" do
      error = assert_raises(ArgumentError) do
        render_inline(Segments.new) do |segments|
          4.times { |n| segments.with_item title: "S#{n}", href: "/s/#{n}" }
        end
      end

      assert_match "up to 3", error.message
    end

    private
      def render_segments
        render_inline(Segments.new(label: "View")) do |segments|
          segments.with_item title: "Day", href: "/day", selected: true
          segments.with_item title: "Week", href: "/week"
        end
      end
  end
end
