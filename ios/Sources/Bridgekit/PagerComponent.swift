//
//  PagerComponent.swift
//  Bridgekit
//
//  The native half of "pager": swiping sideways between pages of the same
//  kind (days, weeks, clients). The web half is bridgekit--pager (rendered
//  by Bridgekit::Pager); contract in docs/components/pager.md.
//
//  Web → native:
//    "connect"    { previous?, next?, above?, below?, pull?, release?, position?, rtl, haptic?, again }
//                 the URLs on either side, and what is past the top and the bottom
//    "touch"      { turns, pulls, top, visible, at? }  a finger went down on the page
//    "jump"       { visible }  the page is loading another by itself: a link
//    "failed"     { leaving? }  the page asked for couldn't be loaded; or something else came, to be visited whole
//    "refresh"    {}  the pages may have changed: those loaded ahead are loaded again
//    "disconnect" {}
//  Native → web, as the reply to "connect", when a swipe or a pull is let go:
//    { direction: "previous" | "next" | "above" | "below" }  the web loads that page into its frame
//    { direction, url, html? }  the same, to a web half that says "urls": the page by its URL, as it was loaded ahead
//    { url }  the same for any page: a visit that PagerRouteDecisionHandler brought here
//
//  Spare web views hold the neighbours, off either side of the screen, and one
//  page more where the swipes are going. A
//  sideways drag puts a picture of the page over it and moves the three
//  together, like a paging UIScrollView. Letting go past the middle, or with
//  a flick, asks the web for that page and slides the rest of the way; the
//  neighbour stays on screen until the web has painted the same page under
//  it. With no page on that side the content resists and springs back.
//
//  Another swipe needn't wait for that: it goes on from the page that came in,
//  and the one after it is loaded meanwhile. The web is then asked for the
//  last page only.
//
//  A jump, to a page that wasn't beside this one, slides the picture away
//  over the new page once that is there.
//
//  Pulling past the end of the page (PagerPull.swift) goes the same way: the
//  picture slides up or down off the page above or below, once it is there.
//
//  In a swipe only the pager's content moves: what the page has above it stays, and so
//  does the screen. Up and down stays the page's scroll, and the back swipe
//  from the screen's edge still works.
//

// Hotwire.config, a global the app sets up at launch, predates Swift 6.
@preconcurrency import HotwireNative
import UIKit
import UIKit.UIGestureRecognizerSubclass
import WebKit

public final class PagerComponent: BridgeComponent {
    override public nonisolated class var name: String { "pager" }

    enum Phase: Equatable {
        case idle
        case dragging
        /// Let go towards a page, asked of the web (`turn`).
        case turning(settled: Bool)
        case returning
        /// The page is loading another by itself, under a picture of this one.
        case jumping
        case leaving
    }

