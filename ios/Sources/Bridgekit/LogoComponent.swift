//
//  LogoComponent.swift
//  Bridgekit
//
//  The native half of "logo": an image in place of the screen's native
//  title. The web half is bridgekit--logo (rendered by Bridgekit::Logo);
//  contract in docs/components/logo.md.
//
//  Web → native:
//    "connect"    { light, dark, label? }  absolute URLs of raster images
//    "disconnect" put the plain title back
//  No reply.
//
//  A UIImageView as navigationItem.titleView, 30 pt tall, as wide as the
//  image's aspect ratio makes it (at most 200 pt). The light and dark images
//  share one UIImageAsset, so the theme switches them by itself. VoiceOver
//  reads the label (else the screen's title) as a header. The plain title
//  stays until the images arrive, and for good if they can't be loaded.
//  Each URL is fetched once per launch (URLSession's cache may keep it on
//  disk too). A title view that isn't the logo's (a title-menu, segments) is
//  left alone. Showing the same logo twice is a no-op.
//

import HotwireNative
import UIKit

public final class LogoComponent: BridgeComponent {
    override public nonisolated class var name: String { "logo" }

    private var shown: Logo.Request?
    private weak var imageView: UIImageView?
    private var loading: Task<Void, Never>?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let request: Logo.Request = message.data() else { return }
            show(request)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown logo event: \(message.event)")
        }
    }

    private func show(_ request: Logo.Request) {
        guard let navigationItem = viewController?.navigationItem else { return }
        if request == shown, imageView != nil, navigationItem.titleView === imageView { return }
        if request == shown, loading != nil { return }
        remove()

        shown = request
        loading = Task { [weak self] in
            let image = await Logo.image(for: request)
            guard let self, !Task.isCancelled, self.shown == request else { return }
            self.loading = nil
            guard let image else { return }
            self.install(image, label: request.label)
        }
    }

    private func install(_ image: UIImage, label: String?) {
        guard let viewController else { return }
        let navigationItem = viewController.navigationItem
        // A title-menu or segments came first: they keep the title.
        if let titleView = navigationItem.titleView, titleView !== imageView { return }

        let imageView = Logo.view(for: image, label: label ?? viewController.title)
        navigationItem.titleView = imageView
        self.imageView = imageView
    }

    private func remove() {
        loading?.cancel()
        loading = nil
        if let imageView, viewController?.navigationItem.titleView === imageView {
            viewController?.navigationItem.titleView = nil
        }
        imageView = nil
        shown = nil
    }
}

/// The pieces, apart from the component so they can be tested alone.
@MainActor
enum Logo {
    struct Request: Decodable, Equatable {
        let light: URL
        var dark: URL?
        var label: String?
    }

    static let height: CGFloat = 30
    static let maxWidth: CGFloat = 200

    /// How a URL's bytes are fetched; replaced in tests.
    static var fetch: (URL) async throws -> Data = { url in
        try await URLSession.shared.data(from: url).0
    }

    /// Images by URL, for the app's life. Fingerprinted asset URLs change
    /// when the image does, so nothing needs invalidating.
    private static var cache: [URL: UIImage] = [:]
    private static var inFlight: [URL: Task<UIImage?, Never>] = [:]

    static func clearCache() {
        cache = [:]
        inFlight = [:]
    }

    /// The light image, with the dark one registered beside it. Nil when
    /// the light one can't be loaded; a dark one that can't is left out.
    static func image(for request: Request) async -> UIImage? {
        guard let light = await load(request.light) else { return nil }
        guard let darkURL = request.dark, darkURL != request.light, let dark = await load(darkURL) else { return light }

        let asset = UIImageAsset()
        asset.register(light, with: UITraitCollection(userInterfaceStyle: .light))
        asset.register(dark, with: UITraitCollection(userInterfaceStyle: .dark))
        return asset.image(with: UITraitCollection.current)
    }

    static func load(_ url: URL) async -> UIImage? {
        if let image = cache[url] { return image }
        if let task = inFlight[url] { return await task.value }

        let task = Task<UIImage?, Never> {
            guard let data = try? await fetch(url) else { return nil }
            return UIImage(data: data, scale: 1)
        }
        inFlight[url] = task
        let image = await task.value
        inFlight[url] = nil
        if let image { cache[url] = image } else { logger.warning("logo: couldn't load \(url.absoluteString)") }
        return image
    }

    static func size(for image: UIImage) -> CGSize {
        guard image.size.height > 0 else { return CGSize(width: height, height: height) }
        return CGSize(width: min(height * image.size.width / image.size.height, maxWidth), height: height)
    }

    static func view(for image: UIImage, label: String?) -> UIImageView {
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFit
        view.translatesAutoresizingMaskIntoConstraints = false
        let size = size(for: image)
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: size.width),
            view.heightAnchor.constraint(equalToConstant: size.height)
        ])
        view.isAccessibilityElement = true
        view.accessibilityLabel = label
        view.accessibilityTraits = [.header, .image]
        return view
    }
}
