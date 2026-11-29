import Contacts
import Testing
@testable import Bridgekit

struct ContactsTests {
    func contact(given: String = "", family: String = "", phones: [(String?, String)] = []) -> CNMutableContact {
        let contact = CNMutableContact()
        contact.givenName = given
        contact.familyName = family
        contact.phoneNumbers = phones.map { CNLabeledValue(label: $0.0, value: CNPhoneNumber(stringValue: $0.1)) }
        return contact
    }

    @Test func aContactIsItsFullNameAndItsPhones() {
        let ana = contact(given: "Ana", family: "Suárez", phones: [(CNLabelPhoneNumberMobile, "600 111 222")])

        #expect(AddressBook.entry(for: ana) == AddressBook.Entry(name: "Ana Suárez", phones: ["600 111 222"]))
    }

    @Test func theMobileComesFirst() {
        let pepe = contact(given: "Pepe", phones: [(CNLabelHome, "928 12 34 56"), (CNLabelWork, "922 00 00 00"),
                                                   (CNLabelPhoneNumberiPhone, "+34 600 999 888")])

        #expect(AddressBook.entry(for: pepe)?.phones == ["+34 600 999 888", "928 12 34 56", "922 00 00 00"])
    }

    @Test func aNumberTwiceIsListedOnce() {
        let rita = contact(given: "Rita", phones: [(CNLabelPhoneNumberMobile, "600 111 222"), (CNLabelHome, "600-111-222")])

        #expect(AddressBook.entry(for: rita)?.phones == ["600 111 222"])
    }

    @Test func aContactWithoutAPhoneStaysWithNone() {
        #expect(AddressBook.entry(for: contact(given: "Marta"))?.phones == [])
    }

    @Test func aContactWithoutANameIsLeftOut() {
        #expect(AddressBook.entry(for: contact(phones: [(CNLabelPhoneNumberMobile, "600 000 000")])) == nil)
        #expect(AddressBook.entry(for: contact(given: "  ")) == nil)
    }

    @Test func onlyFullOrLimitedAccessReads() {
        #expect(AddressBook.status(of: .authorized) == "authorized")
        #expect(AddressBook.status(of: .denied) == nil)
        #expect(AddressBook.status(of: .restricted) == nil)
        #expect(AddressBook.status(of: .notDetermined) == nil)
        if #available(iOS 18.0, *) {
            #expect(AddressBook.status(of: .limited) == "limited")
        }
    }

    @Test func onlyLimitedAccessOffersMore() {
        #expect(AddressBook.offersMore(.authorized) == false)
        #expect(AddressBook.offersMore(.denied) == false)
        #expect(AddressBook.offersMore(.notDetermined) == false)
        if #available(iOS 18.0, *) {
            #expect(AddressBook.offersMore(.limited) == true)
        }
    }

    @Test func moreUsesThePickerBeforeIOS26AndSettingsFromIt() {
        #expect(AddressBook.moreRoute(OperatingSystemVersion(majorVersion: 18, minorVersion: 0, patchVersion: 0)) == .picker)
        #expect(AddressBook.moreRoute(OperatingSystemVersion(majorVersion: 25, minorVersion: 9, patchVersion: 0)) == .picker)
        #expect(AddressBook.moreRoute(OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)) == .settings)
        #expect(AddressBook.moreRoute(OperatingSystemVersion(majorVersion: 26, minorVersion: 6, patchVersion: 2)) == .settings)
    }

    @Test func withoutAUsageDescriptionItAnswersDeniedInsteadOfAsking() async {
        #expect(await AddressBook.read(info: [:]) == AddressBook.denied)
    }

    @Test func theReplyIsTheContract() throws {
        let reply = AddressBook.Reply(status: "limited", contacts: [AddressBook.Entry(name: "Ana", phones: ["600"])])
        // JSONEncoder doesn't promise key order; sorted keys make it comparable.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = String(data: try encoder.encode(reply), encoding: .utf8)

        #expect(json == #"{"contacts":[{"name":"Ana","phones":["600"]}],"status":"limited"}"#)
    }
}

