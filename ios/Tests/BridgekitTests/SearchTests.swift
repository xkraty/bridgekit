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
}
