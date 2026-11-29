//
//  ContactPickerComponent.swift
//  Bridgekit
//
//  The native half of "contact-picker": a web button opens the system
//  contact picker, and the contact picked fills the form. The web half is
//  bridgekit--contact-picker (rendered by Bridgekit::ContactPicker);
//  contract in docs/components/contact-picker.md.
//
//  Web → native:
//    "pick"  { fields: ["name", "givenName", "familyName", "phone", "email"] }
//  Native → web, as the reply to that "pick" message (none on cancel):
//    { name?, givenName?, familyName?, phone?, email? }  only the fields asked for
//
//  CNContactPickerViewController runs out of process and hands back only
//  what the person picked, so the app needs no Contacts permission (and no
//  NSContactsUsageDescription).
//
//  Several numbers: when the page asks for a phone and the contact has more
//  than one, the picker opens the contact's card and the person taps the
//  number. Only phone numbers are tappable there; the email is then the
//  contact's first. With no phone asked for, the same goes for emails. A
//  phone the person didn't choose is the mobile one, else the first.
//

import Contacts
import ContactsUI
import HotwireNative
import UIKit

public final class ContactPickerComponent: BridgeComponent {
    override public nonisolated class var name: String { "contact-picker" }

    /// The picker's delegate, kept alive while the picker is up (its
    /// delegate property is weak).
    private var session: ContactPick.Session?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "pick":
            guard let request: ContactPick.Request = message.data() else { return }
            pick(request, for: message)
        default:
            logger.warning("Unknown contact-picker event: \(message.event)")
        }
    }

    private func pick(_ request: ContactPick.Request, for message: Message) {
        // One picker at a time. Checked on screen rather than through
        // `session`, so a picker that went away without a callback can't
        // block the next pick.
        guard let presenter = viewController.map(Confirm.topmost),
              !(presenter is CNContactPickerViewController) else { return }

        let picker = CNContactPickerViewController()
        ContactPick.configure(picker, for: request.fields)
        let session = ContactPick.Session(fields: request.fields) { [weak self] contact in
            if let contact {
                self?.reply(with: message.replacing(data: contact))
            }
            self?.session = nil
        }
        picker.delegate = session
        self.session = session
        presenter.present(picker, animated: true)
    }
}

/// The Contacts pieces, apart from the component so they can be tested alone.
@MainActor
enum ContactPick {
    struct Request: Decodable {
        let fields: [String]
    }

    /// The reply. Fields the page didn't ask for stay nil and are left out.
    struct Contact: Encodable, Equatable {
        var name: String?
        var givenName: String?
        var familyName: String?
        var phone: String?
        var email: String?
    }

    /// The property the person chooses on the contact's card when there are
    /// several: the phone if asked for, else the email.
    static func chosenKey(for fields: [String]) -> String? {
        if fields.contains("phone") { return CNContactPhoneNumbersKey }
        if fields.contains("email") { return CNContactEmailAddressesKey }
        return nil
    }

    static func configure(_ picker: CNContactPickerViewController, for fields: [String]) {
        var shown: [String] = []
        if fields.contains("phone") { shown.append(CNContactPhoneNumbersKey) }
        if fields.contains("email") { shown.append(CNContactEmailAddressesKey) }
        if !shown.isEmpty { picker.displayedPropertyKeys = shown }

        guard let key = chosenKey(for: fields) else { return }
        // One value or none: the contact itself is the pick. More: its card
        // opens and only that key's values can be tapped.
        picker.predicateForSelectionOfContact = NSPredicate(format: "%K.@count <= 1", key)
        picker.predicateForSelectionOfProperty = NSPredicate(format: "key == %@", key)
    }

    /// The reply for `contact`. `chosen` is the value tapped on its card (a
    /// CNPhoneNumber or an email String), if any.
    static func contact(from contact: CNContact, chosen: Any? = nil, fields: [String]) -> Contact {
        let wanted = Set(fields)
        var reply = Contact()

        if wanted.contains("name") {
            reply.name = contact.areKeysAvailable([CNContactFormatter.descriptorForRequiredKeys(for: .fullName)])
                ? CNContactFormatter.string(from: contact, style: .fullName)?.nonEmpty
                : nil
        }
        if wanted.contains("givenName"), contact.isKeyAvailable(CNContactGivenNameKey) {
            reply.givenName = contact.givenName.nonEmpty
        }
        if wanted.contains("familyName"), contact.isKeyAvailable(CNContactFamilyNameKey) {
            reply.familyName = contact.familyName.nonEmpty
        }
        if wanted.contains("phone") {
            reply.phone = (chosen as? CNPhoneNumber)?.stringValue.nonEmpty ?? preferredPhone(of: contact)
        }
        if wanted.contains("email") {
            reply.email = (chosen as? String)?.nonEmpty ?? firstEmail(of: contact)
        }
        return reply
    }

    static func preferredPhone(of contact: CNContact) -> String? {
        guard contact.isKeyAvailable(CNContactPhoneNumbersKey) else { return nil }
        let phones = contact.phoneNumbers
        let mobile = phones.first { [CNLabelPhoneNumberMobile, CNLabelPhoneNumberiPhone].contains($0.label) }
        return (mobile ?? phones.first)?.value.stringValue.nonEmpty
    }

    static func firstEmail(of contact: CNContact) -> String? {
        guard contact.isKeyAvailable(CNContactEmailAddressesKey) else { return nil }
        return (contact.emailAddresses.first?.value as String?)?.nonEmpty
    }

    /// CNContactPickerDelegate needs an NSObject; the component isn't one.
    /// The picker calls it on the main thread.
    @MainActor
    final class Session: NSObject, @preconcurrency CNContactPickerDelegate {
        private let fields: [String]
        private let onFinish: (Contact?) -> Void

        init(fields: [String], onFinish: @escaping (Contact?) -> Void) {
            self.fields = fields
            self.onFinish = onFinish
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            onFinish(ContactPick.contact(from: contact, fields: fields))
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            onFinish(ContactPick.contact(from: contactProperty.contact, chosen: contactProperty.value, fields: fields))
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            onFinish(nil)
        }
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
