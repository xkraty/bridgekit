import Contacts
import HotwireNative
import Testing
@testable import Bridgekit

@MainActor
struct AddContactTests {
    @Test func fillsTheCardFromThePage() throws {
        let request = try #require(message("add-contact", "add", """
            {"givenName":"Rita","familyName":"Pérez","phones":["+34 600 12 34 56",""],"emails":["rita@example.com"],
             "address":{"street":"Calle Mayor 1","city":"Las Palmas","postalCode":"35001"}}
            """).data() as NewContact.Request?)
        let contact = NewContact.contact(from: request)

        #expect(contact.givenName == "Rita")
        #expect(contact.familyName == "Pérez")
        #expect(contact.phoneNumbers.map(\.value.stringValue) == ["+34 600 12 34 56"])
        #expect(contact.emailAddresses.map { $0.value as String } == ["rita@example.com"])
        #expect(contact.postalAddresses.first?.value.city == "Las Palmas")
        #expect(contact.contactType == .person)
    }

    @Test func aBusinessAloneIsAnOrganization() {
        let contact = NewContact.contact(from: NewContact.Request(organization: "Peluquería Rita"))
        #expect(contact.contactType == .organization)
        #expect(contact.organizationName == "Peluquería Rita")
    }

    @Test func aSessionAnswersOnce() {
        let saved = Saved()
        let session = NewContact.Session { saved.answers.append($0) }
        session.finish(saved: true)
        session.finish(saved: false)
        #expect(saved.answers == [true])
    }
}

@MainActor
private final class Saved {
    var answers: [Bool] = []
}
