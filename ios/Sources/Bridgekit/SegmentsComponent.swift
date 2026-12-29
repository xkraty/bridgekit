//
//  SegmentsComponent.swift
//  Bridgekit
//
//  The native half of "segments": up to three segmented buttons as the
//  navigation bar's title view. The web half is bridgekit--segments
//  (rendered by Bridgekit::Segments); contract in docs/components/segments.md.
//
//  Web → native:
//    "connect"    { title?, items: [{ title, iosIcon?, selected }] }  (≤ 3)
//    "disconnect" put the plain title back
//  Native → web, as the reply to "connect":
//    { index }    the tapped segment; the web clicks its element, which is a
//                 link with data-turbo-action="replace": no back step
//
//  A segment with an icon shows the icon (Bridgekit.icon(named:)), with its
//  title as the VoiceOver label. Showing the same segments twice is a no-op.
//

import HotwireNative
import UIKit

public final class SegmentsComponent: BridgeComponent {
    override public nonisolated class var name: String { "segments" }

    private var shown: Picker?
    private weak var control: UISegmentedControl?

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
            logger.warning("Unknown segments event: \(message.event)")
        }
    }

    private func show(_ picker: Picker) {
        guard let navigationItem = viewController?.navigationItem else { return }
        if picker == shown, let control, navigationItem.titleView === control { return }

        let control = Segments.control(for: picker.items, label: picker.title) { [weak self] index in
            self?.reply(to: "connect", with: Selection(index: index))
        }
        navigationItem.titleView = control
        self.control = control
        shown = picker
    }

    private func remove() {
        if let control, viewController?.navigationItem.titleView === control {
            viewController?.navigationItem.titleView = nil
        }
        control = nil
        shown = nil
    }
}

@MainActor
enum Segments {
    static let limit = 3

    static func control(for items: [Picker.Item], label: String?, limit: Int = limit, onSelect: @escaping (Int) -> Void) -> UISegmentedControl {
        if items.count > limit {
            logger.warning("segments takes up to \(limit) items, got \(items.count); showing the first \(limit)")
        }

        let control = UISegmentedControl()
        for (index, item) in items.prefix(limit).enumerated() {
            let image = Bridgekit.icon(named: item.iosIcon)
            image?.accessibilityLabel = item.title
            let action = UIAction(title: image == nil ? item.title : "", image: image) { _ in onSelect(index) }
            control.insertSegment(action: action, at: index, animated: false)
        }
        control.selectedSegmentIndex = selectedIndex(in: items, limit: limit)
        control.accessibilityLabel = label
        control.sizeToFit()
        return control
    }

    static func selectedIndex(in items: [Picker.Item], limit: Int = limit) -> Int {
        items.prefix(limit).firstIndex(where: \.selected) ?? UISegmentedControl.noSegment
    }
}
