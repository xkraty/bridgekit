// The native half of "overscroll": the colours behind the page when it is
// pulled past its top or bottom edge. The web half is bridgekit--overscroll
// (rendered by Bridgekit::Overscroll); contract in docs/components/overscroll.md.
//
// Web → native:
//   "connect"    { top, topDark?, bottom, bottomDark? }
//   "disconnect" the web view's own colour comes back
// No reply.
//
// WKWebView has one colour for both edges (underPageBackgroundColor, by
// default the page's background). Only one edge shows at a time, so it is
// set to an edge's colour while the page is there, and to the page's own in
// between: bars show it too. The web view is the one the navigator's screens
// share, so giving it back matters.

import HotwireNative
import ObjectiveC
import UIKit
import WebKit

public final class OverscrollComponent: BridgeComponent {
    override public nonisolated class var name: String { "overscroll" }

    private weak var webView: WKWebView?

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: Overscroll.Request = message.data(), let webView = delegate?.webView else { return }
            Overscroll.set(request, on: webView)
            self.webView = webView
        case "disconnect":
            // As in "keyboard": the message may reach the screen that holds
            // the shared web view now, not the one that asked.
            for webView in [webView, delegate?.webView].compactMap({ $0 }) {
                Overscroll.set(nil, on: webView)
            }
            webView = nil
        default:
            logger.warning("Unknown overscroll event: \(message.event)")
        }
    }
}

@MainActor
enum Overscroll {
    struct Request: Decodable, Equatable {
        let top: String
        var topDark: String?
        let bottom: String
        var bottomDark: String?

        @MainActor func color(at edge: Edge) -> UIColor? {
            edge == .top ? Overscroll.color(top, dark: topDark) : Overscroll.color(bottom, dark: bottomDark)
        }
    }

    enum Edge {
        case top, bottom
    }

    private static let key = UnsafeRawPointer(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))

    /// The colours of `webView`'s page; nil for the web view's own.
    static func set(_ request: Request?, on webView: WKWebView) {
        let painter = request.map { OverscrollPainter(request: $0, webView: webView) }
        objc_setAssociatedObject(webView, key, painter, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        if painter == nil { webView.underPageBackgroundColor = nil }
    }

    /// The edge the page is at: the top already at rest there, so nothing
    /// changes as a pull starts, but the bottom only once pulled past it. Nil
    /// in between. A page shorter than the screen rests at the top.
    static func edge(offset: CGFloat, from first: CGFloat, to last: CGFloat) -> Edge? {
        if offset <= first + 0.5 { return .top }
        return offset > max(first, last) + 0.5 ? .bottom : nil
    }

    static func color(_ light: String, dark: String?) -> UIColor? {
        guard let light = Bridgekit.color(named: light) else { return nil }
        guard let dark = Bridgekit.color(named: dark) else { return light }
        return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }
}

/// Lives on its web view and follows its scrolling.
@MainActor
final class OverscrollPainter {
    private let request: Overscroll.Request
    private weak var webView: WKWebView?
    private var observation: NSKeyValueObservation?
    /// Outer nil: nothing yet.
    private var painted: UIColor??

    init(request: Overscroll.Request, webView: WKWebView) {
        self.request = request
        self.webView = webView
        paint()
        observation = webView.scrollView.observe(\.contentOffset) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.paint() }
        }
    }

    private func paint() {
        guard let webView else { return }
        let scrollView = webView.scrollView
        let insets = scrollView.adjustedContentInset
        let edge = Overscroll.edge(offset: scrollView.contentOffset.y, from: -insets.top,
                                   to: scrollView.contentSize.height + insets.bottom - scrollView.bounds.height)
        // WebKit keeps the colour as it is now, so dark mode is resolved here;
        // a change of mode shows from the next scroll, which overscroll needs.
        let color = edge.flatMap { request.color(at: $0) }?.resolvedColor(with: webView.traitCollection)
        guard painted != .some(color) else { return }
        painted = .some(color)
        webView.underPageBackgroundColor = color
    }
}
