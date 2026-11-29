require "test_helper"

module Bridgekit
  class ContactPickerTest < ViewComponent::TestCase
    test "renders a button the contact-picker controller owns" do
      render_inline ContactPicker.new(label: "Elegir de mis contactos", fields: { phone: "#customer_phone" })

      assert_selector "button[type='button'][data-controller='bridgekit--contact-picker']", text: "Elegir de mis contactos"
      assert_selector "button[data-action='bridgekit--contact-picker#pick']"
    end

    test "sends the field map in the names the messages use" do
      render_inline ContactPicker.new(label: "Contactos", fields: { given_name: "#first", family_name: "#last", email: "#email" })

      fields = JSON.parse(page.find("button")["data-bridgekit--contact-picker-fields-value"])
      assert_equal({ "givenName" => "#first", "familyName" => "#last", "email" => "#email" }, fields)
    end

    test "a block is the button's content" do
      render_inline(ContactPicker.new(fields: { name: "#name" })) { "<svg></svg> Contactos".html_safe }

      assert_selector "button svg"
      assert_selector "button", text: "Contactos"
    end

    test "adds the caller's controllers, actions and attributes to its own" do
      render_inline ContactPicker.new(label: "Contactos", fields: { name: "#name" }, class: "btn",
                                      data: { controller: "tooltip", action: "mouseenter->tooltip#show" })

      assert_selector "button.btn[data-controller='bridgekit--contact-picker tooltip']"
      assert_selector "button[data-action='bridgekit--contact-picker#pick mouseenter->tooltip#show']"
    end

    test "refuses fields it can't fill, and no fields at all" do
      assert_raises(ArgumentError) { ContactPicker.new(label: "x", fields: { birthday: "#birthday" }) }
      assert_raises(ArgumentError) { ContactPicker.new(label: "x", fields: {}) }
    end
  end
end
