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
//    "more"  {}  with limited access: on iOS 18–25 the system's contact
//                access picker, on iOS 26+ the app's page in Settings (the
//                picker shows a blank sheet on iOS 26 devices), to share more
//                contacts, then a read; otherwise a read
//  Native → web, as the reply to that message:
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
import ContactsUI
import HotwireNative
import SwiftUI
import UIKit

public final class ContactsComponent: BridgeComponent {
    override public nonisolated class var name: String { "contacts" }

    override public func onReceive(message: Message) {
        switch message.event {
        case "read":
            answer(message)
        case "more":
            more(message)
        default:
            logger.warning("Unknown contacts event: \(message.event)")
        }
    }

    /// Shares more contacts, where iOS lets the person do it, then reads.
    private func more(_ message: Message) {
        guard AddressBook.offersMore(CNContactStore.authorizationStatus(for: .contacts)) else {
            return answer(message)
        }
        switch AddressBook.moreRoute(ProcessInfo.processInfo.operatingSystemVersion) {
        case .picker:
            guard let presenter = (delegate?.destination as? UIViewController).map(Confirm.topmost),
                  presenter.viewIfLoaded?.window != nil else { return answer(message) }
            AccessPicker.present(from: presenter) { [weak self] in self?.answer(message) }
        case .settings:
            openSettings(then: message)
        }
    }

    /// The app's page in Settings, where Contacts access can be changed;
    /// reads again once the person is back in the app.
    private func openSettings(then message: Message) {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return answer(message) }
        Task { @MainActor in
            guard await UIApplication.shared.open(url) else { return self.answer(message) }
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
                break
            }
            self.answer(message)
        }
    }

    /// Reads (asking first if never asked) and replies to this message.
    private func answer(_ message: Message) {
        Task {
            let reply = await AddressBook.read()
            _ = try? await self.reply(with: message.replacing(data: reply))
        }
    }
}

/// iOS 18's contact access picker, the in-app way to share more contacts
/// with limited access. It's SwiftUI only, so it's hosted in a clear
/// controller presented over the page and dismissed when the picker closes.
@MainActor
enum AccessPicker {
    static func present(from presenter: UIViewController, onFinish: @escaping () -> Void) {
        guard #available(iOS 18.0, *) else { return onFinish() }
        let session = Session(onFinish: onFinish)
        let controller = UIHostingController(rootView: Host(session: session))
        controller.view.backgroundColor = .clear
        controller.modalPresentationStyle = .overFullScreen
        session.host = controller
        presenter.present(controller, animated: false)
    }

    /// Finishes once: the picker's handler and its dismissal can both fire.
    @MainActor
    final class Session {
        weak var host: UIViewController?
        private var finished = false
        private let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func finish() {
            guard !finished else { return }
            finished = true
            let onFinish = onFinish
            host?.dismiss(animated: false) { onFinish() }
        }
    }

    @available(iOS 18.0, *)
    struct Host: View {
        let session: Session
        @State private var isPresented = false

        var body: some View {
            Color.clear
                // ContactsUI calls this handler off the main thread, from an
                // XPC reply: it must not be main-actor isolated (Swift traps on
                // the isolation check), so it hops back to the main actor.
                .contactAccessPicker(isPresented: $isPresented) { @Sendable _ in
                    Task { @MainActor in session.finish() }
                }
                .onAppear { isPresented = true }
                // A dismissal without a pick may not call the handler.
                .onChange(of: isPresented) { _, presented in
                    if !presented { session.finish() }
                }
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

    /// Whether "more" has a picker to offer: only with iOS 18's limited
    /// access. Full access has nothing more to share; no access asks the
    /// normal way through a read.
    static func offersMore(_ authorization: CNAuthorizationStatus) -> Bool {
        if #available(iOS 18.0, *) { return authorization == .limited }
        return false
    }

    /// Where "more" sends the person. The contact access picker shows a
    /// blank sheet on iOS 26 devices (its service quits as it opens; fine in
    /// the simulator), so from iOS 26 it's the app's page in Settings, which
    /// always works. Move the bound once Apple fixes the picker.
    enum MoreRoute: Equatable { case picker, settings }

    static func moreRoute(_ version: OperatingSystemVersion) -> MoreRoute {
        version.majorVersion >= 26 ? .settings : .picker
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
