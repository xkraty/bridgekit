require "test_helper"

module Bridgekit
  class SectionIndexTest < ViewComponent::TestCase
    test "a nav of entries: links to their sections, in the order given" do
      render_index

      assert_selector "nav[aria-label='Jump to a letter'][data-controller~='bridgekit--section-index']"
      assert_equal %w[A B #], page.all("nav > *").map(&:text)
      assert_selector "nav > a[href='#people-a'][data-bridgekit--section-index-target='entry']", text: "A"
    end

    test "an entry without href: is a dimmed placeholder, hidden from screen readers and inert" do
      render_index

      placeholder = page.find("nav > span[data-bridgekit--section-index-target='entry']", text: "B")
      assert_equal "true", placeholder["aria-hidden"]
      assert_nil placeholder[:href]
    end

    test "label: is an entry's accessible name" do
      render_index

      assert_selector "nav > a[href='#people-other'][aria-label='Other']", text: "#"
      assert_no_selector "nav > a[href='#people-a'][aria-label]"
    end

    test "the native strip and the web one share the nav" do
      render_index
      assert_equal "bridgekit--haptic bridgekit--section-index bridgekit--section-index-web", page.find("nav")["data-controller"]
    end

    test "each jump plays a selection haptic, or another type, or none" do
      render_index
      nav = page.find("nav")
      # The native strip plays it itself; the web strip through the haptic component.
      assert_equal "selection", nav["data-bridgekit--section-index-haptic-value"]
      assert_equal "bridgekit--section-index-web:change->bridgekit--haptic#play", nav["data-action"]
      assert_equal "selection", nav["data-bridgekit--haptic-type-value"]

      render_index(haptic: :light)
      assert_equal "light", page.find("nav")["data-bridgekit--haptic-type-value"]
      assert_equal "light", page.find("nav")["data-bridgekit--section-index-haptic-value"]

      render_index(haptic: nil)
      assert_equal "bridgekit--section-index bridgekit--section-index-web", page.find("nav")["data-controller"]
      assert_nil page.find("nav")["data-action"]
      assert_nil page.find("nav")["data-bridgekit--section-index-haptic-value"]
    end

    test "the caller's class and data are kept beside bridgekit's" do
      render_index(class: "letters", data: { controller: "app", test: "index" })
      nav = page.find("nav.letters")

      assert_equal "bridgekit--haptic bridgekit--section-index bridgekit--section-index-web app", nav["data-controller"]
      assert_equal "index", nav["data-test"]
    end

    test "the caller's aria is kept, but the nav's label and a placeholder's hidden win" do
      render_inline(SectionIndex.new(label: "Jump to a letter", aria: { label: "Other", describedby: "help" })) do |index|
        index.with_entry title: "A", href: "#people-a", aria: { current: "true" }
        index.with_entry title: "B", aria: { hidden: false }
      end

      nav = page.find("nav")
      assert_equal "Jump to a letter", nav["aria-label"]
      assert_equal "help", nav["aria-describedby"]
      assert_equal "true", page.find("nav > a")["aria-current"]
      assert_equal "true", page.find("nav > span", visible: :all)["aria-hidden"]
    end

    test "nothing renders when no entry is live" do
      render_inline(SectionIndex.new(label: "Jump to a letter")) do |index|
        index.with_entry title: "A"
        index.with_entry title: "B"
      end

      assert_no_selector "nav", visible: :all
    end

    private
      def render_index(**options)
        render_inline(SectionIndex.new(label: "Jump to a letter", **options)) do |index|
          index.with_entry title: "A", href: "#people-a"
          index.with_entry title: "B"
          index.with_entry title: "#", href: "#people-other", label: "Other"
        end
      end
  end
end
