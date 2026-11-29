import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct SegmentsTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: SegmentsComponent

    init() {
        bridge = FakeBridge(destination: screen)
        component = SegmentsComponent(destination: screen, delegate: bridge)
    }

    @Test func tappingASegmentRepliesWithItsIndex() async throws {
        component.didReceive(message: message("segments", "connect", #"{"items":[{"title":"Día","selected":true},{"title":"Semana"}]}"#))
        let control = try #require(screen.navigationItem.titleView as? UISegmentedControl)

        control.selectedSegmentIndex = 1
        control.actionForSegment(at: 1)?.performWithSender(control, target: nil)
        try await Task.sleep(for: .milliseconds(50))

        #expect(bridge.replies.last?.jsonData == #"{"index":1}"#)
    }

    @Test func connectPutsASegmentedControlInTheTitle() throws {
        component.didReceive(message: message("segments", "connect", #"{"title":"Vista","items":[{"title":"Día","selected":true},{"title":"Semana"}]}"#))

        let control = try #require(screen.navigationItem.titleView as? UISegmentedControl)
        #expect(control.numberOfSegments == 2)
        #expect(control.titleForSegment(at: 1) == "Semana")
        #expect(control.selectedSegmentIndex == 0)
        #expect(control.accessibilityLabel == "Vista")
    }

    @Test func showsAtMostThree() {
        let items = (0..<5).map { Picker.Item(title: "S\($0)") }

        #expect(Segments.control(for: items, label: nil) { _ in }.numberOfSegments == 3)
    }

    @Test func noSelectedItemSelectsNoSegment() {
        let control = Segments.control(for: [Picker.Item(title: "Día")], label: nil) { _ in }

        #expect(control.selectedSegmentIndex == UISegmentedControl.noSegment)
    }

    @Test func anIconReplacesTheTitle() {
        let control = Segments.control(for: [Picker.Item(title: "Día", iosIcon: "calendar")], label: nil) { _ in }

        #expect(control.imageForSegment(at: 0) != nil)
        #expect(control.imageForSegment(at: 0)?.accessibilityLabel == "Día")
    }

    @Test func theSameSegmentsTwiceKeepTheControl() throws {
        let json = #"{"items":[{"title":"Día","selected":true},{"title":"Semana"}]}"#
        component.didReceive(message: message("segments", "connect", json))
        let first = try #require(screen.navigationItem.titleView)

        component.didReceive(message: message("segments", "connect", json))

        #expect(screen.navigationItem.titleView === first)
    }

    @Test func disconnectPutsThePlainTitleBack() {
        component.didReceive(message: message("segments", "connect", #"{"items":[{"title":"Día"}]}"#))
        component.didReceive(message: message("segments", "disconnect"))

        #expect(screen.navigationItem.titleView == nil)
    }
}
