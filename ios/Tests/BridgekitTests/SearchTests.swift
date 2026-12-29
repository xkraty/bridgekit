import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct SearchTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: SearchComponent

    init() {
        bridge = FakeBridge(destination: screen)
        component = SearchComponent(destination: screen, delegate: bridge)
    }

    private func connect(_ json: String = #"{"query":"","placeholder":"Name or phone"}"#) throws -> UISearchController {
        component.didReceive(message: message("search", "connect", json))
        return try #require(screen.navigationItem.searchController)
    }

    private func type(_ text: String, in search: UISearchController) {
        search.searchBar.text = text
        search.searchResultsUpdater?.updateSearchResults(for: search)
    }

    private func replies() async throws -> [[String: Any]] {
        try await Task.sleep(nanoseconds: 50_000_000)
        return try bridge.replies.filter { $0.event == "connect" }.map { reply in
            try #require(JSONSerialization.jsonObject(with: Data(reply.jsonData.utf8)) as? [String: Any])
        }
    }

    @Test func connectPutsASearchBarInTheNavigationBar() throws {
        let search = try connect()

        #expect(search.searchBar.placeholder == "Name or phone")
        #expect(search.obscuresBackgroundDuringPresentation == false)
        #expect(screen.navigationItem.hidesSearchBarWhenScrolling == false)
        #expect(screen.definesPresentationContext)
        if #available(iOS 16.0, *) {
            #expect(screen.navigationItem.preferredSearchBarPlacement == .stacked)
        }
    }

    @Test func thePagesQueryBecomesTheBarsTextWithoutAReply() async throws {
        let search = try connect(#"{"query":"rita"}"#)

        #expect(search.searchBar.text == "rita")
        #expect(search.searchBar.placeholder == nil)
        #expect(try await replies().isEmpty)
    }

    @Test func theSameConnectTwiceKeepsTheBar() throws {
        let first = try connect()

        let second = try connect(#"{"query":"ana","placeholder":"Name or phone"}"#)

        #expect(second === first)
        #expect(second.searchBar.text == "ana")
    }

    @Test func typingRepliesWithTheTextOncePerChange() async throws {
        let search = try connect()

        type("a", in: search)
        type("an", in: search)
        type("an", in: search)
        type("", in: search)

        let queries = try await replies().map { $0["query"] as? String }
        #expect(queries == ["a", "an", ""])
    }

    @Test func theSearchKeyRepliesWithSubmit() async throws {
        let search = try connect()
        search.searchBar.text = "ana"

        search.searchBar.delegate?.searchBarSearchButtonClicked?(search.searchBar)

        let reply = try #require(try await replies().last)
        #expect(reply["query"] as? String == "ana")
        #expect(reply["submit"] as? Bool == true)
    }

    @Test func aTypedReplyCarriesNoSubmit() async throws {
        let search = try connect()

        type("ana", in: search)

        let reply = try #require(try await replies().last)
        #expect(reply["submit"] == nil)
    }

    @Test func disconnectRemovesTheBar() throws {
        _ = try connect()

        component.didReceive(message: message("search", "disconnect"))

        #expect(screen.navigationItem.searchController == nil)
    }

    @Test func disconnectLeavesABarItDidNotPut() throws {
        _ = try connect()
        let mine = UISearchController(searchResultsController: nil)
        screen.navigationItem.searchController = mine

        component.didReceive(message: message("search", "disconnect"))

        #expect(screen.navigationItem.searchController === mine)
    }

    // MARK: - In the bottom toolbar

    private let toolbar = #"{"query":"","placeholder":"Name or phone","placement":"toolbar"}"#

    @Test func theToolbarPlacementShowsTheToolbarOnAnIPhone() throws {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .phone else { return }
        let navigation = UINavigationController(rootViewController: screen)

        _ = try connect(toolbar)
        #expect(screen.navigationItem.preferredSearchBarPlacement == .integratedButton)
        #expect(!navigation.isToolbarHidden)
        #expect(screen.toolbarItems?.last === screen.navigationItem.searchBarPlacementBarButtonItem)

        component.didReceive(message: message("search", "disconnect"))
        #expect(navigation.isToolbarHidden)
    }

    @Test func aScreenWithATabBarKeepsTheSearchUnderTheTitle() throws {
        guard #available(iOS 16.0, *) else { return }
        let navigation = UINavigationController(rootViewController: screen)
        let tabs = UITabBarController()
        tabs.viewControllers = [navigation]

        _ = try connect(toolbar)

        #expect(screen.navigationItem.preferredSearchBarPlacement == .stacked)
        #expect(navigation.isToolbarHidden)
    }

    @Test func theToolbarStaysForTheSearchWhenItsButtonsGo() throws {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .phone else { return }
        let navigation = UINavigationController(rootViewController: screen)
        let buttons = ToolbarComponent(destination: screen, delegate: bridge)
        _ = try connect(toolbar)

        buttons.didReceive(message: message("toolbar", "connect", #"{"more":"More","items":[{"title":"Call","iosIcon":"phone"}]}"#))
        #expect(screen.toolbarItems?.count == 3)
        #expect(screen.toolbarItems?.last === screen.navigationItem.searchBarPlacementBarButtonItem)

        buttons.didReceive(message: message("toolbar", "disconnect"))
        #expect(screen.toolbarItems?.last === screen.navigationItem.searchBarPlacementBarButtonItem)
        #expect(!navigation.isToolbarHidden)
    }

    @Test func anUnknownPlacementIsTheTitle() throws {
        guard #available(iOS 16.0, *) else { return }
        _ = try connect(#"{"query":"","placement":"moon"}"#)

        #expect(screen.navigationItem.preferredSearchBarPlacement == .stacked)
    }
}
