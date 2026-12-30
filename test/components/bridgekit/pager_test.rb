require "test_helper"

module Bridgekit
  class PagerTest < ViewComponent::TestCase
    test "a frame whose links and forms go to the whole page, around the content" do
      render_pager

      assert_selector "turbo-frame#pager[target='_top'] > .bridgekit-pager[role='group'][aria-label='Wed 30']"
      assert_selector ".bridgekit-pager__page[data-bridgekit--pager-target='page']", text: "The day"
    end

    test "a link to either side, turned by the web half" do
      render_pager

      previous = page.find("a[rel='prev']", text: "Yesterday")
      assert_equal "/days/29", previous[:href]
      assert_equal "previous", previous["data-bridgekit--pager-target"]
      assert_equal "bridgekit--pager-web#turn", previous["data-action"]
      assert_selector "a[rel='next'][href='/days/31'][data-bridgekit--pager-target='next']", text: "Tomorrow"
    end

    test "no link at an end, and no nav with neither" do
      render_inline(Pager.new(next: "/days/31")) { "The day" }
      assert_no_selector "a[rel='prev']"
      assert_selector "a[rel='next']", text: "Next"

      render_inline(Pager.new) { "The day" }
      assert_no_selector ".bridgekit-pager__nav"
      assert_no_selector "[aria-label]"
    end

    test "both halves are on the pager, with the caller's own attributes" do
      render_inline(Pager.new(id: "week", class: "calendar", data: { controller: "clock", action: "x->clock#y" })) { "" }

      pager = page.find("turbo-frame#week > .bridgekit-pager.calendar")
      assert_equal "bridgekit--pager bridgekit--pager-web clock", pager["data-controller"]
      assert_equal "bridgekit--pager-web:turning->bridgekit--pager#turning bridgekit--pager-web:failed->bridgekit--pager#failed x->clock#y", pager["data-action"]
    end

    test "each page plays a selection haptic, or another type, or none" do
      render_inline(Pager.new) { "" }
      assert_selector "[data-bridgekit--pager-haptic-value='selection']"
      render_inline(Pager.new(haptic: nil)) { "" }
      assert_no_selector "[data-bridgekit--pager-haptic-value]"
    end

    test "position: goes to the native half" do
      render_inline(Pager.new(position: 2461405)) { "" }
      assert_selector "[data-bridgekit--pager-position-value='2461405']"
    end

    test "show is a link's or a field's data" do
      assert_equal({ bridgekit_pager_show: "pager" }, Pager.show)
      assert_equal({ x: 1, bridgekit_pager_show: "week", bridgekit_pager_url: "/days?day={value}" },
                   Pager.show(id: "week", url: "/days?day=%7Bvalue%7D", data: { x: 1 }))
    end

    private
      def render_pager
        render_inline(Pager.new(label: "Wed 30", previous: "/days/29", next: "/days/31",
                                previous_label: "Yesterday", next_label: "Tomorrow")) { "The day" }
      end
  end
end
