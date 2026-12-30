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
//    "disconnect" {}
//  Native → web, as the reply to "connect", when a swipe or a pull is let go:
//    { direction: "previous" | "next" | "above" | "below" }  the web loads that page into its frame
//    { url }  the same for any page: a visit that PagerRouteDecisionHandler brought here
//
//  Two spare web views hold the neighbours, off either side of the screen. A
//  sideways drag puts a picture of the page over it and moves the three
//  together, like a paging UIScrollView. Letting go past the middle, or with
//  a flick, asks the web for that page and slides the rest of the way; the
//  neighbour stays on screen until the web has painted the same page under
//  it. With no page on that side the content resists and springs back.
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
        /// Let go towards a page, asked of the web. `from` is what was on
        /// either side: the new page says something else.
        case turning(from: Pager.Sides, painted: Bool, settled: Bool)
        case returning
        /// The page is loading another by itself, under a picture of this one.
        case jumping
        case leaving
    }

    private(set) var phase = Phase.idle
    private(set) var request: Pager.Request?
    private(set) var stage: Pager.Stage?
    private(set) var pan: Pager.Pan?
    let pull = Pager.Pull()
    private var pulledTo: Pager.Direction?
    /// Whose pull to refresh gives way to the page above.
    private weak var refreshing: VisitableView?
    private var touch = Pager.Touch()
    private var timeout: Task<Void, Never>?
    private var asked = Pager.Asked()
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
            asked.pageURL = message.metadata?.url
            isLeaving = false
            connect(request)
            if phase == .idle, !(request.again && asked.tries > 0) { showAsked() }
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
            asked.url = nil
            switch phase {
            case .turning: goBack()
            case .jumping: finish()
            default: break
            }
        case "disconnect":
            // The page being turned goes before the new one connects.
            switch phase {
            case .turning, .jumping: break
            default: remove()
            }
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

    private func connect(_ request: Pager.Request) {
        let isRepeat = request.again && request.sides == self.request?.sides
        let isForward = request.position.map { $0 >= self.request?.position ?? $0 } ?? true
        self.request = request
        if let viewController { Pager.screens.setObject(self, forKey: viewController) }
        install()
        installPull()

        switch phase {
        case .idle:
            if !isRepeat { loadNeighbours() }
        case .turning(let from, _, let settled) where request.sides != from:
            phase = .turning(from: from, painted: true, settled: settled)
            finishTurn()
        case .jumping where !request.again:
            leave(isForward: isForward)
        case .turning, .dragging, .returning, .jumping, .leaving:
            break
        }
    }

    /// Shows a page asked for elsewhere: now, or once this screen is back.
    /// Whether it does.
    func show(_ url: URL, isOnScreen: Bool) -> Bool {
        guard !isLeaving else {
            isLeaving = false
            return false
        }
        asked = Pager.Asked(url: url.absoluteString, pageURL: asked.pageURL)
        if isOnScreen, phase == .idle, request != nil { showAsked() }
        return true
    }

    private func showAsked() {
        guard let url = asked.next() else { return }
        reply(to: "connect", with: Pager.Show(url: url))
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

        let pan = Pager.Pan()
        pan.addTarget(self, action: #selector(panned))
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

    private func loadNeighbours() {
        guard let request, let stage, let webView, let view = viewController?.view else { return }
        stage.region = Pager.Region(page: webView.convert(webView.bounds, to: view), top: 0)
        stage.load(request)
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

    private func mayBegin(_ velocity: CGPoint) -> Bool {
        guard phase == .idle, let request, let viewController, abs(velocity.x) > abs(velocity.y) else { return false }
        guard request.url(at: request.direction(of: velocity.x)) == nil else { return true }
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
        guard phase == .idle, let stage, let webView, let view = viewController?.view else { return }
        phase = .dragging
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
        let hasPage = request.url(at: request.direction(of: offset)) != nil
        stage.offset = hasPage ? offset : Pager.resisted(offset, width: stage.bounds.width)
    }

    func letGo(at offset: CGFloat, velocity: CGFloat) {
        guard phase == .dragging, let request, let stage else { return }
        let direction = request.direction(of: offset)
        guard request.url(at: direction) != nil,
              Pager.turns(offset: offset, velocity: velocity, width: stage.bounds.width) else { return goBack(velocity) }

        phase = .turning(from: request.sides, painted: false, settled: false)
        playHaptic()
        // Asked for now rather than once it has slid in: it is usually there
        // by then.
        reply(to: "connect", with: Pager.Turn(direction: direction))
        stage.slide(to: offset < 0 ? -stage.bounds.width : stage.bounds.width, velocity: velocity) { [weak self] in
            guard let self, case .turning(let from, let painted, _) = phase else { return }
            phase = .turning(from: from, painted: painted, settled: true)
            finishTurn()
        }
        giveUpLater()
    }

    private func giveUpLater() {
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
        guard phase == .turning(from: turnedFrom, painted: true, settled: true) else { return }
        finish()
    }

    private var turnedFrom: Pager.Sides {
        if case .turning(let from, _, _) = phase { return from }
        return Pager.Sides()
    }

    /// The page itself again, with its own neighbours.
    private func finish() {
        reset()
        loadNeighbours()
        showAsked()
    }

    private func reset() {
        timeout?.cancel()
        timeout = nil
        pausedScroll?.isEnabled = true
        pausedScroll = nil
        phase = .idle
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
            again = try container.decodeIfPresent(Bool.self, forKey: .again) ?? false
        }

        private enum CodingKeys: String, CodingKey {
            case previous, next, above, below, pull, release, position, rtl, haptic, again
        }

        var sides: Sides { Sides(previous: previous, next: next) }

        /// The page a drag of `offset` brings in: to the left the next one,
        /// or the previous where the page reads right to left.
        func direction(of offset: CGFloat) -> Direction {
            (offset < 0) != rtl ? .next : .previous
        }

        func url(at direction: Direction) -> URL? {
            switch direction {
            case .previous: previous.flatMap(URL.init(string:))
            case .next: next.flatMap(URL.init(string:))
            // Not loaded ahead: the web knows where they are.
            case .above, .below: nil
            }
        }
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
    }

    struct Failure: Decodable {
        let leaving: Bool?
    }

    struct Show: Encodable {
        let url: String
    }

    /// A page asked for elsewhere. Coming back, the screen first shows the
    /// page it had, perhaps twice (a saved copy, then the page), and a load
    /// begun in the first goes with it: it is asked for once more then.
    struct Asked: Equatable {
        var url: String?
        /// The page that shows.
        var pageURL: String?
        private(set) var tries = 0

        init(url: String? = nil, pageURL: String? = nil) {
            self.url = url
            self.pageURL = pageURL
        }

        /// The page to ask the web for, if it is still to be shown. The first
        /// time even when it is the one that shows: it may have changed.
        mutating func next() -> String? {
            guard let url, tries == 0 || (tries < 2 && url != pageURL) else {
                self.url = nil
                return nil
            }
            tries += 1
            return url
        }
    }

    /// The pager of each screen that has one, in any tab.
    static let screens = NSMapTable<UIViewController, PagerComponent>.weakToWeakObjects()

    /// How long a neighbour waits on screen for the page under it.
    nonisolated static let timeout: UInt64 = 8_000_000_000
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

    static let attributesScript = "JSON.stringify({ ...document.documentElement.dataset })"

    /// Gives a neighbour the page's attributes (a JSON object) and returns
    /// where its pager starts.
    static func prepareScript(_ attributes: String) -> String {
        """
        (() => {
          Object.assign(document.documentElement.dataset, \(attributes))
          const page = document.querySelector('[data-bridgekit--pager-target~="page"]')
          return page ? page.getBoundingClientRect().top + window.scrollY : null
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
                place()
            }
        }

        var offset: CGFloat = 0 {
            didSet { strip.transform = CGAffineTransform(translationX: isUpright ? 0 : offset, y: isUpright ? offset : 0) }
        }

        /// Whether the picture leaves up or down, after a pull.
        var isUpright = false

        // (UIResponder has a next of its own.)
        private(set) var before: Neighbour?
        private(set) var after: Neighbour?
        private(set) var picture: UIView?
        private let strip = UIView()
        private let attributes: @MainActor () async -> String?
        private var rtl = false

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

        func load(_ request: Request) {
            rtl = request.rtl
            before = neighbour(before, at: request.url(at: .previous))
            after = neighbour(after, at: request.url(at: .next))
            place()
        }

        func clear() {
            hidePicture()
            for neighbour in [before, after] { neighbour?.view.removeFromSuperview() }
            before = nil
            after = nil
        }

        /// alone: over the page itself, without its neighbours.
        func show(pictureOf webView: WKWebView, alone: Bool = false) {
            hidePicture()
            let area = CGRect(x: 0, y: webView.bounds.height - bounds.height, width: bounds.width, height: bounds.height)
            let picture = webView.resizableSnapshotView(from: area, afterScreenUpdates: false, withCapInsets: .zero) ?? UIView()
            picture.frame = bounds
            strip.addSubview(picture)
            self.picture = picture
            for neighbour in [before, after] { neighbour?.view.isHidden = alone }
            // Behind a page pulled past its end, or a neighbour still loading.
            if !alone { backgroundColor = webView.underPageBackgroundColor }
        }

        /// Scrolls the neighbours to where the page is.
        func align(with scroll: UIScrollView, touch: Touch) {
            for neighbour in [before, after].compactMap({ $0 }) {
                let down = neighbour.align(with: scroll, top: touch.top)
                neighbour.view.frame.origin.y = -region.top + down
                if let row = touch.at { neighbour.align(with: scroll, row: row) { [weak self, weak neighbour] in
                    guard let self, let neighbour else { return }
                    neighbour.view.frame.origin.y = -region.top
                } }
            }
        }

        func hidePicture() {
            strip.layer.removeAllAnimations()
            offset = 0
            isUpright = false
            picture?.removeFromSuperview()
            picture = nil
            backgroundColor = .clear
            for neighbour in [before, after] { neighbour?.view.isHidden = false }
        }

        /// Slides the rest of the way at the finger's speed.
        func slide(to target: CGFloat, velocity: CGFloat, completion: @escaping @MainActor () -> Void) {
            let distance = target - offset
            let speed = distance == 0 ? 0 : velocity / distance
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: max(0, speed),
                           options: [.allowUserInteraction]) {
                self.offset = target
            } completion: { _ in
                completion()
            }
        }

        private func neighbour(_ current: Neighbour?, at url: URL?) -> Neighbour? {
            guard let url else {
                current?.view.removeFromSuperview()
                return nil
            }
            let neighbour = current ?? Neighbour(attributes: attributes)
            if neighbour.view.superview == nil { strip.addSubview(neighbour.view) }
            neighbour.load(url)
            return neighbour
        }

        private func place() {
            let width = region.page.width
            for (neighbour, side) in [(before, rtl ? 1 : -1), (after, rtl ? -1 : 1)] {
                neighbour?.view.frame = CGRect(x: CGFloat(side) * width, y: -region.top,
                                                  width: width, height: region.page.height)
            }
        }
    }

    /// The page on one side, loaded ahead in a web view of its own.
    final class Neighbour: NSObject, WKNavigationDelegate {
        /// Where the page goes; its web view is only made to load one.
        let view = UIView()
        private(set) var webView: WKWebView?
        private let attributes: @MainActor () async -> String?
        private var top: CGFloat?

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
            view.addSubview(webView)
            self.webView = webView
            return webView
        }

        func load(_ url: URL) {
            top = nil
            guard ["http", "https"].contains(url.scheme?.lowercased()) else { return }
            var request = URLRequest(url: url)
            // What Turbo sends when it loads a page ahead.
            request.setValue("prefetch", forHTTPHeaderField: "X-Sec-Purpose")
            (webView ?? makeWebView()).load(request)
        }

        /// Scrolls it level with the page; returns how far down it moves.
        func align(with scroll: UIScrollView, top: CGFloat) -> CGFloat {
            let inset = scroll.adjustedContentInset
            let place = Pager.placement(scroll: scroll.contentOffset.y + inset.top, top: top, neighbourTop: self.top)
            guard let own = webView?.scrollView else { return place.down }
            own.contentInset = inset
            own.contentOffset.y = min(place.scroll, furthest(inset)) - inset.top
            return place.down
        }

        /// Scrolls it to the row the page is at, if it has it. Not from its
        /// own JavaScript, which would leave the bars' insets out.
        func align(with scroll: UIScrollView, row: Touch.Row, done: @escaping @MainActor () -> Void) {
            guard let webView else { return }
            let inset = scroll.adjustedContentInset
            Task {
                guard let place = try? await webView.evaluateJavaScript(Pager.alignScript(row)) as? NSNumber else { return }
                webView.scrollView.contentOffset.y = min(CGFloat(place.doubleValue), furthest(inset)) - inset.top
                done()
            }
        }

        private func furthest(_ inset: UIEdgeInsets) -> CGFloat {
            guard let own = webView?.scrollView else { return 0 }
            return max(0, own.contentSize.height + inset.top + inset.bottom - own.bounds.height)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task {
                let script = Pager.prepareScript(await attributes() ?? "{}")
                top = (try? await webView.evaluateJavaScript(script) as? NSNumber).map { CGFloat($0.doubleValue) }
            }
        }
    }

    /// A one-finger pan that starts sideways, once the page has said that a
    /// drag from there may turn it.
    final class Pan: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
        var mayBegin: ((CGPoint) -> Bool)?
        /// Asks the page about a finger it hasn't answered for.
        var ask: ((CGPoint) -> Void)?
        private var turns: Bool?
        private var hasAsked = false

        init() {
            super.init(target: nil, action: nil)
            maximumNumberOfTouches = 1
            delegate = self
        }

        /// The page's answer to the finger that went down.
        func answer(turns: Bool) {
            self.turns = turns
            if !turns, state == .possible { state = .failed }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if numberOfTouches == 0 {
                turns = nil
                hasAsked = false
            }
            super.touchesBegan(touches, with: event)
        }

        // Held until the page answers, a few milliseconds.
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            if turns == true {
                super.touchesMoved(touches, with: event)
            } else if turns == nil, !hasAsked, let touch = touches.first {
                hasAsked = true
                ask?(touch.location(in: view))
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            turns == true && mayBegin?(velocity(in: view)) == true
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
