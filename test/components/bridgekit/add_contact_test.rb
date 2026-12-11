require "test_helper"

module Bridgekit
  class AddContactTest < ViewComponent::TestCase
    def rita
      { given_name: "Rita", family_name: "Pérez", phone: [ "+34 600 12 34 56", "" ], email: "rita@example.com",
        organization: "Peluquería Rita, S.L.", address: { street: "Calle Mayor 1", city: "Las Palmas", postal_code: "35001", country: "" } }
    end

    test "renders a vCard download link the add-contact controller owns" do
      render_inline AddContact.new(label: "Add to contacts", contact: rita, class: "btn")

      link = page.find("a.btn[data-controller='bridgekit--add-contact'][data-action='bridgekit--add-contact#add']", text: "Add to contacts")
      assert_equal "rita-perez.vcf", link["download"]
      assert link["href"].start_with?("data:text/vcard;charset=utf-8,BEGIN%3AVCARD")
    end

    test "sends the contact in the messages' shape, blanks left out" do
      render_inline AddContact.new(label: "Add", contact: rita)

      contact = JSON.parse(page.find("a")["data-bridgekit--add-contact-contact-value"])
      assert_equal({ "givenName" => "Rita", "familyName" => "Pérez", "organization" => "Peluquería Rita, S.L.",
                     "phones" => [ "+34 600 12 34 56" ], "emails" => [ "rita@example.com" ],
                     "address" => { "street" => "Calle Mayor 1", "city" => "Las Palmas", "postalCode" => "35001" } }, contact)
    end

    test "the vCard escapes what vCard reserves" do
      vcard = AddContact.new(contact: rita.merge(note: "Line 1\nLine 2")).vcard

      assert_includes vcard, "N:Pérez;Rita;;;\r\n"
      assert_includes vcard, "ORG:Peluquería Rita\\, S.L.\r\n"
      assert_includes vcard, "TEL;TYPE=CELL:+34 600 12 34 56\r\n"
      assert_includes vcard, "ADR;TYPE=WORK:;;Calle Mayor 1;Las Palmas;;35001;\r\n"
      assert_includes vcard, "NOTE:Line 1\\nLine 2\r\n"
      assert vcard.end_with?("END:VCARD\r\n")
    end

    test "refuses fields it can't save" do
      assert_raises(ArgumentError) { AddContact.new(contact: { birthday: "1990-01-01" }) }
    end
  end
end
