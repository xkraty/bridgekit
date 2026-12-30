require "test_helper"

module Bridgekit
  class AutocompleteTest < ViewComponent::TestCase
    test "a hidden input with the value, and a button that shows its text" do
      render_field(value: 7, text: "Rita")

      assert_equal "7", page.find("input[name='contact[invited_by_id]']#contact_invited_by_id", visible: :all)["value"]
      assert_selector "button[type=button][aria-haspopup=dialog] span[data-bridgekit--autocomplete-target=text]", text: "Rita"
    end

    test "shows blank: with nothing chosen, else none:" do
      render_field(none: "Nobody", blank: "—")
      assert_selector "[data-bridgekit--autocomplete-target=text]", text: "—"

      render_field(none: "Nobody")
      assert_selector "[data-bridgekit--autocomplete-target=text]", text: "Nobody"
    end

    test "the native half hears the click before the web one, and the caller's own actions stay" do
      render_field(class: "row", data: { action: "row#log" }, aria: { describedby: "help" })
      button = page.find("button.row")

      assert_equal "click->bridgekit--autocomplete#open click->bridgekit--autocomplete-web#open row#log", button["data-action"]
      assert_equal "help", button["aria-describedby"]
      assert_equal "dialog", button["aria-haspopup"]
    end

    test "the block is the button's content" do
      render_inline(Autocomplete.new(name: "coach", title: "Coach", url: "/people.json", text: "Rita")) do |field|
        field.tag.b("Coach") + field.text_tag(class: "grey", data: { test: "name" })
      end

      assert_selector "button b", text: "Coach"
      assert_selector "button span.grey[data-test=name][data-bridgekit--autocomplete-target=text]", text: "Rita"
    end

    test "sends the page its source and words" do
      render_field(none: "Nobody", placeholder: "Search by name")
      config = JSON.parse(page.find("[data-bridgekit-autocomplete]")["data-bridgekit-autocomplete"])

      assert_equal({ "url" => "/people.json", "title" => "Invited by", "placeholder" => "Search by name", "none" => "Nobody",
                     "blank" => "Nobody", "empty" => "No results", "error" => "Couldn’t load the list", "delay" => 250 }, config)
      assert_selector "dialog[aria-label='Invited by'] input[type=search][placeholder='Search by name']", visible: :all
    end

    test "the search field isn't part of the form" do
      render_field
      assert_nil page.find("dialog input", visible: :all)["name"]
    end

    test "takes url: or options:, one of them" do
      assert_raises(ArgumentError) { Autocomplete.new(name: "coach", title: "Coach") }
      assert_raises(ArgumentError) { Autocomplete.new(name: "coach", title: "Coach", url: "/people.json", options: []) }
      assert Autocomplete.new(name: "coach", title: "Coach", options: [ { value: 1, title: "Rita" } ])
    end

    private
      def render_field(**options)
        render_inline(Autocomplete.new(name: "contact[invited_by_id]", title: "Invited by", url: "/people.json", **options))
      end
  end
end
