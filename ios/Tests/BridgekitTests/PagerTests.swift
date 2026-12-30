import HotwireNative
import Testing
import UIKit
import WebKit
@testable import Bridgekit

@MainActor
struct PagerTests {
    let screen = FakeScreen()
    let bridge: FakeBridge
    let component: PagerComponent
    let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))

    // Not http, so the spare web views load nothing: two web processes a test
    // would starve every other test on a CI runner.
    static let wednesday = #"{"previous":"about:blank#tue","next":"about:blank#thu","haptic":"selection"}"#
    static let thursday = #"{"previous":"about:blank#wed","next":"about:blank#fri"}"#

    init() {
        bridge = FakeBridge(destination: screen)
        bridge.webView = webView
        component = PagerComponent(destination: screen, delegate: bridge)
        screen.loadViewIfNeeded()
        screen.view.frame = webView.frame
        screen.view.addSubview(webView)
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
        #expect(stage.before?.webView.frame.minX == -400)
        #expect(stage.after?.webView.frame.minX == 400)
        #expect(screen.view.subviews.last === stage)
        #expect(component.pan?.view === screen.view)
    }

    @Test func rightToLeftSwapsTheSides() throws {
        receive("connect", #"{"previous":"about:blank#a","next":"about:blank#b","rtl":true}"#)
        let stage = try #require(component.stage)
        #expect(stage.before?.webView.frame.minX == 400)
        #expect(stage.after?.webView.frame.minX == -400)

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
        try await eventually {
            if case .turning(_, _, let settled) = component.phase { return settled }
            return false
        }
        guard case .turning(_, let painted, _) = component.phase else { Issue.record("not turning"); return }
        #expect(painted == false)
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
        #expect(stage.after?.webView.isHidden == true)
        #expect(stage.backgroundColor == .clear)

        receive("disconnect")
        receive("connect", #"{"previous":"about:blank#a","next":"about:blank#b","position":3}"#)
        #expect(component.phase == .leaving || UIAccessibility.isReduceMotionEnabled)
        #expect(stage.offset == 400 || UIAccessibility.isReduceMotionEnabled)
        try await eventually { component.phase == .idle }
        #expect(stage.picture == nil)
        #expect(stage.after?.webView.isHidden == false)
        #expect(bridge.replies.isEmpty)
    }

    @Test func aJumpThatFailsShowsThePageAgain() {
        receive("connect", Self.wednesday)
        receive("jump", #"{"visible":0}"#)
        receive("failed")
        #expect(component.phase == .idle)
        #expect(component.stage?.picture == nil)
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

    @Test func aNeighbourTakesThePagesAttributesAndSaysWhereItsPagerStarts() async throws {
        let html = #"<html><body style="margin:0"><div style="height:70px"></div><div data-bridgekit--pager-target="page">x</div></body></html>"#
        webView.loadHTMLString(html, baseURL: nil)
        try await eventually { !webView.isLoading }
        let top = try await webView.evaluateJavaScript(Pager.prepareScript(#"{"bridgeComponents":"menu pager"}"#)) as? NSNumber
        #expect(top?.doubleValue == 70)
        let attributes = try await webView.evaluateJavaScript(Pager.attributesScript) as? String
        #expect(attributes == #"{"bridgeComponents":"menu pager"}"#)
    }
}
