//
//  PagerPull.swift
//  Bridgekit
//
//  Pulling past the end of a pager's page to the one above or below it. The
//  page scrolls and bounces as ever; what is there shows in the gap, and
//  letting go once the ring is full goes to it. A flick that only bounces
//  never does.
//

import UIKit

extension Pager {
    @MainActor
    final class Pull: NSObject {
        /// How far past the end, in points, letting go counts.
        nonisolated static let threshold: CGFloat = 80
        nonisolated static let gap: CGFloat = 12

        /// Whether the finger that is down may pull.
        var mayPull: (() -> Bool)?
        var onRelease: ((Direction) -> Void)?

        let above = PullTab(isBelow: false)
        let below = PullTab(isBelow: true)
        private weak var scroll: UIScrollView?
        private var observation: NSKeyValueObservation?
        private var bouncedAlready = false
        private var isArmed = false
        private var hasHaptic = false
        private let impact = UIImpactFeedbackGenerator(style: .medium)

        func attach(to scroll: UIScrollView, request: Request) {
            hasHaptic = request.haptic != nil
            above.show(request.above, pull: request.pull, release: request.release)
            below.show(request.below, pull: request.pull, release: request.release)
            guard self.scroll !== scroll else { return pulled() }

            detach()
            self.scroll = scroll
            // A page that fits the screen can be pulled too.
            bouncedAlready = scroll.alwaysBounceVertical
            scroll.alwaysBounceVertical = true
            for tab in [above, below] { scroll.addSubview(tab) }
            scroll.panGestureRecognizer.addTarget(self, action: #selector(panned))
            observation = scroll.observe(\.contentOffset) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.pulled() }
            }
            pulled()
        }