    private(set) var phase = Phase.idle
    /// From the first swipe let go until the web has painted the page.
    private(set) var turn: Pager.Turning?
    /// The page the web shows, by its last "connect".
    private var url: String?
    /// Where the content was as the finger took it: 0, but for a page still sliding in.
    private var start: CGFloat = 0
    private(set) var request: Pager.Request?
    private(set) var stage: Pager.Stage?
    private(set) var pan: Pager.Pan?
    let pull = Pager.Pull()
    private var pulledTo: Pager.Direction?
    /// Whose pull to refresh gives way to the page above.
    private weak var refreshing: VisitableView?
    private var touch = Pager.Touch()
    private var timeout: Task<Void, Never>?
    /// The web isn't asked for a page that is still loading ahead: it would be
    /// the same request twice.
    private var waiting: Task<Void, Never>?
    /// The pages loaded ahead may have changed since, and are loaded again
    /// once this one is still.
    private var isStale = false
    /// A page to show once this one is still.
    private var asked: URL?
    /// The page asked for turned out to have no pager, and is about to be
    /// visited whole: not to be brought back here.
    private var isLeaving = false
    private weak var pausedScroll: UIPanGestureRecognizer?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    private var webView: WKWebView? {
        delegate?.webView
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: Pager.Request = message.data() else { return }
            isLeaving = false
            connect(request, url: message.metadata?.url)
        case "touch":
            guard let touch: Pager.Touch = message.data() else { return }
            self.touch = touch
            pan?.answer(turns: touch.turns)
        case "jump":
            guard let touch: Pager.Touch = message.data() else { return }
            jump(visible: touch.visible)
        case "failed":
            let failure: Pager.Failure? = message.data()
            isLeaving = failure?.leaving == true
            asked = nil
            switch phase {
            // Back to the page it started from, if the web still has that.
            case .turning: turn?.goesOn == true ? finish() : goBack()
            case .jumping: finish()
            case .dragging: turn?.hasFailed = true
            default: break
            }
        case "refresh":
            isStale = true
            if phase == .idle { loadNeighbours() }
        case "disconnect":
            // The page being turned goes before the new one connects.
            if turn == nil, phase != .jumping { remove() }
        default:
            logger.warning("Unknown pager event: \(message.event)")
        }
    }

    // The spare web views are only kept for the screen that is showing.
    override public func onViewDidDisappear() {
        reset()
        pull.detach()
        stage?.clear()
    }

    override public func onViewWillAppear() {
        guard phase == .idle else { return }
        loadNeighbours()
        installPull()
    }

    private func connect(_ request: Pager.Request, url: String?) {
        let isRepeat = request.again && request.sides == self.request?.sides
        // The bridge may have dropped the first message of a new page.
        let isSame = request.again && self.request?.isSamePage(as: request) == true
        let isForward = request.position.map { $0 >= self.request?.position ?? $0 } ?? true
        self.request = request
        self.url = url
        if let viewController { Pager.screens.setObject(self, forKey: viewController) }
        install()
        installPull()

        if let turn {
            if turn.isPage(request, at: url) {
                self.turn?.isPainted = true
            } else if turn.goesOn {
                // A page passed on the way; what was asked of the one before
                // it may have gone with that.
                self.turn?.isPainted = false
                askForPage()
            }
        }

        switch phase {
        case .idle:
            if !isRepeat { loadNeighbours() }
        case .turning:
            finishTurn()
        case .jumping where !isSame:
            leave(isForward: isForward)
        case .dragging, .returning, .jumping, .leaving:
            break
        }
    }

    /// Shows a page asked for elsewhere, on this screen. Whether it does.
    func show(_ url: URL) -> Bool {
        guard !isLeaving else {
            isLeaving = false
            return false
        }
        asked = url
        if phase == .idle { showAsked() }
        return true
    }

    private func showAsked() {
        guard let url = asked, request != nil else { return }
        asked = nil
        reply(to: "connect", with: Pager.Show(url: url.absoluteString))
    }

    private func remove() {
        request = nil
        reset()
        pull.detach()
        refreshing?.allowsPullToRefresh = true
        refreshing = nil
        stage?.removeFromSuperview()
        stage = nil
        pan?.view?.removeGestureRecognizer(pan!)
        pan = nil
    }

    // MARK: The views

    private func install() {
        guard let view = viewController?.view, pan == nil else { return }
        let stage = Pager.Stage(attributes: { [weak self] in await self?.pageAttributes() })
        // Right over the web view, under bridgekit's own buttons and strips.
        if let webView, let container = view.subviews.first(where: { webView.isDescendant(of: $0) }) {
            view.insertSubview(stage, aboveSubview: container)
        } else {
            view.insertSubview(stage, at: 0)
        }
        self.stage = stage
        stage.onLoaded = { [weak self] in
            guard let self, waiting != nil else { return }
            askForPage()
        }

        let pan = Pager.Pan()
        pan.addTarget(self, action: #selector(panned))
        pan.goesOn = { [weak self] in self?.goesOn(at: $0) ?? false }
        pan.ask = { [weak self] in self?.ask(at: $0) }
        pan.mayBegin = { [weak self] velocity in self?.mayBegin(velocity) ?? false }
        view.addGestureRecognizer(pan)
        if let navigation = viewController?.navigationController {
            if let edge = navigation.interactivePopGestureRecognizer { pan.require(toFail: edge) }
            // iOS 26's back swipe from anywhere waits for the pager's.
            if #available(iOS 26.0, *) { navigation.interactiveContentPopGestureRecognizer?.require(toFail: pan) }
        }
        self.pan = pan
    }

    /// again: also the ones that are already there.
    private func loadNeighbours(again: Bool = true) {
        guard let request, let stage, let webView, let view = viewController?.view else { return }
        stage.region = Pager.Region(page: webView.convert(webView.bounds, to: view), top: 0)
        stage.load(request, again: again || isStale)
        isStale = false
    }

    /// The page's data- attributes on <html>, which say what the app draws:
    /// a neighbour hides the same elements.
    private func pageAttributes() async -> String? {
        try? await webView?.evaluateJavaScript(Pager.attributesScript) as? String
    }

    // MARK: The drag

    /// The page never gets a touch that stops its scrolling, so it is asked.
    private func ask(at point: CGPoint) {
        guard let webView, let view = pan?.view else { return }
        let onPage = webView.convert(point, from: view)
        webView.evaluateJavaScript(Pager.touchScript(x: onPage.x, y: onPage.y - webView.scrollView.adjustedContentInset.top))
    }

    /// Whether a swipe can go on from the page that is coming in, or has: it
    /// is loaded, and the web can be asked for the one after it.
    private var mayGoOn: Bool {
        guard case .turning = phase, request?.urls == true else { return false }
        return stage?.sides != nil
    }

    /// Under it the web may have another page, or none for a moment: there is
    /// nobody to ask about that finger.
    private func goesOn(at point: CGPoint) -> Bool {
        mayGoOn && stage?.frame.contains(point) == true
    }

    private func mayBegin(_ velocity: CGPoint) -> Bool {
        guard phase == .idle || mayGoOn, let request, let viewController, abs(velocity.x) > abs(velocity.y) else { return false }
        guard stage?.url(at: request.direction(of: velocity.x)) == nil else { return true }
        // At an end, iOS 26's back swipe from anywhere may have the drag.
        guard #available(iOS 26.0, *), let navigation = viewController.navigationController else { return true }
        let isLeftToRight = viewController.view.effectiveUserInterfaceLayoutDirection == .leftToRight
        return navigation.viewControllers.count < 2 || (velocity.x > 0) != isLeftToRight
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        let offset = pan.translation(in: pan.view).x
        switch pan.state {
        case .began:
            begin()
            drag(to: offset)
        case .changed:
            drag(to: offset)
        case .ended:
            letGo(at: offset, velocity: pan.velocity(in: pan.view).x)
        case .cancelled, .failed:
            if phase == .dragging { goBack() }
        default:
            break
        }
    }

    func begin() {
        if mayGoOn, let stage {
            timeout?.cancel()
            phase = .dragging
            start = stage.catchSlide()
            return
        }
        guard phase == .idle, let stage, let webView, let view = viewController?.view else { return }
        phase = .dragging
        start = 0
        // A drag that turns the page doesn't scroll it too.
        pausedScroll = webView.scrollView.panGestureRecognizer
        pausedScroll?.isEnabled = false

        stage.region = region(visible: touch.visible, of: webView, in: view)
        stage.show(pictureOf: webView)
        stage.align(with: webView.scrollView, touch: touch)
    }

    /// From where the pager shows on screen; from under the bar when nothing
    /// of the page's is above it.
    private func region(visible: CGFloat, of webView: WKWebView, in view: UIView) -> Pager.Region {
        Pager.Region(page: webView.convert(webView.bounds, to: view),
                     top: visible > 0 ? visible + webView.scrollView.adjustedContentInset.top : 0)
    }

    // MARK: A pull past the end

    private func installPull() {
        guard let request, let scroll = webView?.scrollView else { return }
        // Pulling down can't do both.
        if request.above == nil {
            refreshing?.allowsPullToRefresh = true
            refreshing = nil
        } else if refreshing == nil, let view = (viewController as? Visitable)?.visitableView, view.allowsPullToRefresh {
            view.allowsPullToRefresh = false
            refreshing = view
        }
        guard request.above != nil || request.below != nil else { return pull.detach() }
        pull.mayPull = { [weak self] in self?.phase == .idle && self?.touch.pulls == true }
        pull.onRelease = { [weak self] in self?.pulled(to: $0) }
        pull.attach(to: scroll, request: request)
    }

    /// The page as it was let go stays as a picture until the other is there.
    func pulled(to direction: Pager.Direction) {
        guard phase == .idle, let stage, let webView, let view = viewController?.view else { return }
        phase = .jumping
        pulledTo = direction
        playHaptic()
        // From under the bar: sliding up, the picture would show through it.
        stage.region = Pager.Region(page: webView.convert(webView.bounds, to: view), top: webView.scrollView.adjustedContentInset.top)
        stage.show(pictureOf: webView, alone: true)
        // Under it the page is back in place at once: where the next one
        // opens is measured from there, and a bounce would move it again.
        pull.settle()
        reply(to: "connect", with: Pager.Turn(direction: direction))
        giveUpLater()
    }

    private func playHaptic() {
        if let haptic = request?.haptic.flatMap(Haptic.Kind.init(rawValue:)) { Haptic.play(haptic) }
    }

    // MARK: A jump

    private func jump(visible: CGFloat) {
        guard phase == .idle, let stage, let webView, let view = viewController?.view else { return }
        phase = .jumping
        stage.region = region(visible: visible, of: webView, in: view)
        stage.show(pictureOf: webView, alone: true)
        giveUpLater()
    }

    private func leave(isForward: Bool) {
        guard let stage, !UIAccessibility.isReduceMotionEnabled else { return finish() }
        phase = .leaving
        if let pulledTo {
            stage.isUpright = true
            stage.slide(to: pulledTo == .below ? -stage.bounds.height : stage.bounds.height, velocity: 0) { [weak self] in
                guard let self, phase == .leaving else { return }
                finish()
            }
            return
        }
        let isToLeft = isForward != (request?.rtl ?? false)
        stage.slide(to: isToLeft ? -stage.bounds.width : stage.bounds.width, velocity: 0) { [weak self] in
            guard let self, phase == .leaving else { return }
            finish()
        }
    }

    // MARK: Letting go

    func drag(to offset: CGFloat) {
        guard phase == .dragging, let request, let stage else { return }
        let moved = start + offset - stage.rest
        let hasPage = stage.url(at: request.direction(of: moved)) != nil
        stage.offset = stage.rest + (hasPage ? moved : Pager.resisted(moved, width: stage.bounds.width))
    }

    func letGo(at offset: CGFloat, velocity: CGFloat) {
        guard phase == .dragging, let request, let stage else { return }
        guard turn?.hasFailed != true else { return finish() }
        let moved = start + offset - stage.rest
        let direction = request.direction(of: moved)
        guard let url = stage.url(at: direction),
              Pager.turns(offset: moved, velocity: velocity, width: stage.bounds.width) else { return stay(velocity) }

        playHaptic()
        turn = Pager.Turning(from: request.sides, direction: direction, url: url.absoluteString, goesOn: turn != nil)
        stage.turn(to: direction)
        // Asked for now rather than once it has slid in: it is usually there
        // by then.
        askForPage()
        slideIn(velocity)
    }

    /// Not far enough: the page that was there comes back.
    private func stay(_ velocity: CGFloat = 0) {
        turn == nil ? goBack(velocity) : slideIn(velocity)
    }

    /// isLate: not waiting for it any longer.
    private func askForPage(isLate: Bool = false) {
        waiting?.cancel()
        waiting = nil
        guard let turn, let request else { return }
        if request.urls, !isLate, stage?.current?.isLoading == true {
            waiting = Task { [weak self] in
                try? await Task.sleep(nanoseconds: Pager.lateness)
                guard !Task.isCancelled else { return }
                self?.askForPage(isLate: true)
            }
            return
        }
        // The web asks the server itself for one that may have changed.
        let html = isStale ? nil : stage?.current?.page?.html
        let answer = request.urls ? Pager.Turn(direction: turn.direction, url: turn.url, html: html)
                                  : Pager.Turn(direction: turn.direction)
        reply(to: "connect", with: answer)
    }

    private func slideIn(_ velocity: CGFloat) {
        guard let stage else { return }
        phase = .turning(settled: false)
        stage.slide(to: stage.rest, velocity: velocity) { [weak self] in
            guard let self, case .turning = phase else { return }
            phase = .turning(settled: true)
            finishTurn()
        }
        giveUpLater()
    }

    private func giveUpLater() {
        timeout?.cancel()
        timeout = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Pager.timeout)
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func goBack(_ velocity: CGFloat = 0) {
        guard let stage else { return }
        timeout?.cancel()
        phase = .returning
        stage.slide(to: 0, velocity: velocity) { [weak self] in
            guard let self, phase == .returning else { return }
            finish()
        }
    }

    private func finishTurn() {
        guard phase == .turning(settled: true), turn?.isPainted == true else { return }
        finish()
    }

    /// The page itself again, with its own neighbours.
    private func finish() {
        reset()
        loadNeighbours(again: false)
        showAsked()
    }

    private func reset() {
        timeout?.cancel()
        timeout = nil
        waiting?.cancel()
        waiting = nil
        pausedScroll?.isEnabled = true
        pausedScroll = nil
        phase = .idle
        turn = nil
        start = 0
        pulledTo = nil
        stage?.hidePicture()
    }
}

