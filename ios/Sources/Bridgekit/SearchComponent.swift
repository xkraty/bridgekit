//
//  SearchComponent.swift
//  Bridgekit
//
//  The native half of "search": a search bar in the navigation bar that
//  drives the page's own search form. The web half is bridgekit--search
//  (rendered by Bridgekit::Search); contract in docs/components/search.md.
//
//  Web → native:
//    "connect"    { query, placeholder?, placement? }  the form field's value and
//                 placeholder; placement: "toolbar" or, by default, under the title
//    "disconnect" remove the bar
//  Native → web, as the reply to "connect":
//    { query, submit? }  the bar's text whenever it changes (typing, the
//                clear button, Cancel); submit: true on the keyboard's Search
//
//  A UISearchController on the screen's navigation item, stacked under the
//  title and kept when scrolling, as in Contacts. It doesn't dim the page
//  while searching, so the results the page loads can be tapped. The web
//  does the searching: this only reports the text, once per change.
//
//  placement "toolbar" is iOS 26's search button in the bottom toolbar,
//  which opens into the field. It is for a screen without a tab bar, on an
//  iPhone: anywhere else the bar is under the title as usual.
//
//  The page resends "connect" on every load and on a cache restore: the
//  same screen keeps its bar, and the page's query (the field's value)
//  becomes the bar's text.
//

import HotwireNative
import UIKit

public final class SearchComponent: BridgeComponent {
    override public nonisolated class var name: String { "search" }

    private var search: SearchBar?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: SearchBar.Request = message.data() else { return }
            show(request)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown search event: \(message.event)")
        }
    }

    override public func onViewWillAppear() {
        if search != nil { viewController?.updateBottomBar() }
    }

    override public func onViewWillDisappear() {
        if search != nil { viewController?.leaveBottomBar() }
    }

    private func show(_ request: SearchBar.Request) {
        guard let viewController else { return }
        let search = self.search ?? SearchBar { [weak self] query in
            self?.reply(to: "connect", with: query)
        }
        search.update(with: request)
        search.install(in: viewController, placement: request.placement)
        self.search = search
    }

    private func remove() {
        if let viewController { search?.uninstall(from: viewController) }
        search = nil
    }
}

/// The search controller and what it reports, apart from the component so
/// it can be tested alone.
@MainActor
final class SearchBar: NSObject, UISearchResultsUpdating, UISearchBarDelegate {
    enum Placement: String, Decodable {
        case title, toolbar
    }

    struct Request: Decodable, Equatable {
        var query = ""
        var placeholder: String?
        var placement: Placement = .title

        init(query: String = "", placeholder: String? = nil, placement: Placement = .title) {
            self.query = query
            self.placeholder = placeholder
            self.placement = placement
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            query = try container.decodeIfPresent(String.self, forKey: .query) ?? ""
            placeholder = try container.decodeIfPresent(String.self, forKey: .placeholder)
            placement = (try? container.decodeIfPresent(Placement.self, forKey: .placement)) ?? .title
        }

        private enum CodingKeys: String, CodingKey {
            case query, placeholder, placement
        }
    }

    struct Query: Encodable, Equatable {
        let query: String
        var submit: Bool?
    }

    let controller = UISearchController(searchResultsController: nil)
    private let onQuery: (Query) -> Void
    /// The text the page has: the last one reported, or the one it sent.
    private(set) var query = ""

    init(onQuery: @escaping (Query) -> Void) {
        self.onQuery = onQuery
        super.init()
        controller.searchResultsUpdater = self
        controller.obscuresBackgroundDuringPresentation = false
        controller.searchBar.delegate = self
        controller.searchBar.autocorrectionType = .no
        controller.searchBar.spellCheckingType = .no
    }

    /// The page's query becomes the bar's text, without reporting it back
    /// (setting the text calls updateSearchResults, so query goes first).
    func update(with request: Request) {
        controller.searchBar.placeholder = request.placeholder
        query = request.query
        if controller.searchBar.text != request.query {
            controller.searchBar.text = request.query
        }
    }

    /// Idempotent: installing the bar a screen has does nothing.
    func install(in viewController: UIViewController, placement: Placement = .title) {
        let navigationItem = viewController.navigationItem
        guard navigationItem.searchController !== controller else { return }

        navigationItem.searchController = controller
        navigationItem.hidesSearchBarWhenScrolling = false
        if #available(iOS 16.0, *) {
            navigationItem.preferredSearchBarPlacement = .stacked
        }
        if #available(iOS 26.0, *), placement == .toolbar, Self.toolbarFits(viewController) {
            navigationItem.preferredSearchBarPlacement = .integratedButton
        }
        viewController.definesPresentationContext = true
        viewController.setBottomBarButtons(viewController.bottomBarButtons, animated: false)
    }

    /// An iPhone screen whose tab bar is hidden, as for toolbar: UIKit
    /// stacks a toolbar above a tab bar, and an iPad has no toolbar search.
    static func toolbarFits(_ viewController: UIViewController) -> Bool {
        guard viewController.traitCollection.userInterfaceIdiom == .phone,
              let navigationController = viewController.navigationController else { return false }
        return navigationController.tabBarController == nil ||
            navigationController.viewControllers.dropFirst().contains { $0.hidesBottomBarWhenPushed }
    }

    /// Removes the bar only if it is still this one.
    func uninstall(from viewController: UIViewController) {
        guard viewController.navigationItem.searchController === controller else { return }
        if controller.isActive { controller.isActive = false }
        viewController.navigationItem.searchController = nil
        viewController.setBottomBarButtons(viewController.bottomBarButtons, animated: false)
    }

    func updateSearchResults(for searchController: UISearchController) {
        report(searchController.searchBar.text ?? "", submit: false)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        report(searchBar.text ?? "", submit: true)
    }

    private func report(_ text: String, submit: Bool) {
        guard submit || text != query else { return }
        query = text
        onQuery(Query(query: text, submit: submit ? true : nil))
    }
}
