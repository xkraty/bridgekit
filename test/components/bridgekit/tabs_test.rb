require "test_helper"

module Bridgekit
  class TabsTest < ViewComponent::TestCase
    test "renders a hidden element with the menu" do
      render_inline(Tabs.new(:admin)) do |tabs|
        tabs.with_tab title: "Users", href: "/admin/users", icon: "person.2"
        tabs.with_tab title: "Agenda", href: "/agenda", ios_icon: "calendar", android_icon: "event"
      end

      assert_equal({ "name" => "admin", "tabs" => [
        { "title" => "Users", "href" => "/admin/users", "iosIcon" => "person.2", "androidIcon" => "person.2" },
        { "title" => "Agenda", "href" => "/agenda", "iosIcon" => "calendar", "androidIcon" => "event" }
      ] }, menu)
    end

    test "none has no tabs" do
      render_inline(Tabs.none)
      assert_equal({ "name" => "none", "tabs" => [] }, menu)
      assert_raises(ArgumentError) { render_inline(Tabs.none) { |tabs| tabs.with_tab title: "A", href: "/", icon: "a" } }
    end

    test "a menu without tabs is a mistake, and so are six" do
      assert_raises(ArgumentError) { render_inline(Tabs.new(:main)) }
      assert_raises(ArgumentError) do
        render_inline(Tabs.new(:main)) { |tabs| 6.times { |i| tabs.with_tab title: "Tab #{i}", href: "/#{i}", icon: "star" } }
      end
    end

    test "a tab needs an icon on both platforms" do
      assert_raises(ArgumentError) { Tabs.new.with_tab(title: "Agenda", href: "/", ios_icon: "calendar") }
    end

    private
      def menu
        JSON.parse(page.find("div[data-controller='bridgekit--tabs']", visible: :all)["data-bridgekit--tabs-menu-value"])
      end
  end
end
