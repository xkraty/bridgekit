//
//  SaveContactComponent.swift
//  Bridgekit
//
//  The native half of "save-contact": saves a contact to the address book
//  without a screen, unless the phone already has its number, and asks for
//  the permission that takes. The web half is bridgekit--save-contact
//  (rendered by Bridgekit::SaveContact); contract in
//  docs/components/save-contact.md.
//
//  Web → native:
//    "save"  add-contact's contact
//    "ask"   {}
//  Native → web, the replies:
//    to "save"  { status: "saved" | "exists" | "cancelled" | "denied" | "unavailable" }
//    to "ask"   { status: "authorized" | "limited" | "denied" }
//
//  "save" never asks for permission. With iOS 18's limited access the app
//  can't see whether the phone has the number, so the system's new-contact
//  card opens instead and the person decides. "ask" needs the app's
//  NSContactsUsageDescription, like "contacts".
//

import Contacts
import ContactsUI
import HotwireNative
import UIKit

public final class SaveContactComponent: BridgeComponent {
    override public nonisolated class var name: String { "save-contact" }

    private var session: NewContact.Session?

    override public func onReceive(message: Message) {
        switch message.event {
        case "save":
            guard let request: NewContact.Request = message.data() else { return answer(message, "unavailable") }
            save(request, for: message)
        case "ask":
            Task { answer(message, await SavedContact.ask()) }
        default:
            logger.warning("Unknown save-contact event: \(message.event)")
        }
    }

    private func save(_ request: NewContact.Request, for message: Message) {
        switch SavedContact.way(for: AddressBook.status(of: CNContactStore.authorizationStatus(for: .contacts))) {
        case .none:
            answer(message, "denied")
        case .card:
            showCard(request, for: message)
        case .silent:
            Task { answer(message, await SavedContact.save(request)) }
        }
    }

    private func showCard(_ request: NewContact.Request, for message: Message) {
        guard session == nil, let presenter = (delegate?.destination as? UIViewController).map(Confirm.topmost) else {
            return answer(message, "unavailable")
        }
        let card = CNContactViewController(forNewContact: NewContact.contact(from: request))
        let session = NewContact.Session { [weak self] saved in
            self?.session = nil
            self?.answer(message, saved ? "saved" : "cancelled")
        }
        card.delegate = session
        self.session = session
        let navigation = UINavigationController(rootViewController: card)
        navigation.presentationController?.delegate = session
        presenter.present(navigation, animated: true)
    }

    private func answer(_ message: Message, _ status: String) {
        reply(with: message.replacing(data: NewContact.Reply(status: status)))
    }
}

/// The Contacts pieces, apart from the component so they can be tested alone.
enum SavedContact {
    enum Way: Equatable { case silent, card, none }

    /// How to save for what AddressBook.status says: "authorized",
    /// "limited", or nil for no access.
    static func way(for status: String?) -> Way {
        switch status {
        case "authorized": return .silent
        case "limited": return .card
        default: return .none
        }
    }

    /// Asks if iOS never did, and says where the access stands.
    static func ask(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) async -> String {
        guard info["NSContactsUsageDescription"] != nil else {
            logger.fault("save-contact: the app has no NSContactsUsageDescription in its Info.plist, so iOS can't ask")
            return "denied"
        }
        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
            _ = try? await CNContactStore().requestAccess(for: .contacts)
        }
        return AddressBook.status(of: CNContactStore.authorizationStatus(for: .contacts)) ?? "denied"
    }

    /// Off the main thread: both the search and the save are synchronous.
    static func save(_ request: NewContact.Request) async -> String {
        await Task.detached(priority: .userInitiated) {
            write(NewContact.contact(from: request), to: CNContactStore())
        }.value
    }

    /// Goes through the address book itself: CNContact's phone number
    /// predicate doesn't find a +34 number that is there.
    private nonisolated static func has(_ numbers: [String], in store: CNContactStore) throws -> Bool {
        guard !numbers.isEmpty else { return false }
        var found = false
        let request = CNContactFetchRequest(keysToFetch: [CNContactPhoneNumbersKey as CNKeyDescriptor])
        try store.enumerateContacts(with: request) { contact, stop in
            found = contact.phoneNumbers.contains { known in
                numbers.contains { sameNumber($0, known.value.stringValue) }
            }
            stop.pointee = ObjCBool(found)
        }
        return found
    }

    /// Whether two ways of writing a number are the same one, with or
    /// without the country's code ("+34 600 11 12 22", "600111222").
    nonisolated static func sameNumber(_ one: String, _ other: String) -> Bool {
        let (one, other) = (digits(one), digits(other))
        guard one != other else { return !one.isEmpty }
        return min(one.count, other.count) >= 7 && (one.hasSuffix(other) || other.hasSuffix(one))
    }

    /// Its digits, without the zeros a national or a 00 number starts with.
    private nonisolated static func digits(_ number: String) -> String {
        let digits: String = number.compactMap(\.wholeNumberValue).map(String.init).joined()
        let zero: Character = "0"
        return String(digits.drop(while: { $0 == zero }))
    }

    private nonisolated static func write(_ contact: CNMutableContact, to store: CNContactStore) -> String {
        do {
            let numbers = contact.phoneNumbers.map(\.value.stringValue)
            if try has(numbers, in: store) { return "exists" }
            let save = CNSaveRequest()
            save.add(contact, toContainerWithIdentifier: nil)
            try store.execute(save)
            return "saved"
        } catch {
            logger.error("save-contact: saving failed: \(error)")
            return "unavailable"
        }
    }
}
