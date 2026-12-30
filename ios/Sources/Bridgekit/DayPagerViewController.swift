//
//  DayPagerViewController.swift
//  Bridgekit
//
//  The days of "day-pager": three pages side by side, the day before, the
//  day and the day after, each a web view with a Session of its own (a
//  Navigator's one web view can only be in one place). After a swipe the page
//  that went out of reach comes round to the far side and loads the next day
//  along, so the one beyond is always ready. A jump (a day tapped in the
//  header) slides the old day out as a picture once the new one has drawn.
//
//  It is a child of the page's own view controller, over its web view from
//  `top` down. Links in a day go to the page's Navigator, as if tapped on the
//  page: pushed, or a sheet, by the app's path configuration.
//
//  A day may mark its rows with data-day-pager-minute (minutes since
//  midnight): the days beside it then open at the time on screen. The row a
//  day opens at first is the one with data-day-pager-start.
//

@preconcurrency import HotwireNative
import UIKit
import WebKit

final class DayPagerViewController: UIViewController {
    private struct Turn {
        let id = UUID()
        let direction: CGFloat
        let picture: UIView
    }

    private(set) var date: String
    var onSettle: ((String) -> Void)?
    /// Where the days start, in points under the page's top.
    var top: Double {
        didSet { topConstraint?.constant = top }
    }

    private var template: String
    private let pager = UIScrollView()
    private var pages: [DayPage] = []
    private var topConstraint: NSLayoutConstraint?
    private var turn: Turn?
    private let feedback = UISelectionFeedbackGenerator()

    private var owner: (UIViewController & Visitable)? {
        parent as? UIViewController & Visitable
    }

    /// The Session showing the page itself, and its Navigator.
    private var ownerSession: Session? { owner?.visitableDelegate as? Session }
    private var navigator: SessionDelegate? { ownerSession?.delegate }

