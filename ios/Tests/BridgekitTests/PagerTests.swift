import HotwireNative
import Testing
import UIKit
import WebKit
@testable import Bridgekit

/// One web view for them all, one test at a time: each web view starts
/// processes of its own, and a CI runner takes minutes over many of them,
/// which times out the other suites.
@MainActor
@Suite(.serialized)
struct PagerTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: PagerComponent
    static let shared = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    let webView = PagerTests.shared

    // Not http, so nothing is loaded and no spare web view made.
    static let wednesday = #"{"previous":"about:blank#tue","next":"about:blank#thu","haptic":"selection"}"#
    static let thursday = #"{"previous":"about:blank#wed","next":"about:blank#fri"}"#

    init() {
        bridge = FakeBridge(destination: screen)
        bridge.webView = webView
        component = PagerComponent(destination: screen, delegate: bridge)
        screen.loadViewIfNeeded()
        screen.view.frame = webView.frame
        screen.view.addSubview(webView)
        webView.scrollView.panGestureRecognizer.isEnabled = true
    }

    private func receive(_ event: String, _ json: String = "{}") {
        component.didReceive(message: message("pager", event, json))
    }

    private func drag(to offset: CGFloat, velocity: CGFloat = 0) {
        component.begin()
        component.drag(to: offset)
        component.letGo(at: offset, velocity: velocity)
    }

    @Test func aPageGetsItsNeighboursOnEitherSideOverTheWebView() throws {
        receive("connect", Self.wednesday)

        let stage = try #require(component.stage)
        #expect(stage.frame == webView.frame)
        #expect(stage.isUserInteractionEnabled == false)
        #expect(stage.before?.view.frame.minX == -400)
        #expect(stage.after?.view.frame.minX == 400)
        #expect(screen.view.subviews.last === stage)
        #expect(component.pan?.view === screen.view)
    }

    @Test func rightToLeftSwapsTheSides() throws {
        receive("connect", #"{"previous":"about:blank#a","next":"about:blank#b","rtl":true}"#)
        let stage = try #require(component.stage)
        #expect(stage.before?.view.frame.minX == 400)
        #expect(stage.after?.view.frame.minX == -400)

        let request = try #require(component.request)
        #expect(request.direction(of: 10) == .next)
        #expect(Pager.Request().direction(of: 10) == .previous)
    }

    @Test func onlyThePagersContentMoves() throws {
        receive("connect", Self.wednesday)
        receive("touch", #"{"turns":true,"top":120,"visible":120,"at":null}"#)
        component.begin()
        component.drag(to: -100)

        let stage = try #require(component.stage)
        #expect(stage.frame == CGRect(x: 0, y: 120, width: 400, height: 680))
        #expect(stage.offset == -100)
        #expect(stage.picture?.frame.size == CGSize(width: 400, height: 680))
        #expect(webView.scrollView.panGestureRecognizer.isEnabled == false)
    }

    @Test func lettingGoPastTheMiddleTurnsThePageOnce() async throws {
        receive("connect", Self.wednesday)
        drag(to: -250)
        try await eventually { !bridge.replies.isEmpty }
        #expect(bridge.replies.map(\.jsonData) == [#"{"direction":"next"}"#])
        #expect(component.stage?.picture != nil)

        // The old page goes, then the new one is painted.
        receive("disconnect")
        #expect(component.stage != nil)
        receive("connect", Self.thursday)
        try await eventually { component.phase == .idle }
        #expect(component.stage?.picture == nil)
        #expect(component.stage?.offset == 0)
        #expect(component.request?.next == "about:blank#fri")
        #expect(webView.scrollView.panGestureRecognizer.isEnabled)
    }

    @Test func aRepeatFromTheOldPageDoesNotEndTheTurn() async throws {
        receive("connect", Self.wednesday)
        drag(to: 250)
        receive("connect", #"{"previous":"about:blank#tue","next":"about:blank#thu","again":true}"#)
        try await eventually { component.phase == .turning(settled: true) }
        #expect(component.turn?.isPainted == false)
    }

    // Days of a month, for swipes that go on from each other: the web half
    // takes a page by its URL.
    private static func day(_ day: Int) -> String {
        #"{"previous":"about:blank#\#(day - 1)","next":"about:blank#\#(day + 1)","urls":true}"#
    }

    private func arrive(_ day: Int) {
        component.didReceive(message: message("pager", "connect", Self.day(day), url: "about:blank#\(day)"))
    }

    private func load(_ day: Int, in neighbour: Pager.Neighbour?) throws {
        let neighbour = try #require(neighbour)
        #expect(neighbour.url?.absoluteString == "about:blank#\(day)")
        neighbour.loaded(Pager.Page(top: 0, previous: "about:blank#\(day - 1)", next: "about:blank#\(day + 1)", html: "<p>\(day)</p>"))
    }

    private var asked: [String?] {
        bridge.replies.map { reply in
            (try? JSONSerialization.jsonObject(with: Data(reply.jsonData.utf8)) as? [String: Any])?["url"] as? String
        }
    }

    @Test func quickSwipesInARowGoAPageEach() async throws {
        arrive(10)
        let stage = try #require(component.stage)
        try load(11, in: stage.after)

        drag(to: -250)
        try load(12, in: stage.after)
        drag(to: -350)
        try load(13, in: stage.after)
        drag(to: -350)
        #expect(stage.index == 3)
        #expect(stage.rest == -1200)
        #expect(stage.after?.url?.absoluteString == "about:blank#14")
        try await eventually { bridge.replies.count == 3 }
        #expect(asked == ["about:blank#11", "about:blank#12", "about:blank#13"])
        #expect(bridge.replies.last?.jsonData.contains("<p>13<") == true)

        // The web passes a page on its way: that isn't the end, and it is
        // asked again, as what it was asked before may be lost.
        receive("disconnect")
        arrive(12)
        try await eventually { component.phase == .turning(settled: true) }
        #expect(component.turn?.isPainted == false)
        try await eventually { bridge.replies.count == 4 }
        #expect(asked.last == "about:blank#13")

        try load(14, in: stage.after)
        let after = stage.after
        receive("disconnect")
        arrive(13)
        try await eventually { component.phase == .idle }
        #expect(stage.index == 0)
        #expect(stage.picture == nil)
        // Loaded already: it only changes places.
        #expect(stage.after === after)
        #expect(stage.after?.page != nil)
        #expect(stage.after?.view.frame.minX == 400)
        #expect(stage.before?.url?.absoluteString == "about:blank#12")
        #expect(webView.scrollView.panGestureRecognizer.isEnabled)

        // Turning around, the page two back is still there.
        drag(to: 250)
        #expect(stage.before?.url?.absoluteString == "about:blank#11")
        #expect(stage.before?.page != nil)
    }

    @Test func onePageMoreIsLoadedWhereTheSwipesGo() async throws {
        arrive(10)
        let stage = try #require(component.stage)
        #expect(stage.further == nil)
        try load(11, in: stage.after)
        try load(12, in: stage.further)
        let twelve = stage.further

        drag(to: -250)
        #expect(stage.after === twelve)
        #expect(stage.further?.url?.absoluteString == "about:blank#13")
        try load(13, in: stage.further)
        let thirteen = stage.further

        // The web has the page: they only change places.
        receive("disconnect")
        arrive(11)
        try await eventually { component.phase == .idle }
        #expect(stage.after === twelve)
        #expect(stage.further === thirteen)
        #expect(stage.further?.page != nil)

        // Turning around, the one more is on the other side.
        try load(10, in: stage.before)
        drag(to: 250)
        #expect(stage.before?.url?.absoluteString == "about:blank#9")
        try load(9, in: stage.before)
        #expect(stage.further?.url?.absoluteString == "about:blank#8")
    }

    @Test func aSwipeBackDuringATurnReturnsToTheFirstPage() async throws {
        arrive(10)
        let stage = try #require(component.stage)
        try load(11, in: stage.after)
        drag(to: -250)
        drag(to: 350)
        #expect(stage.index == 0)
        #expect(stage.picture != nil)
        try await eventually { bridge.replies.count == 2 }
        #expect(asked == ["about:blank#11", "about:blank#10"])
        arrive(10)
        try await eventually { component.phase == .idle }
    }

    @Test func aShortDragDuringATurnLeavesItGoing() async throws {
        arrive(10)
        let stage = try #require(component.stage)
        try load(11, in: stage.after)
        drag(to: -250)
        try await eventually { component.phase == .turning(settled: true) }
        component.begin()
        component.drag(to: -60)
        #expect(stage.offset == -460)
        // The page comes in under the finger.
        arrive(11)
        #expect(component.phase == .dragging)
        component.letGo(at: -60, velocity: 0)
        #expect(stage.index == 1)
        try await eventually { component.phase == .idle }
        #expect(bridge.replies.count == 1)
        #expect(component.request?.next == "about:blank#12")
    }

    @Test func aRefreshLoadsThePagesAheadAgain() async throws {
        arrive(10)
        let stage = try #require(component.stage)
        try load(11, in: stage.after)
        receive("refresh")
        #expect(stage.after?.url?.absoluteString == "about:blank#11")
        #expect(stage.after?.page == nil)

        // During a swipe, once the page is still: until then the web asks
        // the server itself.
        try load(11, in: stage.after)
        component.begin()
        component.drag(to: -250)
        receive("refresh")
        #expect(stage.after?.page != nil)
        component.letGo(at: -250, velocity: 0)
        try await eventually { !bridge.replies.isEmpty }
        #expect(asked == ["about:blank#11"])
        #expect(bridge.replies.last?.jsonData.contains("html") == false)
        try load(12, in: stage.after)
        receive("disconnect")
        arrive(11)
        try await eventually { component.phase == .idle }
        #expect(stage.after?.url?.absoluteString == "about:blank#12")
        #expect(stage.after?.page == nil)
    }

    @Test func aSwipeWaitsForAPageThatHasNotLoaded() throws {
        arrive(10)
        let stage = try #require(component.stage)
        drag(to: -250)
        component.begin()
        #expect(component.phase == .turning(settled: false))
        // Then the one after it is known.
        #expect(stage.after == nil)
        try load(11, in: stage.current)
        #expect(stage.after?.url?.absoluteString == "about:blank#12")
        component.begin()
        #expect(component.phase == .dragging)
    }

    @Test func aFailureAfterSeveralSwipesShowsWhatTheWebHas() throws {
        arrive(10)
        let stage = try #require(component.stage)
        try load(11, in: stage.after)
        drag(to: -250)
        drag(to: -350)
        receive("failed")
        #expect(component.phase == .idle)
        #expect(stage.index == 0)
        #expect(stage.after?.url?.absoluteString == "about:blank#11")
    }

    @Test func aShortDragOrAFailedLoadGoesBack() async throws {
        receive("connect", Self.wednesday)
        drag(to: -60)
        try await eventually { component.phase == .idle }
        #expect(bridge.replies.isEmpty)

        drag(to: -250)
        receive("failed")
        try await eventually { component.phase == .idle }
        #expect(component.stage?.offset == 0)
        #expect(component.request?.next == "about:blank#thu")
    }

    @Test func aJumpSlidesThePictureAwayOverTheNewPage() async throws {
        receive("connect", #"{"previous":"about:blank#tue","next":"about:blank#thu","position":10}"#)
        receive("jump", #"{"visible":90}"#)
        let stage = try #require(component.stage)
        #expect(component.phase == .jumping)
        #expect(stage.frame.minY == 90)
        #expect(stage.picture != nil)
        #expect(stage.after?.view.isHidden == true)
        #expect(stage.backgroundColor == .clear)

        receive("disconnect")
        receive("connect", #"{"previous":"about:blank#a","next":"about:blank#b","position":3}"#)
        #expect(component.phase == .leaving || UIAccessibility.isReduceMotionEnabled)
        #expect(stage.offset == 400 || UIAccessibility.isReduceMotionEnabled)
        try await eventually { component.phase == .idle }
        #expect(stage.picture == nil)
        #expect(stage.after?.view.isHidden == false)
        #expect(bridge.replies.isEmpty)
    }

    @Test func aJumpThatFailsShowsThePageAgain() {
        receive("connect", Self.wednesday)
        receive("jump", #"{"visible":0}"#)
        receive("failed")
        #expect(component.phase == .idle)
        #expect(component.stage?.picture == nil)
    }

    @Test func aPullLetGoFarEnoughLeadsToThePageBelow() async throws {
        receive("connect", #"{"previous":"about:blank#tue","below":{"label":"Luis","detail":"3 bookings"},"pull":"Keep on","release":"Let go"}"#)
        #expect(component.pull.below.superview === webView.scrollView)
        #expect(component.pull.above.other == nil)

        receive("touch", #"{"turns":true,"pulls":false}"#)
        component.pull.letGo(at: 90)
        #expect(component.phase == .idle)
        receive("touch", #"{"turns":true,"pulls":true}"#)
        component.pull.letGo(at: 70)
        component.pull.letGo(at: -90)
        #expect(component.phase == .idle)

        component.pull.letGo(at: 90)
        #expect(component.phase == .jumping)
        #expect(component.stage?.picture != nil)
        try await eventually { !bridge.replies.isEmpty }
        #expect(bridge.replies.map(\.jsonData) == [#"{"direction":"below"}"#])

        receive("disconnect")
        receive("connect", #"{"previous":"about:blank#tue2","above":{"label":"Ana"}}"#)
        #expect(component.stage?.offset == -800 || UIAccessibility.isReduceMotionEnabled)
        try await eventually { component.phase == .idle }
        #expect(component.pull.above.other?.label == "Ana")
        #expect(component.pull.below.other == nil)

        receive("disconnect")
        #expect(component.pull.above.superview == nil)
    }

    @Test func aPullIsMeasuredFromTheEnds() {
        #expect(Pager.Pull.distance(offset: 550, top: -50, bottom: 500) == 50)
        #expect(Pager.Pull.distance(offset: -90, top: -50, bottom: 500) == -40)
        #expect(Pager.Pull.distance(offset: 200, top: -50, bottom: 500) == 0)
    }

    @Test func anEndResistsAndNeverTurns() async throws {
        receive("connect", #"{"previous":null,"next":"about:blank#b"}"#)
        #expect(component.stage?.before == nil)
        component.begin()
        component.drag(to: 300)
        let offset = try #require(component.stage?.offset)
        #expect(offset > 0 && offset < 150)
        component.letGo(at: 300, velocity: 900)
        try await eventually { component.phase == .idle }
        #expect(bridge.replies.isEmpty)
    }

    @Test func theSpareWebViewsGoWithTheScreenAndThePager() throws {
        receive("connect", Self.wednesday)
        component.viewDidDisappear()
        #expect(component.stage?.after == nil)
        component.viewWillAppear()
        #expect(component.stage?.after != nil)

        receive("disconnect")
        #expect(component.stage == nil)
        #expect(screen.view.gestureRecognizers?.contains { $0 is Pager.Pan } != true)
    }

    @Test func aPageAskedForElsewhereIsAskedOfTheWeb() async throws {
        let friday = try #require(URL(string: "https://example.test/friday"))
        receive("connect", Self.wednesday)
        #expect(component.show(friday))
        try await eventually { bridge.replies.count == 1 }
        #expect(bridge.replies.last?.jsonData == #"{"url":"https:\/\/example.test\/friday"}"#)
    }

    @Test func aPageAskedForDuringADragWaitsForItsEnd() async throws {
        let friday = try #require(URL(string: "https://example.test/friday"))
        receive("connect", Self.wednesday)
        component.begin()
        #expect(component.show(friday))
        #expect(bridge.replies.isEmpty)
        component.letGo(at: 0, velocity: 0)
        try await eventually { bridge.replies.count == 1 }
    }

    @Test func aJumpEndsWithTheRepeatWhenTheFirstMessageIsLost() async throws {
        receive("connect", Self.wednesday)
        receive("jump", #"{"visible":0}"#)
        #expect(component.phase == .jumping)
        receive("connect", #"{"previous":"about:blank#tue","next":"about:blank#thu","haptic":"selection","again":true}"#)
        #expect(component.phase == .jumping)
        receive("connect", #"{"previous":"about:blank#wed","next":"about:blank#fri","again":true}"#)
        try await eventually { component.phase == .idle }
    }

    @Test func aPageWithNoPagerIsNotBroughtBack() throws {
        let friday = try #require(URL(string: "https://example.test/friday"))
        receive("connect", Self.wednesday)
        receive("failed", #"{"leaving":true}"#)
        #expect(!component.show(friday))
        #expect(component.show(friday))
    }

    @Test func aVisitGoesBackToTheScreenWithThePager() throws {
        let navigation = UINavigationController()
        let friday = try #require(URL(string: "https://example.test/friday"))
        navigation.viewControllers = [screen, UIViewController()]
        #expect(!PagerRouteDecisionHandler.show(friday, in: navigation, webView: webView))

        receive("connect", Self.wednesday)
        #expect(PagerRouteDecisionHandler.show(friday, in: navigation, webView: webView))
        #expect(navigation.topViewController === screen)
        #expect(bridge.replies.isEmpty)
    }

    @Test func aFlickTurnsAndAFlickBackDoesNot() {
        #expect(Pager.turns(offset: -30, velocity: -900, width: 400))
        #expect(!Pager.turns(offset: -300, velocity: 900, width: 400))
        #expect(Pager.turns(offset: 201, velocity: 0, width: 400))
        #expect(!Pager.turns(offset: 199, velocity: 0, width: 400))
    }

    @Test func aNeighbourStartsLevelWithThePage() {
        // Scrolled 300 with 120 above the pager; the neighbour has 150 above.
        #expect(Pager.placement(scroll: 300, top: 120, neighbourTop: 150) == Pager.Placement(scroll: 330, down: 0))
        // Less above than is scrolled away: it can only move down.
        #expect(Pager.placement(scroll: 0, top: 120, neighbourTop: 80) == Pager.Placement(scroll: 0, down: 40))
        #expect(Pager.placement(scroll: 300, top: 120, neighbourTop: nil) == Pager.Placement(scroll: 300, down: 0))
    }
}
