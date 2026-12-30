//
//  PagerRouteDecisionHandler.swift
//  Bridgekit
//
//  Keeps to one pager screen: a visit to one of the pager's pages, from a
//  form just saved, a notification or a link, goes back to the screen that
//  is open and turns it to that page, instead of opening a second one on
//  top. Which pages those are is the path configuration's to say, with
//  "pager": true. See docs/components/pager.md.
//
//      Hotwire.registerRouteDecisionHandlers([
//          PagerRouteDecisionHandler(),
//          AppNavigationRouteDecisionHandler(),
//          SafariViewControllerRouteDecisionHandler(),
//          SystemNavigationRouteDecisionHandler()
//      ])
//
//  With no pager open in that tab the visit goes on as usual.
//

@preconcurrency import HotwireNative
import UIKit
import WebKit

@MainActor
public final class PagerRouteDecisionHandler: @preconcurrency RouteDecisionHandler {
    public let name = "bridgekit-pager"

    public init() {}

    public func matches(proposal: VisitProposal, configuration: Navigator.Configuration) -> Bool {
        proposal.properties["pager"] as? Bool == true && proposal.url.host == configuration.startLocation.host
    }

    public func handle(proposal: VisitProposal, configuration: Navigator.Configuration, navigator: Navigating) -> Router.Decision {
        let webView = (navigator as? Navigator)?.session.webView
        return Self.show(proposal.url, in: navigator.rootViewController, webView: webView) ? .cancel : .navigate
    }

    /// Whether there was a screen to go back to.
    static func show(_ url: URL, in navigation: UINavigationController, webView: WKWebView?) -> Bool {
        guard let screen = navigation.viewControllers.last(where: { Pager.screens.object(forKey: $0) != nil }),
              let pager = Pager.screens.object(forKey: screen) else { return false }

        let isUnderModal = navigation.presentedViewController != nil
        if navigation.topViewController === screen {
            guard pager.show(url) else { return false }
        } else {
            guard let webView else { return false }
            Pager.leave(url, in: webView)
            navigation.popToViewController(screen, animated: !isUnderModal && navigation.view.window != nil)
        }
        if isUnderModal { navigation.dismiss(animated: true) }
        return true
    }
}
