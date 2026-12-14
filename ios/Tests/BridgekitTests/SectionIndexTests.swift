import HotwireNative
import Testing
import UIKit
@testable import Bridgekit

@MainActor
struct SectionIndexTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: SectionIndexComponent

    static let letters = ##"{"label":"Jump to a letter","haptic":"selection","entries":[{"title":"A","live":true},{"title":"B","live":false},{"title":"C","live":true},{"title":"#","label":"Other","live":true}]}"##

    init() {
        bridge = FakeBridge(destination: screen)
        component = SectionIndexComponent(destination: screen, delegate: bridge)
        screen.loadViewIfNeeded()
    }

    private var strips: [SectionIndex.Strip] { screen.view.subviews.compactMap { $0 as? SectionIndex.Strip } }

    @Test func connectAddsAStripWithALabelPerEntry() throws {
        component.didReceive(message: message("section-index", "connect", Self.letters))

        let strip = try #require(strips.first)
        #expect(strip.labels.map(\.text) == ["A", "B", "C", "#"])
        #expect(strip.accessibilityLabel == "Jump to a letter")
        #expect(strip.accessibilityTraits.contains(.adjustable))
    }

    @Test func emptyLettersAreDimmed() throws {
        component.didReceive(message: message("section-index", "connect", Self.letters))

        let labels = try #require(strips.first).labels
        #expect(labels[1].textColor == .tertiaryLabel)
        #expect(labels[0].textColor != .tertiaryLabel)
    }

    @Test func anUpdateKeepsTheStrip() throws {
        component.didReceive(message: message("section-index", "connect", Self.letters))
        let first = try #require(strips.first)

        component.didReceive(message: message("section-index", "connect", #"{"entries":[{"title":"A","live":true}]}"#))
        #expect(strips.count == 1)
        #expect(strips.first === first)
        #expect(first.labels.map(\.text) == ["A"])
    }

    @Test func noLiveEntryMeansNoStrip() {
        component.didReceive(message: message("section-index", "connect", #"{"entries":[{"title":"A","live":false}]}"#))
        #expect(strips.isEmpty)
    }

    @Test func disconnectRemovesIt() {
        component.didReceive(message: message("section-index", "connect", Self.letters))
        component.didReceive(message: message("section-index", "disconnect"))
        #expect(strips.isEmpty)
    }

    @Test func scrubbingJumpsOncePerLiveEntryAndSkipsEmptyOnes() throws {
        component.didReceive(message: message("section-index", "connect", Self.letters))
        let strip = try #require(strips.first)
        var jumps: [Int] = []
        strip.onJump = { jumps.append($0) }
        strip.frame = CGRect(x: 0, y: 0, width: 20, height: 68)
        strip.layoutIfNeeded()

        let row = (strip.labels.first?.superview?.bounds.height ?? 60) / 4
        strip.scrub(to: row * 0.5)   // A
        strip.scrub(to: row * 0.9)   // still A
        strip.scrub(to: row * 1.5)   // B is empty: A again, no jump
        strip.scrub(to: row * 2.5)   // C
        strip.scrub(to: row * 9)     // past the end: #

        #expect(jumps == [0, 2, 3])
        #expect(strip.accessibilityValue == "Other")
    }

    @Test func voiceOverStepsThroughTheLiveEntries() throws {
        component.didReceive(message: message("section-index", "connect", Self.letters))
        let strip = try #require(strips.first)
        var jumps: [Int] = []
        strip.onJump = { jumps.append($0) }

        strip.accessibilityIncrement()
        strip.accessibilityIncrement()
        strip.accessibilityDecrement()

        #expect(jumps == [0, 2, 0])
    }

    @Test func aJumpRepliesWithItsIndex() async throws {
        component.didReceive(message: message("section-index", "connect", Self.letters))
        try #require(strips.first).onJump?(2)

        try await eventually { !bridge.replies.isEmpty }
        let reply = try #require(bridge.replies.last)
        #expect(reply.event == "connect")
        #expect(reply.jsonData.contains(#""index":2"#))
    }

    @Test func entryAtSpreadsRowsEvenlyAndClamps() {
        #expect(SectionIndex.entry(at: 0, height: 100, count: 4) == 0)
        #expect(SectionIndex.entry(at: 49, height: 100, count: 4) == 1)
        #expect(SectionIndex.entry(at: -10, height: 100, count: 4) == 0)
        #expect(SectionIndex.entry(at: 500, height: 100, count: 4) == 3)
        #expect(SectionIndex.entry(at: 10, height: 100, count: 0) == nil)
    }

    @Test func nearestLivePrefersBeforeThenAfter() {
        #expect(SectionIndex.nearestLive(2, [true, false, false, true]) == 0)
        #expect(SectionIndex.nearestLive(1, [false, false, true]) == 2)
        #expect(SectionIndex.nearestLive(1, [false, false]) == nil)
    }
}