/// The pieces, apart from the component so they can be tested alone.
@MainActor
enum Pager {
    enum Direction: String, Encodable {
        case previous, next, above, below
    }

    /// What is past the top or the bottom of the page.
    struct Other: Decodable, Equatable {
        let label: String
        var detail: String?
    }

    /// The URLs on either side of a page.
    struct Sides: Equatable, Sendable {
        var previous: String?
        var next: String?

        func url(at direction: Direction) -> URL? {
            switch direction {
            case .previous: previous.flatMap(URL.init(string:))
            case .next: next.flatMap(URL.init(string:))
            // Not loaded ahead: the web knows where they are.
            case .above, .below: nil
            }
        }
    }

    struct Request: Decodable, Equatable {
        var previous: String?
        var next: String?
        var above: Other?
        var below: Other?
        /// The words shown while pulling: keep on, and let go.
        var pull: String?
        var release: String?
        var position: Double?
        var rtl = false
        var haptic: String?
        /// Whether the web takes a swipe's page by its URL.
        var urls = false
        var again = false

        init(previous: String? = nil, next: String? = nil, rtl: Bool = false) {
            self.previous = previous
            self.next = next
            self.rtl = rtl
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            previous = try container.decodeIfPresent(String.self, forKey: .previous)
            next = try container.decodeIfPresent(String.self, forKey: .next)
            above = try container.decodeIfPresent(Other.self, forKey: .above)
            below = try container.decodeIfPresent(Other.self, forKey: .below)
            pull = try container.decodeIfPresent(String.self, forKey: .pull)
            release = try container.decodeIfPresent(String.self, forKey: .release)
            position = try container.decodeIfPresent(Double.self, forKey: .position)
            rtl = try container.decodeIfPresent(Bool.self, forKey: .rtl) ?? false
            haptic = try container.decodeIfPresent(String.self, forKey: .haptic)
            urls = try container.decodeIfPresent(Bool.self, forKey: .urls) ?? false
            again = try container.decodeIfPresent(Bool.self, forKey: .again) ?? false
        }

