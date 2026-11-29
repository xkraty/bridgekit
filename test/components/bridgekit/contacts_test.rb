require "test_helper"

module Bridgekit
  class ContactsTest < ViewComponent::TestCase
    test "wraps the page's content in an element the contacts controller owns" do
      render_inline(Contacts.new(class: "checklist")) { "<ul id='rows'></ul>".html_safe }

      assert_selector "div.checklist[data-controller='bridgekit--contacts'] ul#rows"
      assert_selector "div[data-bridgekit--contacts-read-value='true']"
    end

    test "read: false waits for the read action" do
      render_inline Contacts.new(read: false)

      assert_selector "div[data-bridgekit--contacts-read-value='false']"
    end

    test "adds the caller's controllers and actions, and takes another tag" do
      render_inline Contacts.new(tag: :section, data: { controller: "import", action: "bridgekit--contacts:loaded->import#show" })

      assert_selector "section[data-controller='bridgekit--contacts import'][data-action='bridgekit--contacts:loaded->import#show']"
    end
  end
end
