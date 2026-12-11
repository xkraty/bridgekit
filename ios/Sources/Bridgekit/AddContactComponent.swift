//
//  AddContactComponent.swift
//  Bridgekit
//
//  The native half of "add-contact": the system's new-contact card, filled
//  in from the page, which the person can edit and save to the address
//  book. The web half is bridgekit--add-contact (rendered by
//  Bridgekit::AddContact); contract in docs/components/add-contact.md.
//
//  Web → native:
//    "add"  { givenName?, familyName?, organization?, jobTitle?, phones?, emails?, url?, note?,
//             address?: { street?, city?, postalCode?, region?, country? } }
//  Native → web, the reply:
//    { status: "saved" | "cancelled" | "unavailable" }
//
//  CNContactViewController(forNewContact:) saves through the system's own
//  card, so the app needs no Contacts permission. "note" is left out:
//  writing notes needs an entitlement Apple grants on request.
//

import Contacts
import ContactsUI
import HotwireNative
import UIKit

public final class AddContactComponent: BridgeComponent {
    override public nonisolated class var name: String { "add-contact" }

    private var session: NewContact.Session?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "add":
            guard let request: NewContact.Request = message.data() else { return }
            add(request, for: message)
        default:
            logger.warning("Unknown add-contact event: \(message.event)")
        }
    }

    private func add(_ request: NewContact.Request, for message: Message) {
        guard session == nil, let presenter = viewController.map(Confirm.topmost) else {
            return reply(with: message.replacing(data: NewContact.Reply(status: "unavailable")))
        }
        let card = CNContactViewController(forNewContact: NewContact.contact(from: request))
        let session = NewContact.Session { [weak self] saved in
            self?.session = nil
            self?.reply(with: message.replacing(data: NewContact.Reply(status: saved ? "saved" : "cancelled")))
        }
        card.delegate = session
        self.session = session
        let navigation = UINavigationController(rootViewController: card)
        navigation.presentationController?.delegate = session
        presenter.present(navigation, animated: true)
    }
}

@MainActor
enum NewContact {
    struct Request: Decodable, Sendable {
        var givenName: String?
        var familyName: String?
        var organization: String?
        var jobTitle: String?
        var phones: [String]?
        var emails: [String]?
        var url: String?
        var note: String?
        var address: Address?
    }

    struct Address: Decodable, Sendable {
        var street: String?
        var city: String?
        var postalCode: String?
        var region: String?
        var country: String?
    }

    struct Reply: Encodable, Equatable {
        let status: String
    }

    nonisolated static func contact(from request: Request) -> CNMutableContact {
        let contact = CNMutableContact()
        contact.givenName = request.givenName ?? ""
        contact.familyName = request.familyName ?? ""
        contact.organizationName = request.organization ?? ""
        contact.jobTitle = request.jobTitle ?? ""
        if contact.givenName.isEmpty, contact.familyName.isEmpty, !contact.organizationName.isEmpty {
            contact.contactType = .organization
        }
        contact.phoneNumbers = (request.phones ?? []).filter { !$0.isEmpty }.map {
            CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: $0))
        }
        contact.emailAddresses = (request.emails ?? []).filter { !$0.isEmpty }.map {
            CNLabeledValue(label: CNLabelWork, value: $0 as NSString)
        }
        if let url = request.url, !url.isEmpty {
            contact.urlAddresses = [CNLabeledValue(label: CNLabelURLAddressHomePage, value: url as NSString)]
        }
        if let address = request.address {
            let postal = CNMutablePostalAddress()
            postal.street = address.street ?? ""
            postal.city = address.city ?? ""
            postal.postalCode = address.postalCode ?? ""
            postal.state = address.region ?? ""
            postal.country = address.country ?? ""
            contact.postalAddresses = [CNLabeledValue(label: CNLabelWork, value: postal)]
        }
        return contact
    }

    /// The card's delegate: a contact back means saved, none cancelled.
    @MainActor
    final class Session: NSObject, @preconcurrency CNContactViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
        private var onFinish: ((Bool) -> Void)?

        init(onFinish: @escaping (Bool) -> Void) {
            self.onFinish = onFinish
        }

        func finish(saved: Bool) {
            guard let onFinish else { return }
            self.onFinish = nil
            onFinish(saved)
        }

        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {
            viewController.dismiss(animated: true)
            finish(saved: contact != nil)
        }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            finish(saved: false)
        }
    }
}