        private enum CodingKeys: String, CodingKey {
            case previous, next, above, below, pull, release, position, rtl, haptic, urls, again
        }

        func isSamePage(as other: Request) -> Bool {
            var other = other
            other.again = again
            return self == other
        }

        var sides: Sides { Sides(previous: previous, next: next) }

        /// The page a drag of `offset` brings in: to the left the next one,
        /// or the previous where the page reads right to left.
        func direction(of offset: CGFloat) -> Direction {
            (offset < 0) != rtl ? .next : .previous
        }

    }

    /// A swipe, or several, on the way to a page.
    struct Turning: Equatable {
        /// What was on either side of the page the web had: the new page says
        /// something else.
        let from: Sides
        let direction: Direction
        let url: String
        /// Whether it left from a page the web hadn't got to yet.
        let goesOn: Bool
        var isPainted = false
        var hasFailed = false

        func isPage(_ request: Request, at url: String?) -> Bool {
            goesOn ? url == self.url : request.sides != from
        }
    }

    /// What a page loaded ahead says of itself.
    struct Page: Decodable, Equatable {
        /// Where its pager starts.
        var top: CGFloat?
        var previous: String?
        var next: String?
        /// Its frame, as the server sent it.
        var html: String?
        /// How high it is: its web view says no less than its own height.
        var height: CGFloat?

        var sides: Sides { Sides(previous: previous, next: next) }
    }

