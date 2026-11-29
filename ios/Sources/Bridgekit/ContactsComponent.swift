//
//  ContactsComponent.swift
//  Bridgekit
//
//  The native half of "contacts": reads the address book for the page, with
//  the person's permission. The web half is bridgekit--contacts (rendered
//  by Bridgekit::Contacts); contract in docs/components/contacts.md.
//
//  Web → native:
//    "read"  {}
//  Native → web, as the reply to that "read" message:
//    { status: "authorized" | "limited" | "denied", contacts: [{ name, phones }] }
//
//  Permission is asked here, on the first "read", never earlier: the system
//  prompt shows the app's NSContactsUsageDescription, which the app must
//  set (without it iOS ends the app on the request, so bridgekit answers
//  "denied" and logs a fault instead). iOS asks once per install; after a
//  refusal, or under Screen Time restrictions, every read is "denied" and
//  only Settings can change it. With iOS 18's limited access the read is
//  "limited" and holds just the contacts the person shared.
//
//  Contacts without a name are left out; phones come mobile (or iPhone)
//  first, then in the card's order, each number once; the list keeps the
//  address book's own sort order.
//

import Contacts
import HotwireNative
import UIKit

public final class ContactsComponent: BridgeComponent {
    override public nonisolated class var name: String { "contacts" }

    override public func onReceive(message: Message) {
        switch message.event {
        case "read":
            Task {
                let reply = await AddressBook.read()
                _ = try? await self.reply(with: message.replacing(data: reply))
            }
        default:
            logger.warning("Unknown contacts event: \(message.event)")
        }
    }
}

/// The Contacts pieces, apart from the component so they can be tested alone.
enum AddressBook {
    struct Reply: Encodable, Equatable {
        let status: String
        let contacts: [Entry]
    }

    struct Entry: Encodable, Equatable {
        let name: String
        let phones: [String]
    }

    static let denied = Reply(status: "denied", contacts: [])

    static func read(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) async -> Reply {
        guard info["NSContactsUsageDescription"] != nil else {
            logger.fault("contacts: the app has no NSContactsUsageDescription in its Info.plist, so iOS can't ask")
            return denied
        }

        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
            _ = try? await CNContactStore().requestAccess(for: .contacts)
        }
        guard let status = status(of: CNContactStore.authorizationStatus(for: .contacts)) else { return denied }

        // Enumerating is synchronous and slow on a big address book: off the
        // main thread, with a store of its own.
        return await Task.detached(priority: .userInitiated) {
            do {
                return Reply(status: status, contacts: try entries(in: CNContactStore()))
            } catch {
                logger.error("contacts: reading the address book failed: \(error)")
                return Reply(status: status, contacts: [])
            }
        }.value
    }

    /// What the page is told for each authorization status; nil for no
    /// access at all.
    static func status(of authorization: CNAuthorizationStatus) -> String? {
        switch authorization {
        case .authorized:
            return "authorized"
        case .notDetermined, .denied, .restricted:
            return nil
        default:
            // .limited (iOS 18), and whatever a later iOS adds that still
            // reads: the store returns only what the person shared.
            if #available(iOS 18.0, *), authorization == .limited { return "limited" }
            return nil
        }
    }

    static var keys: [CNKeyDescriptor] { [
        CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
        CNContactPhoneNumbersKey as CNKeyDescriptor
    ] }

    static func entries(in store: CNContactStore) throws -> [Entry] {
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.sortOrder = .userDefault
        var entries: [Entry] = []
        try store.enumerateContacts(with: request) { contact, _ in
            if let entry = entry(for: contact) { entries.append(entry) }
        }
        return entries
    }

    /// One contact as the page gets it, or nil for one without a name.
    static func entry(for contact: CNContact) -> Entry? {
        let name = CNContactFormatter.string(from: contact, style: .fullName)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else { return nil }

        let isMobile = { (labeled: CNLabeledValue<CNPhoneNumber>) in
            [CNLabelPhoneNumberMobile, CNLabelPhoneNumberiPhone].contains(labeled.label ?? "")
        }
        let numbers = contact.phoneNumbers.filter(isMobile) + contact.phoneNumbers.filter { !isMobile($0) }

        var seen = Set<String>()
        let phones = numbers.compactMap { labeled -> String? in
            let phone = labeled.value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let digits = phone.filter { $0.isNumber || $0 == "+" }
            guard !digits.isEmpty, seen.insert(digits).inserted else { return nil }
            return phone
        }
        return Entry(name: name, phones: phones)
    }
}
