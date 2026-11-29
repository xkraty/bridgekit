import Contacts
import ContactsUI
import HotwireNative
import Testing
@testable import Bridgekit

@MainActor
struct ContactPickerTests {
    let rita: CNMutableContact = {
        let contact = CNMutableContact()
        contact.givenName = "Rita"
        contact.familyName = "Pérez"
        contact.phoneNumbers = [
            CNLabeledValue(label: CNLabelHome, value: CNPhoneNumber(stringValue: "928 00 00 00")),
            CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+34 600 12 34 56"))
        ]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "rita@example.com")]
        return contact
    }()

    @Test func decodesThePickMessage() throws {
        let request = try #require(message("contact-picker", "pick", #"{"fields":["name","phone"],"metadata":{"url":"x"}}"#).data() as ContactPick.Request?)

        #expect(request.fields == ["name", "phone"])
    }

    @Test func repliesWithOnlyTheFieldsAskedFor() {
        let reply = ContactPick.contact(from: rita, fields: ["name", "phone"])

        #expect(reply == ContactPick.Contact(name: "Rita Pérez", phone: "+34 600 12 34 56"))
    }

    @Test func splitsTheNameWhenAsked() {
        let reply = ContactPick.contact(from: rita, fields: ["givenName", "familyName", "email"])

        #expect(reply == ContactPick.Contact(givenName: "Rita", familyName: "Pérez", email: "rita@example.com"))
    }

    @Test func theNumberTappedWinsOverTheMobile() {
        let reply = ContactPick.contact(from: rita, chosen: CNPhoneNumber(stringValue: "928 00 00 00"), fields: ["phone", "email"])

        #expect(reply.phone == "928 00 00 00")
        #expect(reply.email == "rita@example.com")
    }

    @Test func withoutAMobileThePhoneIsTheFirst() {
        let contact = CNMutableContact()
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: "922 11 11 11"))]

        #expect(ContactPick.contact(from: contact, fields: ["phone"]).phone == "922 11 11 11")
    }

    @Test func emptyValuesAreLeftOut() {
        let reply = ContactPick.contact(from: CNMutableContact(), fields: ["name", "givenName", "phone", "email"])

        #expect(reply == ContactPick.Contact())
    }

    @Test func theReplyLeavesOutWhatItHasNot() throws {
        let json = String(data: try JSONEncoder().encode(ContactPick.Contact(name: "Rita")), encoding: .utf8)

        #expect(json == #"{"name":"Rita"}"#)
    }

    @Test func asksWhichPhoneWhenThereAreSeveral() {
        let picker = CNContactPickerViewController()
        ContactPick.configure(picker, for: ["name", "phone", "email"])

        #expect(picker.displayedPropertyKeys == [CNContactPhoneNumbersKey])
        #expect(picker.predicateForSelectionOfContact?.evaluate(with: rita) == false)
        #expect(picker.predicateForSelectionOfProperty?.predicateFormat == #"key == "phoneNumbers""#)
    }

    @Test func withoutAPhoneItAsksWhichEmail() {
        #expect(ContactPick.chosenKey(for: ["email"]) == CNContactEmailAddressesKey)
        #expect(ContactPick.chosenKey(for: ["name"]) == nil)
    }

    @Test func aNameOnlyPickTakesTheContactStraightAway() {
        let picker = CNContactPickerViewController()
        ContactPick.configure(picker, for: ["name"])

        #expect(picker.predicateForSelectionOfContact == nil)
        #expect(picker.predicateForSelectionOfProperty == nil)
        #expect(picker.displayedPropertyKeys == nil)
    }

    @Test func aCancelSendsNoReply() {
        var finished: [ContactPick.Contact?] = []
        let session = ContactPick.Session(fields: ["phone"]) { finished.append($0) }

        session.contactPickerDidCancel(CNContactPickerViewController())

        #expect(finished.count == 1)
        #expect(finished[0] == nil)
    }

    @Test func pickingAContactFinishesWithIt() {
        var finished: [ContactPick.Contact?] = []
        let session = ContactPick.Session(fields: ["phone"]) { finished.append($0) }

        session.contactPicker(CNContactPickerViewController(), didSelect: rita)

        #expect(finished == [ContactPick.Contact(phone: "+34 600 12 34 56")])
    }
}
