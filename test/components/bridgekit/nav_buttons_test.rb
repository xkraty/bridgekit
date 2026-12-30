require "test_helper"

module Bridgekit
  class NavButtonsTest < ViewComponent::TestCase
    test "renders the buttons as a nav the nav-button controller owns" do
      render_bar

      assert_selector "nav[data-controller='bridgekit--nav-button'][aria-label='Actions']"
      assert_selector "nav a[href='/customers'][data-bridge-side='left'][data-bridgekit--nav-button-target='item']", text: "Cancel"
      assert_selector "nav button[data-bridge-side='right'][data-bridgekit--click-selector-value='#save']", text: "Save"
    end

    test "a button with an icon keeps its title for the label" do
      render_inline(NavButtons.new) { |bar| bar.with_button title: "New", href: "/new", icon: "plus" }

      assert_selector "a[data-bridge-title='New'][data-bridge-ios-icon='plus'][data-bridge-side='right']"
    end

    test "a button's colour goes to the native side" do
      render_inline(NavButtons.new) { |bar| bar.with_button title: "Delete", click: "#delete", color: "#d33" }

      assert_selector "button[data-bridge-color='#d33']"
    end

    test "no colour, no attribute" do
      render_inline(NavButtons.new) { |bar| bar.with_button title: "Save", click: "#save", color: "" }

      assert_no_selector "button[data-bridge-color]"
    end

    test "keeps the caller's data on a button" do
      render_inline(NavButtons.new) { |bar| bar.with_button title: "New", href: "/new", data: { testid: "new" } }

      assert_selector "a[data-testid='new'][data-bridge-side='right']"
    end

    test "a click: button keeps its click controller beside the caller's own" do
      render_inline(NavButtons.new) do |bar|
        bar.with_button title: "Save", click: "#save", data: { controller: "tooltip", action: "mouseenter->tooltip#show" }
      end

      assert_selector "button[data-controller='bridgekit--click tooltip']"
      assert_selector "button[data-action='bridgekit--click#click mouseenter->tooltip#show']"
      assert_selector "button[data-bridgekit--nav-button-target='item']"
    end

    test "form: clicks that form's submit" do
      render_inline(NavButtons.new) { |bar| bar.with_button title: "Save", form: "new_customer" }

      assert_selector "button[data-bridgekit--click-selector-value='form#new_customer [type=submit], [type=submit][form=new_customer]']", text: "Save"
    end

    test "form: takes a form's id, alone" do
      assert_raises(ArgumentError) do
        render_inline(NavButtons.new) { |bar| bar.with_button title: "Save", form: "#new_customer" }
      end
      assert_raises(ArgumentError) do
        render_inline(NavButtons.new) { |bar| bar.with_button title: "Save", form: "new_customer", href: "/" }
      end
    end

    test "renders nothing without buttons" do
      render_inline NavButtons.new

      assert_no_selector "nav"
    end

    test "takes up to three buttons a side" do
      assert_raises(ArgumentError) do
        render_inline(NavButtons.new) do |bar|
          4.times { |n| bar.with_button title: "B#{n}", href: "/#{n}" }
        end
      end
    end

    test "rejects an unknown side" do
      assert_raises(ArgumentError) do
        render_inline(NavButtons.new) { |bar| bar.with_button title: "B", href: "/", side: :top }
      end
    end

    private
      def render_bar
        render_inline(NavButtons.new(label: "Actions")) do |bar|
          bar.with_button title: "Cancel", href: "/customers", side: :left
          bar.with_button title: "Save", click: "#save"
        end
      end
      test "a menu is a details disclosure the nav-button controller treats as a button" do
      render_inline(NavButtons.new) do |bar|
        bar.with_menu title: "Actions" do |menu|
          menu.with_item title: "Share", click: "#share"
          menu.with_item title: "Delete", href: "/delete", destructive: true
        end
      end

      assert_selector "details[data-bridgekit--nav-button-target='item'][data-bridge-menu='true'][data-bridge-side='right']" \
                      "[data-bridge-title='Actions'][data-bridge-ios-icon='ellipsis'][data-bridge-android-icon='bridgekit_more_vert']"
      assert_selector "details summary", text: "Actions"
      assert_selector "details button[data-bridgekit--nav-button-menu-target='item'][data-bridgekit--click-selector-value='#share']", text: "Share", visible: :all
      assert_selector "details a[href='/delete'][data-bridge-destructive='true']", text: "Delete", visible: :all
      assert_no_selector "details [data-bridgekit--nav-button-target]", visible: :all
    end

    test "a menu takes its own icon and side" do
      render_inline(NavButtons.new) do |bar|
        bar.with_menu title: "Filter", icon: "line.3.horizontal.decrease", side: :left do |menu|
          menu.with_item title: "Today", href: "/today"
        end
      end

      assert_selector "details[data-bridge-side='left'][data-bridge-ios-icon='line.3.horizontal.decrease']"
    end

    test "a menu counts toward its side's three" do
      assert_raises(ArgumentError) do
        render_inline(NavButtons.new) do |bar|
          bar.with_button title: "Save", click: "#save"
          bar.with_button title: "New", href: "/new"
          bar.with_button title: "Find", href: "/find"
          bar.with_menu(title: "More") { |menu| menu.with_item title: "Share", click: "#share" }
        end
      end
    end

    test "a menu needs items" do
      assert_raises(ArgumentError) { render_inline(NavButtons.new) { |bar| bar.with_menu(title: "More") { } } }
    end
  end
end
