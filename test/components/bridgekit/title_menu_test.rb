require "test_helper"

module Bridgekit
  class TitleMenuTest < ViewComponent::TestCase
    test "renders the web fallback as a nav the bridge controller owns" do
      render_menu

      assert_selector "nav[data-controller='bridgekit--title-menu'][aria-label='Rita']"
      assert_selector "nav a", count: 2
    end

    test "labels the native control with the selected item by default" do
      render_menu

      assert_selector "nav[data-bridge-title='Rita']"
    end

    test "an explicit title wins over the selected item" do
      render_inline(TitleMenu.new(title: "Team")) do |menu|
        menu.with_item title: "Rita", href: "/agenda?person=rita", selected: true
      end

      assert_selector "nav[data-bridge-title='Team'][aria-label='Team']"
    end

    test "centres the native control by default" do
      render_menu

      assert_selector "nav[data-bridge-placement='center']"
    end

    test "placement: :leading moves the native control to the bar's leading side" do
      render_inline(TitleMenu.new(placement: :leading)) do |menu|
        menu.with_item title: "María del Carmen", href: "/agenda?person=maria", selected: true
      end

      assert_selector "nav[data-bridge-placement='leading'][data-bridge-title='María del Carmen']"
    end

    test "placement: leaves the web fallback alone" do
      render_inline(TitleMenu.new(placement: :leading, class: "chips")) do |menu|
        menu.with_item title: "Rita", href: "/agenda?person=rita"
      end

      assert_selector "nav.chips[data-controller='bridgekit--title-menu'] a[href='/agenda?person=rita']"
    end

    test "rejects an unknown placement" do
      assert_raises(ArgumentError) { TitleMenu.new(placement: :trailing) }
    end

    test "writes what the native side reads on each item" do
      render_menu

      item = page.find("a[href='/agenda?person=rita']")
      assert_equal "item", item["data-bridgekit--title-menu-target"]
      assert_equal "Rita", item["data-bridge-title"]
      assert_equal "true", item["data-bridge-selected"]
      assert_equal "person.crop.circle", item["data-bridge-ios-icon"]
      assert_equal "person", item["data-bridge-android-icon"]
      assert_equal "page", item["aria-current"]
    end

    test "icon: is the default for both platforms" do
      render_inline(TitleMenu.new) do |menu|
        menu.with_item title: "Everyone", href: "/agenda", icon: "chacho"
      end

      assert_selector "a[data-bridge-ios-icon='chacho'][data-bridge-android-icon='chacho']"
    end

    test "an unselected item has no aria-current" do
      render_menu

      assert_no_selector "a[href='/agenda'][aria-current]"
      assert_selector "a[href='/agenda'][data-bridge-selected='false']"
    end

    test "the menu's action becomes every link's Turbo action" do
      render_menu

      assert_selector "a[data-turbo-action='replace']", count: 2
    end

    test "an item's action overrides the menu's" do
      render_inline(TitleMenu.new(action: :replace)) do |menu|
        menu.with_item title: "New appointment", href: "/appointments/new", action: :advance
      end

      assert_selector "a[data-turbo-action='advance']"
    end

    test "without an action the link keeps Turbo's default" do
      render_inline(TitleMenu.new) do |menu|
        menu.with_item title: "Everyone", href: "/agenda"
      end

      assert_no_selector "a[data-turbo-action]"
    end

    test "a click: item is a button that clicks its target" do
      render_inline(TitleMenu.new) do |menu|
        menu.with_item title: "Sign out", click: "#sign-out", destructive: true
      end

      button = page.find("button[type='button']")
      assert_equal "bridgekit--click", button["data-controller"]
      assert_equal "bridgekit--click#click", button["data-action"]
      assert_equal "#sign-out", button["data-bridgekit--click-selector-value"]
      assert_equal "true", button["data-bridge-destructive"]
    end

    test "a block replaces the fallback's label, not the native title" do
      render_inline(TitleMenu.new) do |menu|
        menu.with_item(title: "Rita", href: "/agenda?person=rita") { "<strong>Rita</strong>".html_safe }
      end

      assert_selector "a[data-bridge-title='Rita'] strong", text: "Rita"
    end

    test "keeps the caller's classes and data" do
      render_inline(TitleMenu.new(class: "chips", data: { controller: "chips", testid: "people" })) do |menu|
        menu.with_item title: "Rita", href: "/agenda", class: "chip", data: { testid: "rita" }
      end

      assert_selector "nav.chips[data-controller='bridgekit--title-menu chips'][data-testid='people']"
      assert_selector "a.chip[data-testid='rita'][data-bridgekit--title-menu-target='item']"
    end

    test "renders nothing without items" do
      render_inline(TitleMenu.new(title: "Empty"))

      assert_no_selector "nav"
    end

    test "an item needs exactly one of href: or click:" do
      assert_raises(ArgumentError) { Item.new(target: "x", title: "Nada") }
      assert_raises(ArgumentError) { Item.new(target: "x", title: "Ambos", href: "/", click: "#a") }
    end

    test "an item has a detail for the native menu" do
      render_inline(TitleMenu.new) { |menu| menu.with_item title: "Rita", href: "/", detail: "3 bookings" }

      assert_selector "a[data-bridge-detail='3 bookings']", text: "Rita"
    end

    test "rejects an unknown action" do
      assert_raises(ArgumentError) { Item.new(target: "x", title: "Rita", href: "/", action: :push) }
    end

    private
      def render_menu
        render_inline(TitleMenu.new(action: :replace)) do |menu|
          menu.with_item title: "Everyone", href: "/agenda"
          menu.with_item title: "Rita", href: "/agenda?person=rita", ios_icon: "person.crop.circle", android_icon: "person", selected: true
        end
      end
  end
end