    init(template: String, date: String, top: Double) {
        self.template = template
        self.date = date
        self.top = top
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: On and off the page

    func install(in owner: UIViewController) {
        owner.addChild(self)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = owner.view.backgroundColor
        // Under anything else on the screen, such as a floating button.
        if let page = (owner as? Visitable)?.visitableView, page.superview === owner.view {
            page.allowsPullToRefresh = false
            owner.view.insertSubview(view, aboveSubview: page)
        } else {
            owner.view.addSubview(view)
        }
        let topConstraint = view.topAnchor.constraint(equalTo: owner.view.safeAreaLayoutGuide.topAnchor, constant: top)
        self.topConstraint = topConstraint
        NSLayoutConstraint.activate([
            topConstraint,
            view.leadingAnchor.constraint(equalTo: owner.view.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: owner.view.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: owner.view.bottomAnchor)
        ])
        didMove(toParent: owner)
        loadPages()
        trackScrolling()
    }

    func uninstall() {
        let owner = owner
        pages.forEach { $0.remove() }
        pages = []
        willMove(toParent: nil)
        view.removeFromSuperview()
        removeFromParent()
        owner?.visitableView.allowsPullToRefresh = true
        owner?.setContentScrollView(owner?.visitableView.webView?.scrollView, for: .all)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.clipsToBounds = true
        pager.frame = view.bounds
        pager.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pager.isPagingEnabled = true
        pager.showsHorizontalScrollIndicator = false
        pager.contentInsetAdjustmentBehavior = .never
        pager.scrollsToTop = false
        pager.delegate = self
        view.addSubview(pager)
        pages = (0..<3).map { _ in
            let page = DayPage(delegate: self, background: view.backgroundColor)
            page.onRender = { [weak self, weak page] in
                if let page { self?.rendered(page) }
            }
            pager.addSubview(page.container)
            return page
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutPages()
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        // The swipe from the left edge still goes back.
        if let back = parent?.navigationController?.interactivePopGestureRecognizer {
            pager.panGestureRecognizer.require(toFail: back)
        }
    }

    // MARK: From the page

    /// The page connected again: its days load again in place, or as the
    /// ones of another address, on the day on screen.
    func show(template: String) {
        if template == self.template {
            pages.forEach { $0.refresh() }
        } else {
            self.template = template
            loadPages()
        }
    }

    func go(to target: String) {
        // Mid-swipe the day that settles is told instead.
        guard DayPagerDate.isDate(target), target != date, !pager.isDragging, !pager.isDecelerating else { return }

        turn?.picture.removeFromSuperview()
        slideOut(towards: target < date ? -1 : 1)
        date = target
        loadPages()
        onSettle?(date)
    }

    // MARK: Pages

    private func loadPages() {
        for (position, page) in pages.enumerated() {
            load(page, date: DayPagerDate.adding(position - 1, to: date))
        }
    }

    private func load(_ page: DayPage, date: String) {
        guard let url = DayPagerDate.url(template, on: date) else { return }
        page.load(url, in: self)
    }

    private func layoutPages() {
        let size = pager.bounds.size
        guard size.width > 0 else { return }

        // Bounds and centre, not the frame: right under a transform too.
        for (position, page) in pages.enumerated() {
            page.container.bounds = CGRect(origin: .zero, size: size)
            page.container.center = CGPoint(x: (CGFloat(position) + 0.5) * size.width, y: size.height / 2)
        }
        pager.contentSize = CGSize(width: size.width * 3, height: size.height)
        if !pager.isDragging, !pager.isDecelerating {
            pager.contentOffset = CGPoint(x: size.width, y: 0)
        }
    }

    private func rendered(_ page: DayPage) {
        guard page.fresh else { return }
        page.fresh = false
        page.scroll(to: DayPagerScript.start)
        if page === pages[1], turn != nil { slideIn() }
    }

    /// The bars follow the day's own scrolling (iOS 26's tab bar).
    private func trackScrolling() {
        guard pages.count == 3 else { return }
        owner?.setContentScrollView(pages[1].webView.scrollView, for: .bottom)
        for (position, page) in pages.enumerated() { page.webView.scrollView.scrollsToTop = position == 1 }
    }

    // MARK: A swipe

    private func settle() {
        let width = pager.bounds.width
        guard width > 0, pages.count == 3 else { return }

        let step = Int((pager.contentOffset.x / width).rounded()) - 1
        guard step != 0 else {
            onSettle?(date)
            return
        }

        pages = step > 0 ? [pages[1], pages[2], pages[0]] : [pages[2], pages[0], pages[1]]
        date = DayPagerDate.adding(step, to: date)
        layoutPages()
        pager.contentOffset = CGPoint(x: width, y: 0)
        load(step > 0 ? pages[2] : pages[0], date: DayPagerDate.adding(step, to: date))
        trackScrolling()
        feedback.selectionChanged()
        onSettle?(date)
    }

    /// The days beside this one open at the time it shows.
    private func matchTime() {
        guard pages.count == 3 else { return }
        pages[1].webView.evaluateJavaScript(DayPagerScript.minute) { [weak self] result, _ in
            guard let self, pages.count == 3, let minute = (result as? NSNumber)?.intValue else { return }
            for page in [pages[0], pages[2]] { page.scroll(to: DayPagerScript.row(at: minute)) }
        }
    }

    // MARK: A jump

    private func slideOut(towards direction: CGFloat) {
        guard pages.count == 3, let picture = pages[1].container.snapshotView(afterScreenUpdates: false) else { return }
        picture.frame = pages[1].container.frame
        pager.addSubview(picture)
        let current = Turn(direction: direction, picture: picture)
        turn = current
        pager.isScrollEnabled = false

        // Never stuck on a day that takes too long to draw.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if self?.turn?.id == current.id { self?.slideIn() }
        }
    }

    private func slideIn() {
        guard let turn, pages.count == 3 else { return }
        self.turn = nil
        pager.isScrollEnabled = true

        let page = pages[1].container
        guard !UIAccessibility.isReduceMotionEnabled else {
            UIView.animate(withDuration: 0.2) { turn.picture.alpha = 0 } completion: { _ in turn.picture.removeFromSuperview() }
            return
        }
        let width = pager.bounds.width
        page.transform = CGAffineTransform(translationX: turn.direction * width, y: 0)
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0.3, options: .allowUserInteraction) {
            turn.picture.transform = CGAffineTransform(translationX: -turn.direction * width, y: 0)
            page.transform = .identity
        } completion: { _ in
            turn.picture.removeFromSuperview()
        }
    }
}

extension DayPagerViewController: UIScrollViewDelegate {
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        feedback.prepare()
        matchTime()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        settle()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle() }
    }
}

// MARK: - The days' own sessions hand their visits to the page's Navigator

extension DayPagerViewController: @preconcurrency SessionDelegate {
    func session(_ session: Session, didProposeVisit proposal: VisitProposal) {
        // A day's own form landing back on it: again in place, not on top.
        if let page = pages.first(where: { $0.session === session }), page.url == proposal.url {
            session.reload()
        } else if let ownerSession {
            navigator?.session(ownerSession, didProposeVisit: proposal)
        }
    }

