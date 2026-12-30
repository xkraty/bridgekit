import Foundation
import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct AutocompleteTests {
    private final class Replies { var all: [Autocomplete.Reply] = [] }

    private func sheet(value: String? = "", replies: Replies = Replies()) -> Autocomplete.Sheet {
        let request = Autocomplete.Request(title: "Invited by", placeholder: "Search by name", value: value)
        let sheet = Autocomplete.Sheet(request: request) { replies.all.append($0) }
        sheet.loadViewIfNeeded()
        return sheet
    }

    private let nobody = Autocomplete.Option(value: "", title: "Nobody")
    private let rita = Autocomplete.Option(value: "7", title: "Rita", subtitle: "Milano", initials: "RP", color: "#336699")

    @Test func decodesTheMessages() throws {
        let request = try #require(message("autocomplete", "open", #"{"title":"Invited by","value":"7"}"#).data() as Autocomplete.Request?)
        #expect(request == Autocomplete.Request(title: "Invited by", value: "7"))

        let results = try #require(message("autocomplete", "results", #"""
        {"query":"ri","options":[{"value":"7","title":"Rita","image":"https://example.test/a.png","iosIcon":"person","androidIcon":"ic_person"}],"note":"More"}
        """#).data() as Autocomplete.Results?)
        #expect(results.options.first?.image == URL(string: "https://example.test/a.png"))
        #expect(results.options.first?.iosIcon == "person")
        #expect(results.note == "More")
    }

    @Test func listsTheOptionsAndMarksTheChosenOne() throws {
        let sheet = sheet(value: "7")
        sheet.show(.init(query: "", options: [nobody, rita], note: "Type to find the rest"))

        #expect(sheet.title == "Invited by")
        #expect(sheet.search.searchBar.placeholder == "Search by name")
        #expect(sheet.tableView.numberOfRows(inSection: 0) == 2)
        #expect(sheet.tableView(sheet.tableView, titleForFooterInSection: 0) == "Type to find the rest")
        let cells = (0...1).map { sheet.tableView(sheet.tableView, cellForRowAt: IndexPath(row: $0, section: 0)) }
        #expect(cells.map(\.accessoryType) == [.none, .checkmark])
        #expect((cells[1].contentConfiguration as? UIListContentConfiguration)?.secondaryText == "Milano")
    }

    @Test func nothingChosenMarksTheNoneRow() {
        let sheet = sheet(value: "")
        sheet.show(.init(query: "", options: [nobody, rita]))
        #expect(sheet.tableView(sheet.tableView, cellForRowAt: IndexPath(row: 0, section: 0)).accessoryType == .checkmark)
    }

    @Test func spinsUntilTheFirstOptionsAndSaysWhyThereAreNone() throws {
        let sheet = sheet()
        let placeholder = try #require(sheet.tableView.backgroundView as? Autocomplete.Placeholder)
        #expect(placeholder.spinner.isAnimating)

        sheet.show(.init(query: "", options: [], note: "No results"))
        #expect(!placeholder.spinner.isAnimating)
        #expect(placeholder.label.text == "No results")

        sheet.show(.init(query: "", options: [rita], note: "More"))
        #expect(placeholder.label.text == nil)
    }

    @Test func reportsTheTextOnceAndDropsOptionsForAnOlderOne() {
        let replies = Replies()
        let sheet = sheet(replies: replies)
        sheet.search.searchBar.text = "ri"
        sheet.updateSearchResults(for: sheet.search)
        sheet.updateSearchResults(for: sheet.search)
        #expect(replies.all == [.init(status: "typing", query: "ri")])

        sheet.show(.init(query: "r", options: [nobody]))
        #expect(sheet.results == nil)
        sheet.show(.init(query: "ri", options: [rita]))
        #expect(sheet.results?.options == [rita])
    }

    @Test func answersOnceWithTheRowTapped() {
        let replies = Replies()
        let sheet = sheet(replies: replies)
        sheet.show(.init(query: "", options: [nobody, rita]))
        #expect(sheet.isOpen)
        sheet.tableView(sheet.tableView, didSelectRowAt: IndexPath(row: 1, section: 0))
        // Still in memory, as UIKit can keep it: the field must open again.
        #expect(!sheet.isOpen)
        sheet.close()
        #expect(replies.all == [.init(status: "picked", value: "7")])
    }

    @Test func standsAtHalfHeightOrFull() {
        let sheet = sheet()
        let navigation = sheet.wrapped()
        #expect(navigation.sheetPresentationController?.detents.count == 2)
        #expect(navigation.sheetPresentationController?.prefersGrabberVisible == true)
    }

    @Test func aPictureIsRoundAndCoversItsPlace() async throws {
        #expect(Autocomplete.Avatar.fill(CGSize(width: 200, height: 100), scale: 3) == CGSize(width: 240, height: 120))

        let picture = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 100)).image { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 200, height: 100)) }
        let data = try #require(picture.pngData())
        let fetch = Autocomplete.Avatar.fetch
        defer { Autocomplete.Avatar.fetch = fetch }
        Autocomplete.Avatar.fetch = { _ in data }

        let url = try #require(URL(string: "https://example.test/\(UUID().uuidString).png"))
        let image = await Autocomplete.Avatar.load(url)
        #expect(image?.size == CGSize(width: 40, height: 40))
        #expect(Autocomplete.Avatar.cached(url) === image)
    }
}
