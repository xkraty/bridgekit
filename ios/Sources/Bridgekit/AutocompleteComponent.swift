//
//  AutocompleteComponent.swift
//  Bridgekit
//
//  The native half of "autocomplete": a form field that picks one of many
//  opens a sheet with a search field and a list. The web half is
//  bridgekit--autocomplete (rendered by Bridgekit::Autocomplete); contract in
//  docs/components/autocomplete.md.
//
//  Web → native:
//    "open"     { title, placeholder?, value }
//    "results"  { query, options: [{ value, title, subtitle?, image?, initials?, color?, iosIcon? }], note? }
//    "close"    the page went away under the sheet
//  Native → web, as replies to "open":
//    { status: "typing", query } | { status: "picked", value } | { status: "cancelled" }
//
//  A table under a UISearchController in a sheet that stands at half height
//  or full, over whatever the page is in (a modal form too). The page does
//  the searching, with its own session: this reports the text and draws what
//  comes back, unless the text has changed since.
//

import HotwireNative
import UIKit

public final class AutocompleteComponent: BridgeComponent {
    override public nonisolated class var name: String { "autocomplete" }

    private weak var sheet: Autocomplete.Sheet?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "open":
            guard let request: Autocomplete.Request = message.data() else { return }
            open(request, message: message)
        case "results":
            guard let results: Autocomplete.Results = message.data() else { return }
            sheet?.show(results)
        case "close":
            sheet?.close()
        default:
            logger.warning("Unknown autocomplete event: \(message.event)")
        }
    }

    private func open(_ request: Autocomplete.Request, message: Message) {
        // Not whether the last one still exists: UIKit can keep a sheet that
        // was searched in long after it closed.
        guard sheet?.isOpen != true, let presenter = viewController.map(Confirm.topmost) else { return }
        let sheet = Autocomplete.Sheet(request: request) { [weak self] reply in
            self?.reply(with: message.replacing(data: reply))
        }
        self.sheet = sheet
        presenter.present(sheet.wrapped(), animated: true)
    }
}

/// The pieces, apart from the component so they can be tested alone.
@MainActor
enum Autocomplete {
    struct Request: Decodable, Equatable {
        let title: String
        var placeholder: String?
        var value: String?
    }

    struct Option: Decodable, Equatable {
        let value: String
        let title: String
        var subtitle: String?
        var image: URL?
        var initials: String?
        var color: String?
        var iosIcon: String?
    }

    struct Results: Decodable, Equatable {
        let query: String
        let options: [Option]
        var note: String?
    }

    struct Reply: Encodable, Equatable {
        let status: String
        var query: String?
        var value: String?
    }

    final class Sheet: UITableViewController, UISearchResultsUpdating, UISearchBarDelegate, UIAdaptivePresentationControllerDelegate {
        let request: Request
        let search = UISearchController(searchResultsController: nil)
        private(set) var results: Results?
        /// The text last reported to the page.
        private var query = ""
        private var onReply: ((Reply) -> Void)?
        /// Until it has answered; closing or closed after that.
        var isOpen: Bool { onReply != nil }

        init(request: Request, onReply: @escaping (Reply) -> Void) {
            self.request = request
            self.onReply = onReply
            super.init(style: .insetGrouped)
            configure()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        private func configure() {
            title = request.title
            navigationItem.largeTitleDisplayMode = .never
            navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
                self?.close()
            })

