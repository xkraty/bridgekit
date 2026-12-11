require "test_helper"

module Bridgekit
  class SaveContactTest < ViewComponent::TestCase
    test "hands the contact to the phone, hidden, and out of Turbo's cache" do
      render_inline SaveContact.new(contact: { given_name: "Rita", phone: "+34600123456" })

      element = page.find("[data-controller='bridgekit--save-contact']", visible: :all)
      assert_equal({ "givenName" => "Rita", "phones" => [ "+34600123456" ] }, JSON.parse(element["data-bridgekit--save-contact-contact-value"]))
      assert_equal "save-contact", element["data-bridgekit-requires"]
      assert element["hidden"]
      assert_equal "true", element["data-turbo-temporary"]
    end

    test "without a contact it only asks, from what it holds" do
      render_inline(SaveContact.new(data: { controller: "switch" })) { "Turn on" }

      element = page.find("[data-controller='bridgekit--save-contact switch']", text: "Turn on")
      assert_nil element["data-bridgekit--save-contact-contact-value"]
      assert_nil element["data-turbo-temporary"]
    end

    test "ask_data joins the control's own action" do
      assert_equal "click->bridgekit--save-contact#ask other#go", SaveContact.ask_data(data: { action: "other#go" })[:action]
    end

    test "a contact needs a phone, and known fields" do
      assert_raises(ArgumentError) { SaveContact.new(contact: { given_name: "Rita", phone: "" }) }
      assert_raises(ArgumentError) { SaveContact.new(contact: { birthday: "1990-01-01", phone: "600" }) }
    end
  end
end
