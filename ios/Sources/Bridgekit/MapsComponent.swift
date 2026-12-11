//
//  MapsComponent.swift
//  Bridgekit
//
//  The native half of "maps": a place opens in the person's maps app:
//  Apple Maps, Google Maps or Waze, with an action sheet when more than one
//  is installed. The web half is bridgekit--maps (rendered by
//  Bridgekit::MapsLink); contract in docs/components/maps.md.
//
//  Web → native:
//    "open"  { address?, latitude?, longitude?, name?, directions?, rect? }
//  No reply.
//
//  Google Maps and Waze are offered only when installed, which iOS tells an
//  app only for the schemes in its Info.plist's LSApplicationQueriesSchemes
//  (comgooglemaps, waze). Without them, Apple Maps opens straight away.
//

import HotwireNative
import UIKit

public final class MapsComponent: BridgeComponent {
    override public nonisolated class var name: String { "maps" }

    /// Whether an app is installed; replaced in tests.
    var canOpen: @MainActor (URL) -> Bool = { UIApplication.shared.canOpenURL($0) }
    /// Opens a URL; replaced in tests.
    var open: @MainActor (URL) -> Void = { UIApplication.shared.open($0) }

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "open":
            guard let place: Maps.Place = message.data(), place.isValid else { return }
            show(place)
        default:
            logger.warning("Unknown maps event: \(message.event)")
        }
    }

    private func show(_ place: Maps.Place) {
        let apps = Maps.App.allCases.filter { $0 == .apple || canOpen($0.probe) }
        guard apps.count > 1, let presenter = viewController.map(Confirm.topmost) else {
            return open(Maps.url(for: place, in: .apple))
        }

        let sheet = UIAlertController(title: place.name ?? place.address, message: nil, preferredStyle: .actionSheet)
        for app in apps {
            sheet.addAction(UIAlertAction(title: app.title, style: .default) { [weak self] _ in
                self?.open(Maps.url(for: place, in: app))
            })
        }
        sheet.addAction(UIAlertAction(title: Strings.cancel, style: .cancel))
        if let popover = sheet.popoverPresentationController {
            let view = delegate?.webView ?? presenter.view
            popover.sourceView = view
            popover.sourceRect = place.rect?.cgRect ?? CGRect(x: (view?.bounds.midX ?? 0), y: (view?.bounds.midY ?? 0), width: 1, height: 1)
        }
        presenter.present(sheet, animated: true)
    }
}

@MainActor
enum Maps {
    struct Rect: Decodable, Equatable {
        let x, y, width, height: Double
        var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    }

    struct Place: Decodable, Equatable {
        var address: String?
        var latitude: Double?
        var longitude: Double?
        var name: String?
        var directions: Bool?
        var rect: Rect?

        var coordinate: String? {
            guard let latitude, let longitude else { return nil }
            return "\(latitude),\(longitude)"
        }

        var isValid: Bool { coordinate != nil || !(address ?? "").isEmpty }
    }

    enum App: CaseIterable {
        case apple, google, waze

        var title: String {
            switch self {
            case .apple: "Apple Maps"
            case .google: "Google Maps"
            case .waze: "Waze"
            }
        }

        /// The URL whose openability says the app is installed.
        var probe: URL {
            switch self {
            case .apple: URL(string: "maps://")!
            case .google: URL(string: "comgooglemaps://")!
            case .waze: URL(string: "waze://")!
            }
        }
    }

    static func url(for place: Place, in app: App) -> URL {
        let directions = place.directions == true
        let search = [place.name, place.address].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: ", ")
        var items: [URLQueryItem]
        var components: URLComponents

        switch app {
        case .apple:
            components = URLComponents(string: "https://maps.apple.com/")!
            if directions {
                items = [URLQueryItem(name: "daddr", value: place.coordinate ?? place.address)]
            } else if let coordinate = place.coordinate {
                items = [URLQueryItem(name: "ll", value: coordinate), URLQueryItem(name: "q", value: place.name ?? coordinate)]
            } else {
                items = [URLQueryItem(name: "q", value: search)]
            }
        case .google:
            components = URLComponents(string: "comgooglemaps://")!
            items = directions
                ? [URLQueryItem(name: "daddr", value: place.coordinate ?? place.address), URLQueryItem(name: "directionsmode", value: "driving")]
                : [URLQueryItem(name: "q", value: place.coordinate ?? search)]
        case .waze:
            components = URLComponents(string: "https://waze.com/ul")!
            items = place.coordinate.map { [URLQueryItem(name: "ll", value: $0)] } ?? [URLQueryItem(name: "q", value: place.address ?? search)]
            if directions { items.append(URLQueryItem(name: "navigate", value: "yes")) }
        }
        components.queryItems = items
        return components.url!
    }
}