        func detach() {
            observation?.invalidate()
            observation = nil
            for tab in [above, below] { tab.removeFromSuperview() }
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(panned))
            scroll?.alwaysBounceVertical = bouncedAlready
            scroll = nil
            isArmed = false
        }

        /// Back at the end, without the bounce.
        func settle() {
            guard let scroll else { return }
            let distance = distance
            guard distance != 0 else { return }
            scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: scroll.contentOffset.y - distance), animated: false)
        }

        /// How far past the end the page is: below 0 past the top.
        nonisolated static func distance(offset: CGFloat, top: CGFloat, bottom: CGFloat) -> CGFloat {
            if offset > bottom { return offset - bottom }
            return min(0, offset - top)
        }

        private var distance: CGFloat {
            guard let scroll else { return 0 }
            return Self.distance(offset: scroll.contentOffset.y, top: -scroll.adjustedContentInset.top, bottom: bottom(of: scroll))
        }

        /// The furthest the page scrolls.
        private func bottom(of scroll: UIScrollView) -> CGFloat {
            let inset = scroll.adjustedContentInset
            return max(-inset.top, scroll.contentSize.height + inset.bottom - scroll.bounds.height)
        }

        private func pulled() {
            guard let scroll else { return }
            let distance = distance
            let tab = distance > 0 ? below : above
            let pulls = distance != 0 && tab.other != nil && mayPull?() == true
            let progress = pulls ? min(abs(distance) / Self.threshold, 1) : 0

            let width = max(0, scroll.bounds.width - 32)
            let bottom = bottom(of: scroll) + scroll.bounds.height - scroll.adjustedContentInset.bottom
            below.frame = CGRect(x: 16, y: bottom + Self.gap, width: width, height: PullTab.height)
            above.frame = CGRect(x: 16, y: -Self.gap - PullTab.height,
                                 width: width, height: PullTab.height)
            // Only a finger arms it: a bounce that goes as far doesn't.
            let isReached = progress >= 1 && scroll.isTracking
            below.set(progress: tab === below ? progress : 0, isArmed: isReached)
            above.set(progress: tab === above ? progress : 0, isArmed: isReached)
            if isReached, !isArmed, hasHaptic { impact.impactOccurred() }
            isArmed = isReached
        }

        @objc private func panned(_ pan: UIPanGestureRecognizer) {
            switch pan.state {
            case .began: if hasHaptic { impact.prepare() }
            case .ended: letGo(at: distance)
            default: break
            }
        }

        func letGo(at distance: CGFloat) {
            guard abs(distance) >= Self.threshold, mayPull?() == true,
                  (distance > 0 ? below : above).other != nil else { return }
            onRelease?(distance > 0 ? .below : .above)
        }
    }

    /// What is past the end: an arrow in a ring that fills, and who or what
    /// letting go leads to.
    final class PullTab: UIView {
        static let height: CGFloat = 64

        private(set) var other: Other?
        private var progress: CGFloat = 0
        private var isArmed = false

        private let hint = UILabel()
        private let label = UILabel()
        private let detail = UILabel()
        private let arrow: UIImageView
        private let ring = CAShapeLayer()
        private let track = CAShapeLayer()
        private var hints: (pull: String?, release: String?)

        init(isBelow: Bool) {
            arrow = UIImageView(image: UIImage(systemName: isBelow ? "arrow.up" : "arrow.down",
                                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
            super.init(frame: .zero)
            alpha = 0
            isUserInteractionEnabled = false
            // VoiceOver has the page's own link.
            accessibilityElementsHidden = true
            layer.cornerRadius = 16
            layer.cornerCurve = .continuous
            maximumContentSizeCategory = .extraLarge

            hint.font = .preferredFont(forTextStyle: .caption1)
            hint.textColor = .secondaryLabel
            label.font = .preferredFont(forTextStyle: .headline)
            detail.font = .preferredFont(forTextStyle: .subheadline)
            detail.textColor = .secondaryLabel
            detail.setContentHuggingPriority(.required, for: .horizontal)
            for text in [hint, label, detail] { text.adjustsFontForContentSizeCategory = true }

            let name = UIStackView(arrangedSubviews: [label, detail])
            name.spacing = 8
            name.alignment = .firstBaseline
            let texts = UIStackView(arrangedSubviews: [hint, name])
            texts.axis = .vertical
            texts.alignment = .leading
            texts.spacing = 2
            arrow.contentMode = .center
            let row = UIStackView(arrangedSubviews: [arrow, texts])
            row.spacing = 12
            row.alignment = .center
            row.translatesAutoresizingMaskIntoConstraints = false
            addSubview(row)
            // Below required: the tab has no size until it is placed.
            let trailing = row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16)
            trailing.priority = .defaultHigh
            NSLayoutConstraint.activate([
                arrow.widthAnchor.constraint(equalToConstant: 30),
                arrow.heightAnchor.constraint(equalToConstant: 30),
                row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
                trailing,
                row.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])

            let circle = UIBezierPath(arcCenter: CGPoint(x: 15, y: 15), radius: 14, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true)
            for shape in [track, ring] {
                shape.path = circle.cgPath
                shape.fillColor = nil
                shape.lineWidth = 2
                arrow.layer.addSublayer(shape)
            }
            ring.strokeEnd = 0
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func show(_ other: Other?, pull: String?, release: String?) {
            self.other = other
            hints = (pull, release)
            label.text = other?.label
            detail.text = other?.detail
            detail.isHidden = other?.detail == nil
            update()
        }

        func set(progress: CGFloat, isArmed: Bool) {
            guard progress != self.progress || isArmed != self.isArmed else { return }
            self.progress = progress
            self.isArmed = isArmed
            update()
        }

        override func tintColorDidChange() {
            super.tintColorDidChange()
            update()
        }

        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            update()
        }

        private func update() {
            alpha = other == nil ? 0 : min(1, progress * 3)
            hint.text = isArmed ? hints.release : hints.pull
            hint.isHidden = hint.text == nil
            backgroundColor = isArmed ? tintColor.withAlphaComponent(0.15) : .secondarySystemBackground
            arrow.tintColor = isArmed ? tintColor : .secondaryLabel
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            track.strokeColor = UIColor.separator.resolvedColor(with: traitCollection).cgColor
            ring.strokeColor = tintColor.cgColor
            ring.strokeEnd = progress
            CATransaction.commit()
        }
    }
}