    struct Touch: Decodable {
        /// A row of the page's (an hour), where the page shows from on
        /// screen, and how much of the row is above that.
        struct Row: Codable {
            let value: Double
            let y: Double
            var past: Double?
        }

        var turns = false
        var pulls = false
        /// Where the pager starts, from the top of the document.
        var top: CGFloat = 0
        /// Where it starts showing, from the top of the page's visible part.
        var visible: CGFloat = 0
        var at: Row?

        init() {}

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            turns = try container.decodeIfPresent(Bool.self, forKey: .turns) ?? false
            pulls = try container.decodeIfPresent(Bool.self, forKey: .pulls) ?? false
            top = try container.decodeIfPresent(CGFloat.self, forKey: .top) ?? 0
            visible = try container.decodeIfPresent(CGFloat.self, forKey: .visible) ?? 0
            at = try container.decodeIfPresent(Row.self, forKey: .at)
        }

        private enum CodingKeys: String, CodingKey {
            case turns, pulls, top, visible, at
        }
    }

    struct Turn: Encodable {
        let direction: Direction
        var url: String?
        var html: String?
    }

    struct Failure: Decodable {
        let leaving: Bool?
    }

    struct Show: Encodable {
        let url: String
    }

    /// Leaves a page asked for on another screen where the pager's page looks
    /// as it comes back, to show it at once and not the one it had.
    static func leave(_ url: URL, in webView: WKWebView) {
        guard let json = try? JSONEncoder().encode(url.absoluteString), let text = String(data: json, encoding: .utf8) else { return }
        webView.evaluateJavaScript("sessionStorage.setItem('bridgekit-pager:asked', Date.now() + ' ' + \(text)); null")
    }

    /// The pager of each screen that has one, in any tab.
    static let screens = NSMapTable<UIViewController, PagerComponent>.weakToWeakObjects()

    /// How long a neighbour waits on screen for the page under it.
    nonisolated static let timeout: UInt64 = 8_000_000_000
    /// How long the web waits for a page loading ahead before it asks itself.
    nonisolated static let lateness: UInt64 = 1_500_000_000
    /// How often a page loaded ahead is asked about itself, 50 ms apart.
    nonisolated static let asks = 40
    /// After how many it is shown anyway.
    nonisolated static let patience = 6
    /// A flick, in points per second, turns the page however short it was.
    nonisolated static let flick: CGFloat = 400

    /// Whether letting go there turns the page: with a flick the same way,
    /// or past the middle without one back.
    nonisolated static func turns(offset: CGFloat, velocity: CGFloat, width: CGFloat) -> Bool {
        if abs(velocity) > flick { return offset != 0 && (velocity < 0) == (offset < 0) }
        return abs(offset) > width / 2
    }

    /// UIScrollView's rubber band.
    nonisolated static func resisted(_ offset: CGFloat, width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        let pulled = (1 - 1 / (abs(offset) * 0.55 / width + 1)) * width
        return offset < 0 ? -pulled : pulled
    }

    struct Placement: Equatable, Sendable {
        /// How far the neighbour is scrolled.
        let scroll: CGFloat
        /// How far down its web view moves, when it has less above the pager
        /// than is scrolled away.
        let down: CGFloat
    }

    /// Where a neighbour goes so that its pager starts level with the page's.
    nonisolated static func placement(scroll: CGFloat, top: CGFloat, neighbourTop: CGFloat?) -> Placement {
        let wanted = scroll + (neighbourTop ?? top) - top
        return Placement(scroll: max(0, wanted), down: max(0, -wanted))
    }

    /// Waits for a page to have been drawn as it now is.
    static let drawnScript = """
        await Promise.race([
          new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done))),
          new Promise(done => setTimeout(done, 200))
        ])
        """

    static let attributesScript = """
        (() => {
          const root = document.documentElement
          const page = document.querySelector('[data-bridgekit--pager-target~="page"]')
          return JSON.stringify({
            dataset: { ...root.dataset }, height: root.clientHeight,
            top: page && page.getBoundingClientRect().top + window.scrollY
          })
        })()
        """

    /// Gives a neighbour the page's attributes and height (attributesScript's
    /// answer) and returns
    /// what it says of itself (Page).
    static func prepareScript(_ attributes: String) -> String {
        """
        (() => {
          const shown = \(attributes)
          const root = document.documentElement
          Object.assign(root.dataset, shown.dataset)
          const page = document.querySelector('[data-bridgekit--pager-target~="page"]')
          // As high as the page has room for its own: here there may be nothing
          // above the pager, and on iOS the web view goes on under the bars.
          const top = page ? page.getBoundingClientRect().top + window.scrollY : 0
          if (page && shown.height && getComputedStyle(root).height === window.innerHeight + "px") {
            root.style.height = shown.height - Math.max(0, (shown.top ?? top) - top) + "px"
          }
          const link = name => document.querySelector(`[data-bridgekit--pager-target~="${name}"]`)?.href
          const source = {}
          document.dispatchEvent(new CustomEvent("bridgekit--pager:source", { detail: source }))
          return page && JSON.stringify({
            top: page.getBoundingClientRect().top + window.scrollY,
            height: Math.max(root.offsetHeight, document.body.scrollHeight),
            previous: link("previous"), next: link("next"), html: source.html
          })
        })()
        """
    }

    /// Where a neighbour has the row this page is at, as how far to scroll
    /// it, or null (bridgekit--pager-web).
    static func alignScript(_ row: Touch.Row) -> String {
        """
        (() => {
          const detail = { value: \(row.value), y: \(row.y), past: \(row.past ?? 0) }
          document.dispatchEvent(new CustomEvent("bridgekit--pager:align", { detail }))
          return detail.scroll ?? null
        })()
        """
    }

    /// Has the page answer for a finger it never got (bridgekit--pager).
    static func touchScript(x: CGFloat, y: CGFloat) -> String {
        "document.dispatchEvent(new CustomEvent('bridgekit--pager:touch', { detail: { x: \(x), y: \(y) } }))"
    }

    /// The web view's frame in the screen's view, and how far down it the
    /// pager starts.
    struct Region: Equatable {
        var page = CGRect.zero
        var top: CGFloat = 0
    }

    /// The part of the screen that moves: the page's picture, with a
    /// neighbour on either side. Clear and untouchable, so the page shows and
    /// works through it until a drag.
    final class Stage: UIView {
        var region = Region() {
            didSet {
                let top = min(region.top, region.page.height)
                frame = CGRect(x: region.page.minX, y: region.page.minY + top,
                               width: region.page.width, height: region.page.height - top)
                for place in pages.keys { put(place) }
            }
        }

        var offset: CGFloat = 0 {
            didSet { strip.transform = CGAffineTransform(translationX: isUpright ? 0 : offset, y: isUpright ? offset : 0) }
        }

        /// Whether the picture leaves up or down, after a pull.
        var isUpright = false

        /// The pages in a row by their place in it, 0 being the page's own
        /// picture. Swipes in a row go further along it.
        private var pages: [Int: Neighbour] = [:]
        /// The one in the middle of the screen, or on its way there.
        private(set) var index = 0
        /// Which way the swipes go: one more page is kept loaded there, so
        /// the next quick swipe finds it.
        private var heading = Direction.next
        /// Out of reach, for the next page to load.
        private var spares: [Neighbour] = []

        private(set) var picture: UIView?
        private let strip = UIView()
        private let attributes: @MainActor () async -> String?
        private var request = Request()
        private var anchor: Anchor?
        private var slides = 0
        /// The page in the middle has loaded, or won't.
        var onLoaded: (() -> Void)?

        // (UIResponder has a next of its own.)
        var before: Neighbour? { pages[index - 1] }
        var after: Neighbour? { pages[index + 1] }
        /// The one after that, where the swipes are going.
        var further: Neighbour? { pages[index + (heading == .next ? 2 : -2)] }
        /// nil for the page the swipes started from.
        var current: Neighbour? { pages[index] }

        /// What is on either side of it, once that is known.
        var sides: Sides? { index == 0 ? request.sides : current?.page?.sides }

        /// The offset with that page in the middle.
        var rest: CGFloat { -x(of: index) }

        init(attributes: @escaping @MainActor () async -> String?) {
            self.attributes = attributes
            super.init(frame: .zero)
            clipsToBounds = true
            isUserInteractionEnabled = false
            // The page's own links to either side are what VoiceOver uses.
            accessibilityElementsHidden = true
            addSubview(strip)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func url(at direction: Direction) -> URL? {
            sides?.url(at: direction)
        }

        /// The page's own neighbours. Unless again, one that is there already,
        /// from a swipe, only changes places.
        func load(_ request: Request, again: Bool = true) {
            self.request = request
            spares += pages.values
            pages = [:]
            index = 0
            anchor = nil
            if !again { reclaim() }
            loadAround()
            for (place, neighbour) in pages {
                if neighbour.view.superview == nil { strip.addSubview(neighbour.view) }
                put(place)
            }
            for neighbour in spares { neighbour.view.removeFromSuperview() }
            // One is enough for the next swipes.
            spares = Array(spares.suffix(1))
        }

        /// The pages to have loaded: on either side, and the one after that
        /// where the swipes are going, once its URL is known.
        private var wanted: [(place: Int, url: URL)] {
            let step = heading == .next ? 1 : -1
            let further = request.urls ? pages[index + step]?.page?.sides.url(at: heading) : nil
            return [(index - 1, sides?.url(at: .previous)), (index + 1, sides?.url(at: .next)), (index + 2 * step, further)]
                .compactMap { place, url in url.map { (place, $0) } }
        }

        /// Puts those that are loaded in their new places. Twice, as the
        /// further ones are known by the nearer. Behind, a second one is only
        /// kept, for turning around, and not loaded.
        private func reclaim() {
            for _ in 1...2 {
                let step = heading == .next ? 1 : -1
                let behind = pages[index - step]?.page?.sides.url(at: heading == .next ? .previous : .next)
                for (place, url) in wanted + (behind.map { [(index - 2 * step, $0)] } ?? []) where pages[place] == nil {
                    guard let found = spares.firstIndex(where: { $0.url == url && ($0.page != nil || $0.isLoading) }) else { continue }
                    pages[place] = spares.remove(at: found)
                }
            }
        }

        /// A swipe was let go: the page on that side is the one to rest at,
        /// and the one after it is loaded.
        func turn(to direction: Direction) {
            index += direction == .next ? 1 : -1
            heading = direction
            for place in pages.keys where abs(place - index) > 2 {
                guard let neighbour = pages.removeValue(forKey: place) else { continue }
                neighbour.view.removeFromSuperview()
                spares.append(neighbour)
            }
            loadAround()
        }

        private func loadAround() {
            // The picture is at 0.
            for (place, url) in wanted where place != 0 && pages[place] == nil {
                let neighbour = spares.popLast() ?? makeNeighbour()
                pages[place] = neighbour
                strip.addSubview(neighbour.view)
                put(place)
                neighbour.load(url)
            }
        }

        func clear() {
            hidePicture()
            for neighbour in pages.values { neighbour.view.removeFromSuperview() }
            pages = [:]
            spares = []
            index = 0
        }

        /// alone: over the page itself, without its neighbours.
        func show(pictureOf webView: WKWebView, alone: Bool = false) {
            hidePicture()
            let area = CGRect(x: 0, y: webView.bounds.height - bounds.height, width: bounds.width, height: bounds.height)
            let picture = webView.resizableSnapshotView(from: area, afterScreenUpdates: false, withCapInsets: .zero) ?? UIView()
            picture.frame = bounds
            strip.addSubview(picture)
            self.picture = picture
            for neighbour in pages.values { neighbour.view.isHidden = alone }
            // Behind a page pulled past its end, or a neighbour still loading.
            if !alone { backgroundColor = webView.underPageBackgroundColor }
        }

        /// Scrolls the neighbours to where the page is, and those still
        /// loading once they are there.
        func align(with scroll: UIScrollView, touch: Touch) {
            anchor = Anchor(scroll: scroll.contentOffset.y, inset: scroll.adjustedContentInset, touch: touch)
            for neighbour in pages.values { align(neighbour) }
        }

        private func align(_ neighbour: Neighbour) {
            guard let anchor else { return }
            neighbour.view.frame.origin.y = -region.top + neighbour.align(with: anchor)
            guard let row = anchor.touch.at else { return }
            neighbour.align(with: anchor, row: row) { [weak self, weak neighbour] in
                guard let self, let neighbour else { return }
                neighbour.view.frame.origin.y = -region.top
            }
        }

        func hidePicture() {
            slides += 1
            strip.layer.removeAllAnimations()
            offset = 0
            isUpright = false
            picture?.removeFromSuperview()
            picture = nil
            backgroundColor = .clear
            for neighbour in pages.values { neighbour.view.isHidden = false }
        }

        /// Slides the rest of the way at the finger's speed.
        func slide(to target: CGFloat, velocity: CGFloat, completion: @escaping @MainActor () -> Void) {
            let distance = target - offset
            let speed = distance == 0 ? 0 : velocity / distance
            slides += 1
            let slide = slides
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: max(0, speed),
                           options: [.allowUserInteraction]) {
                self.offset = target
            } completion: { [weak self] _ in
                guard self?.slides == slide else { return }
                completion()
            }
        }

        /// Stops where it is on screen, for a finger to take over. Returns the offset there.
        func catchSlide() -> CGFloat {
            slides += 1
            let shown = strip.layer.presentation()?.affineTransform().tx ?? offset
            strip.layer.removeAllAnimations()
            offset = shown
            return shown
        }

        private func makeNeighbour() -> Neighbour {
            let neighbour = Neighbour(attributes: attributes)
            neighbour.onReady = { [weak self, weak neighbour] in
                guard let self, let neighbour, pages.values.contains(where: { $0 === neighbour }) else { return }
                align(neighbour)
                loadAround()
            }
            neighbour.onLoaded = { [weak self, weak neighbour] in
                guard let self, let neighbour, neighbour === current else { return }
                onLoaded?()
            }
            return neighbour
        }

        /// Where a page is in the strip, sideways.
        private func x(of place: Int) -> CGFloat {
            CGFloat(request.rtl ? -place : place) * region.page.width
        }

        private func put(_ place: Int) {
            pages[place]?.view.frame = CGRect(x: x(of: place), y: -region.top,
                                              width: region.page.width, height: region.page.height)
        }
    }

    /// Where the page is as a drag starts, for its neighbours to be there too.
    struct Anchor {
        let scroll: CGFloat
        let inset: UIEdgeInsets
        let touch: Touch
    }

    /// The page on one side, loaded ahead in a web view of its own.
    final class Neighbour: NSObject, WKNavigationDelegate {
        /// Where the page goes; its web view is only made to load one.
        let view = UIView()
        private(set) var webView: WKWebView?
        private(set) var url: URL?
        /// nil until it has loaded.
        private(set) var page: Page?
        /// Until it has said all of itself, or failed.
        private(set) var isLoading = false {
            didSet { if oldValue, !isLoading { onLoaded?() } }
        }
        var onReady: (() -> Void)?
        var onLoaded: (() -> Void)?
        private let attributes: @MainActor () async -> String?

        init(attributes: @escaping @MainActor () async -> String?) {
            self.attributes = attributes
            super.init()
        }

        /// The app's own web view, so the server sees the same app and the
        /// same signed-in person. No bridge answers in it.
        private func makeWebView() -> WKWebView {
            let webView = Hotwire.config.makeWebView()
            webView.navigationDelegate = self
            webView.scrollView.contentInsetAdjustmentBehavior = .never
            webView.frame = view.bounds
            webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            webView.alpha = 0
            view.addSubview(webView)
            self.webView = webView
            return webView
        }

        func load(_ url: URL) {
            self.url = url
            page = nil
            guard ["http", "https"].contains(url.scheme?.lowercased()) else { return }
            isLoading = true
            // It still shows the page it had, which isn't this one. Clear
            // rather than hidden, so the new one is drawn meanwhile.
            webView?.alpha = 0
            var request = URLRequest(url: url)
            // What Turbo sends when it loads a page ahead.
            request.setValue("prefetch", forHTTPHeaderField: "X-Sec-Purpose")
            (webView ?? makeWebView()).load(request)
        }

        func loaded(_ page: Page) {
            self.page = page
            onReady?()
        }

        /// Scrolls it level with the page; returns how far down it moves.
        func align(with anchor: Anchor) -> CGFloat {
            let top = anchor.touch.top
            let scroll = anchor.scroll + anchor.inset.top
            guard let own = webView?.scrollView, let page else {
                return Pager.placement(scroll: scroll, top: top, neighbourTop: page?.top).down
            }
            own.contentInset = anchor.inset
            // A shorter page than the one that shows can't be scrolled as far.
            let most = max(0, spare(anchor.inset) + top - (page.top ?? top))
            let place = Pager.placement(scroll: min(scroll, most), top: top, neighbourTop: page.top)
            own.contentOffset.y = place.scroll - anchor.inset.top
            return place.down
        }

        /// Scrolls it to the row the page is at, if it has it. Not from its
        /// own JavaScript, which would leave the bars' insets out.
        func align(with anchor: Anchor, row: Touch.Row, done: @escaping @MainActor () -> Void) {
            guard let webView else { return }
            Task {
                guard let place = try? await webView.evaluateJavaScript(Pager.alignScript(row)) as? NSNumber else { return }
                webView.scrollView.contentOffset.y = min(CGFloat(place.doubleValue), max(0, spare(anchor.inset))) - anchor.inset.top
                done()
            }
        }

        /// How much higher it is than what shows of it.
        private func spare(_ inset: UIEdgeInsets) -> CGFloat {
            guard let own = webView?.scrollView else { return 0 }
            let isShort = own.contentSize.height <= own.bounds.height
            let height = isShort ? page?.height ?? own.contentSize.height : own.contentSize.height
            return height + inset.top + inset.bottom - own.bounds.height
        }

        /// Seen once it is drawn, and where the page is: until then it may
        /// be the page it had, or this one elsewhere.
        private func reveal() async {
            guard let webView, webView.alpha == 0 else { return }
            let url = url
            _ = try? await webView.callAsyncJavaScript(Pager.drawnScript, contentWorld: .page)
            guard url == self.url else { return }
            webView.alpha = 1
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
            failed(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            failed(error)
        }

        /// Not by asking another page of it.
        private func failed(_ error: any Error) {
            if (error as NSError).code != NSURLErrorCancelled { isLoading = false }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let url = url
            Task {
                let script = Pager.prepareScript(await attributes() ?? "{}")
                // Its JavaScript may not have started: until it has, the page
                // can't say what it was sent as, nor where a row is.
                for time in 1...Pager.asks {
                    let answer = try? await webView.evaluateJavaScript(script) as? String
                    // Another page may have been asked of it meanwhile.
                    guard url == self.url else { return }
                    guard let answer, let page = try? JSONDecoder().decode(Page.self, from: Data(answer.utf8)) else {
                        return isLoading = false
                    }
                    if page != self.page { loaded(page) }
                    // A web half from before this never says.
                    if page.html != nil || time == Pager.patience {
                        isLoading = false
                        await reveal()
                    }
                    if page.html != nil { return }
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
            }
        }
    }

    /// A one-finger pan that starts sideways, once the page has said that a
    /// drag from there may turn it.
    final class Pan: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
        var mayBegin: ((CGPoint) -> Bool)?
        /// Whether a finger there goes on from a page still coming in, which
        /// can't be asked.
        var goesOn: ((CGPoint) -> Bool)?
        /// Asks the page about a finger it hasn't answered for.
        var ask: ((CGPoint) -> Void)?
        private var turns: Bool?
        private var hasAsked = false
        private var isGoingOn = false

        init() {
            super.init(target: nil, action: nil)
            maximumNumberOfTouches = 1
            delegate = self
        }

        /// The page's answer to the finger that went down.
        func answer(turns: Bool) {
            self.turns = turns
            if !turns, !isGoingOn, state == .possible { state = .failed }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if numberOfTouches == 0 {
                turns = nil
                hasAsked = false
                isGoingOn = touches.first.map { goesOn?($0.location(in: view)) == true } ?? false
            }
            super.touchesBegan(touches, with: event)
        }

        // Held until the page answers, a few milliseconds.
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            if turns == true || isGoingOn {
                super.touchesMoved(touches, with: event)
            } else if turns == nil, !hasAsked, let touch = touches.first {
                hasAsked = true
                ask?(touch.location(in: view))
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (turns == true || isGoingOn) && mayBegin?(velocity(in: view)) == true
        }

        // The page's own recognizers run all along; its scroll is paused
        // while the pager moves.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            var view = other.view
            while let current = view {
                if current is WKWebView { return true }
                view = current.superview
            }
            return false
        }
    }
}
