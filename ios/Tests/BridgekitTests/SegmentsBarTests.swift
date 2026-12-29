import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct SegmentsBarTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: SegmentsBarComponent

    init() {
        bridge = FakeBridge(destination: screen)
        component = SegmentsBarComponent(destination: screen, delegate: bridge)
    }

    private var bars: [SegmentsBar] { screen.view.subviews.compactMap { $0 as? SegmentsBar } }

    private func connect(selected: Int = 0) {
        let items = ["Profile", "History"].enumerated().map { #"{"title":"\#($1)","selected":\#($0 == selected)}"# }
        component.didReceive(message: message("segments-bar", "connect", #"{"title":"Contact","items":[\#(items.joined(separator: ","))]}"#))
    }

    @Test func connectAddsABarUnderTheTitle() throws {
        screen.title = "Anna"
        connect()

        let control = try #require(bars.first?.control)
        #expect(control.numberOfSegments == 2)
        #expect(control.selectedSegmentIndex == 0)
        #expect(control.accessibilityLabel == "Contact")
        #expect(screen.navigationItem.titleView == nil)
        #expect(screen.additionalSafeAreaInsets.top == SegmentsBar.height)
    }

    @Test func anotherSelectionKeepsTheControl() throws {
        connect()
        let first = try #require(bars.first)
        connect(selected: 1)

        #expect(bars.count == 1)
        #expect(bars.first === first)
        #expect(first.control.selectedSegmentIndex == 1)
        #expect(screen.additionalSafeAreaInsets.top == SegmentsBar.height)
    }

    @Test func otherSegmentsReplaceTheBar() {
        connect()
        component.didReceive(message: message("segments-bar", "connect", #"{"items":[{"title":"Day"},{"title":"Week"},{"title":"Month"}]}"#))

        #expect(bars.count == 1)
        #expect(bars.first?.control.numberOfSegments == 3)
        #expect(screen.additionalSafeAreaInsets.top == SegmentsBar.height)
    }

    @Test func disconnectGivesTheSpaceBack() {
        screen.additionalSafeAreaInsets.top = 10
        connect()
        component.didReceive(message: message("segments-bar", "disconnect"))
        component.didReceive(message: message("segments-bar", "disconnect"))

        #expect(bars.isEmpty)
        #expect(screen.additionalSafeAreaInsets.top == 10)
    }

    @available(iOS 16.0, *) // performWithSender
    @Test func tappingASegmentRepliesWithItsIndex() async throws {
        connect()
        let control = try #require(bars.first?.control)
        control.actionForSegment(at: 1)?.performWithSender(control, target: nil)
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(bridge.replies.last?.jsonData == #"{"index":1}"#)
    }

    @Test func showsAtMostFive() {
        let items = (0..<7).map { Picker.Item(title: "S\($0)") }

        #expect(Segments.control(for: items, label: nil, limit: SegmentsBar.limit) { _ in }.numberOfSegments == 5)
    }
}