    func session(_ session: Session, didProposeVisitToCrossOriginRedirect location: URL) {
        if let ownerSession { navigator?.session(ownerSession, didProposeVisitToCrossOriginRedirect: location) }
    }

    func session(_ session: Session, didFailRequestForVisitable visitable: Visitable, error: HotwireNativeError) {
        (visitable as? ErrorPresenter)?.presentError(error) {
            session.visit(visitable, reload: true)
        }
        if turn != nil { slideIn() }
    }

    func session(_ session: Session, decidePolicyFor navigationAction: WKNavigationAction) -> WebViewPolicyManager.Decision {
        navigator?.session(session, decidePolicyFor: navigationAction) ?? .allow
    }

    func sessionWebViewProcessDidTerminate(_ session: Session) {
        session.reload()
    }
}

/// A day's web view, its Session and the controller showing it.
@MainActor
final class DayPage {
    let webView: WKWebView
    let session: Session
    let container = UIView()
    var onRender: (() -> Void)?
    /// Loaded and not drawn yet.
    var fresh = false
    private(set) var url: URL?
    private var controller: DayPageController?

    init(delegate: SessionDelegate, background: UIColor?) {
        webView = Hotwire.config.makeWebView()
        session = Session(webView: webView)
        session.pathConfiguration = Hotwire.config.pathConfiguration
        session.delegate = delegate
        container.backgroundColor = background
        webView.scrollView.alwaysBounceVertical = true
    }

    /// Another day in the same web view: a new controller, visited by the
    /// same Session.
    func load(_ url: URL, in parent: UIViewController) {
        self.url = url
        fresh = true
        let next = DayPageController(url: url)
        next.background = container.backgroundColor
        next.onRender = { [weak self] in self?.onRender?() }
        session.visit(next, action: .advance)
        parent.addChild(next)
        next.view.frame = container.bounds
        next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(next.view)
        next.didMove(toParent: parent)
        detach(controller)
        controller = next
    }

    /// Again, morphed in place: a Turbo visit to a page's own address is a
    /// page refresh, which Hotwire Native leaves to the web view.
    func refresh() {
        webView.evaluateJavaScript("window.Turbo ? Turbo.visit(location.href, { action: 'replace' }) : location.reload()")
    }

    /// To the row a DayPagerScript finds, natively, so it is there at once
    /// whether the page is on screen or beside it.
    func scroll(to row: String) {
        webView.evaluateJavaScript(row) { [weak self] result, _ in
            guard let scrollView = self?.webView.scrollView, let top = (result as? NSNumber)?.doubleValue else { return }
            let inset = scrollView.adjustedContentInset
            let last = scrollView.contentSize.height + inset.bottom - scrollView.bounds.height
            scrollView.contentOffset.y = max(-inset.top, min(top - inset.top, last))
        }
    }

    func remove() {
        detach(controller)
        controller = nil
        container.removeFromSuperview()
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    private func detach(_ controller: UIViewController?) {
        controller?.willMove(toParent: nil)
        controller?.view.removeFromSuperview()
        controller?.removeFromParent()
    }
}

final class DayPageController: HotwireWebViewController {
    var background: UIColor?
    var onRender: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = background
        visitableView.backgroundColor = background
    }

    override func visitableDidRender() {
        super.visitableDidRender()
        onRender?()
    }
}

/// What the pager asks a day's page.
enum DayPagerScript {
    private static let rows = #"[...document.querySelectorAll("[data-day-pager-minute]")]"#

    /// Where a row goes on the page: under its scroll-margin-top, if it has one.
    private static let top = "row.getBoundingClientRect().top + window.scrollY - (parseFloat(getComputedStyle(row).scrollMarginTop) || 0)"

    /// The time at the top of the screen; null without marked rows.
    static let minute = """
    (() => { const row = \(rows).find((row) => row.getBoundingClientRect().bottom > 8); return row ? Number(row.dataset.dayPagerMinute) : null })()
    """

    /// Where the row at a time is on the page, in points from its top.
    static func row(at minute: Int) -> String {
        """
        (() => { const row = \(rows).findLast((row) => Number(row.dataset.dayPagerMinute) <= \(minute)); return row ? \(top) : null })()
        """
    }

    static let start = """
    (() => { const row = document.querySelector("[data-day-pager-start]"); return row ? \(top) : null })()
    """
}