            search.searchResultsUpdater = self
            search.obscuresBackgroundDuringPresentation = false
            search.hidesNavigationBarDuringPresentation = false
            search.searchBar.placeholder = request.placeholder
            search.searchBar.autocorrectionType = .no
            search.searchBar.spellCheckingType = .no
            search.searchBar.delegate = self
            navigationItem.searchController = search
            navigationItem.hidesSearchBarWhenScrolling = false
            if #available(iOS 16.0, *) {
                navigationItem.preferredSearchBarPlacement = .stacked
            }
            definesPresentationContext = true
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            tableView.register(UITableViewCell.self, forCellReuseIdentifier: "option")
            tableView.keyboardDismissMode = .onDrag
            tableView.backgroundView = Placeholder()
            update()
        }

        /// In a navigation controller for its bar, as a sheet to drag between
        /// half and full height.
        func wrapped() -> UINavigationController {
            let navigation = UINavigationController(rootViewController: self)
            if let sheet = navigation.sheetPresentationController {
                sheet.detents = [.medium(), .large()]
                sheet.prefersGrabberVisible = true
            }
            navigation.presentationController?.delegate = self
            return navigation
        }

        /// The page's answer to a query; one the text has moved on from is dropped.
        func show(_ results: Results) {
            guard results.query == query else { return }
            self.results = results
            guard isViewLoaded else { return }
            update()
            if !results.options.isEmpty {
                tableView.scrollToRow(at: IndexPath(row: 0, section: 0), at: .bottom, animated: false)
            }
        }

        private func update() {
            tableView.reloadData()
            let options = results?.options ?? []
            (tableView.backgroundView as? Placeholder)?.show(loading: results == nil, note: options.isEmpty ? results?.note : nil)
        }

        /// Closes without a choice.
        func close() {
            finish(Reply(status: "cancelled"))
        }

        private func finish(_ reply: Reply) {
            guard let onReply else { return }
            self.onReply = nil
            onReply(reply)
            // From the presenter: with the search active, dismissing from
            // here would only close the search.
            navigationController?.presentingViewController?.dismiss(animated: true)
        }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            finish(Reply(status: "cancelled"))
        }

        // MARK: Searching

        func updateSearchResults(for searchController: UISearchController) {
            let text = searchController.searchBar.text ?? ""
            guard text != query else { return }
            query = text
            onReply?(Reply(status: "typing", query: text))
        }

        func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
            searchBar.resignFirstResponder()
        }

        // MARK: The list

        override func numberOfSections(in tableView: UITableView) -> Int {
            results?.options.isEmpty == false ? 1 : 0
        }

        override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
            results?.options.count ?? 0
        }

        override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
            results?.note
        }

        override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = tableView.dequeueReusableCell(withIdentifier: "option", for: indexPath)
            guard let option = results?.options[indexPath.row] else { return cell }
            let chosen = option.value == request.value ?? ""
            cell.contentConfiguration = Row.content(for: option, image: option.image.flatMap(Avatar.cached))
            cell.accessoryType = chosen ? .checkmark : .none
            cell.accessibilityTraits = chosen ? [.button, .selected] : .button
            load(option, at: indexPath)
            return cell
        }

        override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
            guard let option = results?.options[indexPath.row] else { return }
            finish(Reply(status: "picked", value: option.value))
        }

        private func load(_ option: Option, at indexPath: IndexPath) {
            guard let url = option.image, Avatar.cached(url) == nil else { return }
            Task { [weak self] in
                guard let image = await Avatar.load(url), let self,
                      let options = results?.options, options.indices.contains(indexPath.row), options[indexPath.row] == option,
                      let cell = tableView.cellForRow(at: indexPath) else { return }
                cell.contentConfiguration = Row.content(for: option, image: image)
            }
        }
    }

    @MainActor
    enum Row {
        /// The picture, else the initials, else the icon, else words alone.
        /// A picture on its way leaves its place, so the words don't move.
        static func content(for option: Option, image: UIImage?) -> UIListContentConfiguration {
            var content = UIListContentConfiguration.subtitleCell()
            content.text = option.title
            content.secondaryText = option.subtitle
            content.secondaryTextProperties.color = .secondaryLabel
            content.textToSecondaryTextVerticalPadding = 2
            if let image {
                content.image = image
            } else if let initials = option.initials {
                content.image = Avatar.initials(initials, color: Bridgekit.color(named: option.color) ?? .systemGray)
            } else if option.image != nil {
                content.image = Avatar.initials("", color: .systemGray4)
            } else {
                content.image = Bridgekit.icon(named: option.iosIcon)
                content.imageProperties.tintColor = Bridgekit.tint(nil)
            }
            return content
        }
    }

    /// Round pictures the size of a row's.
    @MainActor
    enum Avatar {
        static let side: CGFloat = 40

        /// How a URL's bytes are fetched; replaced in tests.
        static var fetch: (URL) async throws -> Data = { url in
            try await URLSession.shared.data(from: url).0
        }

        private static let cache: NSCache<NSURL, UIImage> = {
            let cache = NSCache<NSURL, UIImage>()
            cache.countLimit = 300
            return cache
        }()

        static func cached(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

        /// Nil when it can't be loaded: the row keeps its initials.
        static func load(_ url: URL) async -> UIImage? {
            if let image = cached(url) { return image }
            guard let data = try? await fetch(url), let picture = UIImage(data: data),
                  let small = await picture.byPreparingThumbnail(ofSize: fill(picture.size, scale: 3)) else { return nil }
            let image = round(small)
            cache.setObject(image, forKey: url as NSURL)
            return image
        }

        /// The size, in pixels, that covers a row's circle.
        static func fill(_ size: CGSize, scale: CGFloat) -> CGSize {
            guard size.width > 0, size.height > 0 else { return CGSize(width: side * scale, height: side * scale) }
            let ratio = side * scale / min(size.width, size.height)
            return CGSize(width: (size.width * ratio).rounded(.up), height: (size.height * ratio).rounded(.up))
        }

        static func round(_ picture: UIImage) -> UIImage {
            circle { bounds in
                let ratio = side / min(picture.size.width, picture.size.height)
                let size = CGSize(width: picture.size.width * ratio, height: picture.size.height * ratio)
                picture.draw(in: CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height))
            }
        }

        static func initials(_ text: String, color: UIColor) -> UIImage {
            circle { bounds in
                color.setFill()
                UIRectFill(bounds)
                let words = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: UIColor.white])
                let size = words.size()
                words.draw(at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
            }
        }

        private static func circle(_ draw: (CGRect) -> Void) -> UIImage {
            let bounds = CGRect(x: 0, y: 0, width: side, height: side)
            return UIGraphicsImageRenderer(bounds: bounds).image { _ in
                UIBezierPath(ovalIn: bounds).addClip()
                draw(bounds)
            }.withRenderingMode(.alwaysOriginal)
        }
    }

    /// Behind the list: the spinner before the first options, or why there are none.
    final class Placeholder: UIView {
        let spinner = UIActivityIndicatorView(style: .medium)
        let label = UILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .secondaryLabel
            label.textAlignment = .center
            label.numberOfLines = 0
            for view in [spinner, label] {
                view.translatesAutoresizingMaskIntoConstraints = false
                addSubview(view)
                view.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 40).isActive = true
                view.centerXAnchor.constraint(equalTo: centerXAnchor).isActive = true
            }
            label.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -64).isActive = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        func show(loading: Bool, note: String?) {
            loading ? spinner.startAnimating() : spinner.stopAnimating()
            if note != nil, note != label.text { UIAccessibility.post(notification: .announcement, argument: note) }
            label.text = note
        }
    }
}
