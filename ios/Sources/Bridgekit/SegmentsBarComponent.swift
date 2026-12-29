//
//  SegmentsBarComponent.swift
//  Bridgekit
//
//  The native half of "segments-bar": up to five segments in a bar right
//  under the navigation bar, whose title stays. The web half is
//  bridgekit--segments-bar (rendered by Bridgekit::SegmentsBar); contract in
//  docs/components/segments-bar.md.
//
//  Web → native:
//    "connect"    { title?, items: [{ title, iosIcon?, selected }] }  (≤ 5)
//    "disconnect" take the bar off
//  Native → web, as the reply to "connect":
//    { index }    the tapped segment; the web clicks its element
//
//  The bar sits on the screen's own view, and the screen's safe area grows by
//  its height, so the page starts under it and scrolls behind it. From iOS 26
//  the scroll edge effect of the navigation bar covers it too; before, it has
//  the screen's background. When only the selection changes, the control
//  stays and moves its selection.
//

import HotwireNative
import UIKit

public final class SegmentsBarComponent: BridgeComponent {
    override public nonisolated class var name: String { "segments-bar" }

    private var shown: Picker?
    private weak var bar: SegmentsBar?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "connect":
            guard let picker: Picker = message.data() else { return }
            show(picker)
        case "disconnect":
            remove()
        default:
            logger.warning("Unknown segments-bar event: \(message.event)")
        }
    }

    private func show(_ picker: Picker) {
        guard let viewController, let view = viewController.view else { return }
        if let bar, let shown, bar.superview === view, SegmentsBar.sameSegments(shown, picker) {
            bar.control.selectedSegmentIndex = Segments.selectedIndex(in: picker.items, limit: SegmentsBar.limit)
            self.shown = picker
            return
        }
        remove()

        let control = Segments.control(for: picker.items, label: picker.title, limit: SegmentsBar.limit) { [weak self] index in
            self?.reply(to: "connect", with: Selection(index: index))
        }
        let bar = SegmentsBar(control: control)
        bar.install(in: viewController, over: (viewController as? Visitable)?.visitableView.webView?.scrollView)
        self.bar = bar
        shown = picker
    }

    private func remove() {
        if let bar { bar.uninstall(from: viewController) }
        bar = nil
        shown = nil
    }
}

final class SegmentsBar: UIView {
    static let limit = 5
    static let height: CGFloat = 48
    private static let maxWidth: CGFloat = 560

    let control: UISegmentedControl

    init(control: UISegmentedControl) {
        self.control = control
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        control.translatesAutoresizingMaskIntoConstraints = false
        control.apportionsSegmentWidthsByContent = false
        addSubview(control)

        let fill = control.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor)
        fill.priority = .defaultHigh
        NSLayoutConstraint.activate([
            fill,
            control.leadingAnchor.constraint(greaterThanOrEqualTo: layoutMarginsGuide.leadingAnchor),
            control.centerXAnchor.constraint(equalTo: centerXAnchor),
            control.widthAnchor.constraint(lessThanOrEqualToConstant: Self.maxWidth),
            control.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Whether two pickers differ at most in what is selected.
    static func sameSegments(_ one: Picker, _ other: Picker) -> Bool {
        one.title == other.title
            && one.items.map(\.title) == other.items.map(\.title)
            && one.items.map(\.iosIcon) == other.items.map(\.iosIcon)
    }

    /// The screen's safe area starts under the bar, so the bar ends where it
    /// starts, wherever a collapsing title or a rotation moves it.
    func install(in viewController: UIViewController, over scrollView: UIScrollView?) {
        guard let view = viewController.view else { return }
        preservesSuperviewLayoutMargins = true
        view.addSubview(self)
        viewController.additionalSafeAreaInsets.top += Self.height
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: view.leadingAnchor),
            trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            heightAnchor.constraint(equalToConstant: Self.height)
        ])

        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let scrollView {
            let interaction = UIScrollEdgeElementContainerInteraction()
            interaction.scrollView = scrollView
            interaction.edge = .top
            addInteraction(interaction)
            return
        }
        #endif
        backgroundColor = view.backgroundColor ?? .systemBackground
    }

    func uninstall(from viewController: UIViewController?) {
        guard superview != nil else { return }
        removeFromSuperview()
        viewController?.additionalSafeAreaInsets.top -= Self.height
    }
}
