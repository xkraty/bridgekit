require "test_helper"

module Bridgekit
  class ShortcutsTest < ViewComponent::TestCase
    test "renders a hidden element carrying the items" do
      render_inline Shortcuts.new(items: [ { title: "New booking", href: "/bookings/new", icon: "plus", subtitle: "" } ])

      element = page.find("div[hidden][data-controller='bridgekit--shortcuts']", visible: :all)
      assert_equal [ { "title" => "New booking", "href" => "/bookings/new", "icon" => "plus" } ],
                   JSON.parse(element["data-bridgekit--shortcuts-items-value"])
    end

    test "no items clears them" do
      render_inline Shortcuts.new(items: [])
      assert_equal "[]", page.find("div", visible: :all)["data-bridgekit--shortcuts-items-value"]
    end

    test "refuses more than four, and items without a title or href" do
      assert_raises(ArgumentError) { Shortcuts.new(items: Array.new(5) { |i| { title: "#{i}", href: "/#{i}" } }) }
      assert_raises(ArgumentError) { Shortcuts.new(items: [ { title: "Agenda" } ]) }
    end
  end
end
