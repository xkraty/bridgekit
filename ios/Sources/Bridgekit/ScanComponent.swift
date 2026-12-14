//
//  ScanComponent.swift
//  Bridgekit
//
//  The native half of "scan": a web button opens the camera, and the first
//  QR code or barcode read goes back to the page. The web half is
//  bridgekit--scan (rendered by Bridgekit::Scan); contract in
//  docs/components/scan.md.
//
//  Web → native:
//    "scan"  { formats: ["qr", "ean13", …] }  empty: every format
//  Native → web, the reply:
//    { status: "scanned" | "cancelled" | "denied" | "unavailable", value?, format? }
//
//  VisionKit's DataScannerViewController (iOS 16+, an A12 chip or later),
//  in a sheet with a Cancel button. It needs the camera, so the app's
//  Info.plist needs NSCameraUsageDescription; the system asks the first
//  time. "unavailable" on older systems and devices, "denied" when the
//  camera is off for the app.
//
//  A fixed viewfinder frame in the middle (square, or wide when only
//  barcodes are asked for) shows where to aim, the camera around it dimmed;
//  only codes inside it are read (the scanner's regionOfInterest). The page
//  can shape it (viewfinder: { aspect, width, radius, color, dim, hint }) or
//  turn it off (viewfinder: false), when codes read anywhere.
//  The code being read is outlined on its four corners as the camera finds
//  it, following it as it moves (VisionKit's own highlight is off: it is a
//  box). Once read, the outline turns solid for a moment with a success
//  haptic, so the person sees what was read, and the sheet closes.
//
//  UPC-A reads as EAN-13 with a leading 0, as it does everywhere on iOS.
//

import AVFoundation
import HotwireNative
import UIKit
import Vision
import VisionKit

public final class ScanComponent: BridgeComponent {
    override public nonisolated class var name: String { "scan" }

    /// The scanner's delegate, kept alive while the sheet is up.
    private var session: NSObject?

    private var viewController: UIViewController? {
        delegate?.destination as? UIViewController
    }

    override public func onReceive(message: Message) {
        switch message.event {
        case "scan":
            let request: Scan.Request = message.data() ?? Scan.Request(formats: [])
            Task { await scan(request, for: message) }
        default:
            logger.warning("Unknown scan event: \(message.event)")
        }
    }

    private func scan(_ request: Scan.Request, for message: Message) async {
        guard session == nil else { return }
        guard #available(iOS 16.0, *), DataScannerViewController.isSupported else {
            return answer(message, Scan.Reply(status: "unavailable"))
        }
        guard await Camera.access() else { return answer(message, Scan.Reply(status: "denied")) }
        guard DataScannerViewController.isAvailable, let presenter = viewController.map(Confirm.topmost) else {
            return answer(message, Scan.Reply(status: "unavailable"))
        }

        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: Scan.symbologies(for: request.formats))],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: false
        )
        let session = Scan.Session { [weak self] reply in
            self?.session = nil
            self?.answer(message, reply)
        }
        scanner.delegate = session
        if let options = request.viewfinder {
            let viewfinder = Scan.Viewfinder(options: options, wide: Scan.isLinearOnly(request.formats))
            viewfinder.onLayout = { [weak scanner] frame in scanner?.regionOfInterest = frame }
            viewfinder.frame = scanner.overlayContainerView.bounds
            viewfinder.autoresizingMask = [ .flexibleWidth, .flexibleHeight ]
            scanner.overlayContainerView.addSubview(viewfinder)
        }
        session.outline.attach(to: scanner.overlayContainerView)
        self.session = session

        let sheet = UINavigationController(rootViewController: scanner)
        sheet.presentationController?.delegate = session
        scanner.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .cancel,
            primaryAction: UIAction { [weak session, weak sheet] _ in
                sheet?.dismiss(animated: true)
                session?.finish(Scan.Reply(status: "cancelled"))
            }
        )
        presenter.present(sheet, animated: true) {
            do {
                try scanner.startScanning()
            } catch {
                logger.warning("scan: the camera didn't start: \(error.localizedDescription)")
                sheet.dismiss(animated: true)
                session.finish(Scan.Reply(status: "unavailable"))
            }
        }
    }

    private func answer(_ message: Message, _ answer: Scan.Reply) {
        reply(with: message.replacing(data: answer))
    }
}

/// The camera permission, shared by scan and document-scan.
@MainActor
enum Camera {
    /// Whether the app may use the camera, asking the first time.
    static func access() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }
}

/// The VisionKit pieces, apart from the component so they can be tested alone.
@MainActor
enum Scan {
    struct Request: Decodable {
        let formats: [String]
        /// The frame to aim with; nil for none (viewfinder: false).
        let viewfinder: ViewfinderOptions?

        init(formats: [String], viewfinder: ViewfinderOptions? = ViewfinderOptions()) {
            self.formats = formats
            self.viewfinder = viewfinder
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            formats = try container.decodeIfPresent([String].self, forKey: .formats) ?? []
            if (try? container.decode(Bool.self, forKey: .viewfinder)) == false {
                viewfinder = nil
            } else {
                viewfinder = (try? container.decodeIfPresent(ViewfinderOptions.self, forKey: .viewfinder)) ?? ViewfinderOptions()
            }
        }

        private enum CodingKeys: String, CodingKey { case formats, viewfinder }
    }

    /// The page's say over the viewfinder; nil fields are bridgekit's own.
    struct ViewfinderOptions: Decodable, Equatable {
        var aspect: Double?
        var width: Double?
        var radius: Double?
        var color: String?
        var dim: Double?
        var hint: String?

        init(aspect: Double? = nil, width: Double? = nil, radius: Double? = nil, color: String? = nil,
             dim: Double? = nil, hint: String? = nil) {
            (self.aspect, self.width, self.radius, self.color, self.dim, self.hint) = (aspect, width, radius, color, dim, hint)
        }

        /// The corner marks' colour: #rgb or #rrggbb, else white.
        var strokeColor: UIColor {
            guard var hex = color?.dropFirst().description, color?.first == "#" else { return .white }
            if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
            guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return .white }
            return UIColor(red: CGFloat(value >> 16 & 0xff) / 255, green: CGFloat(value >> 8 & 0xff) / 255,
                           blue: CGFloat(value & 0xff) / 255, alpha: 1)
        }

        var cornerRadius: CGFloat { CGFloat(min(max(radius ?? 18, 0), 40)) }
        var dimAlpha: CGFloat { CGFloat(min(max(dim ?? 0.45, 0), 1)) }
    }

    struct Reply: Encodable, Equatable {
        var status: String
        var value: String?
        var format: String?
    }

    /// Each format's Vision symbologies: the first is the one it is named for.
    static let formats: [(name: String, symbologies: [VNBarcodeSymbology])] = [
        ("qr", [.qr, .microQR]),
        ("aztec", [.aztec]),
        ("datamatrix", [.dataMatrix]),
        ("pdf417", [.pdf417, .microPDF417]),
        ("ean13", [.ean13]),
        ("ean8", [.ean8]),
        ("upce", [.upce]),
        ("code128", [.code128]),
        ("code39", [.code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum]),
        ("code93", [.code93, .code93i]),
        ("codabar", [.codabar]),
        ("itf", [.itf14, .i2of5, .i2of5Checksum])
    ]

    /// Formats read along one line, for which the viewfinder is wide.
    static let linear: Set<String> = [ "ean13", "ean8", "upce", "code128", "code39", "code93", "codabar", "itf" ]

    /// Whether every format asked for is a one-line barcode (none asked: no).
    static func isLinearOnly(_ names: [String]) -> Bool {
        !names.isEmpty && names.allSatisfy(linear.contains)
    }

    /// The viewfinder's frame in a view of this size: centred a little above
    /// the middle, a square for 2D codes or a wide band for barcodes, unless
    /// the page gave an aspect (width / height) or a width.
    nonisolated static func viewfinderFrame(in bounds: CGRect, wide: Bool,
                                            aspect: Double? = nil, preferredWidth: Double? = nil) -> CGRect {
        let ratio = CGFloat(min(max(aspect ?? (wide ? 2 : 1), 0.2), 5))
        let wanted = preferredWidth.map { CGFloat(min(max($0, 80), 400)) } ?? (ratio > 1.2 ? 340 : 260)
        // As wide as asked, inside the screen's sides, and not so tall it
        // runs off the screen either.
        let width = min(bounds.width - 64, wanted, bounds.height * 0.6 * ratio).rounded()
        let height = (width / ratio).rounded()
        return CGRect(x: (bounds.midX - width / 2).rounded(), y: (bounds.midY - height / 2 - bounds.height * 0.05).rounded(),
                      width: width, height: height)
    }

    /// What to read for the formats asked for; every one for none.
    static func symbologies(for names: [String]) -> [VNBarcodeSymbology] {
        let wanted = formats.filter { names.isEmpty || names.contains($0.name) }
        return wanted.flatMap(\.symbologies)
    }

    /// The format's name in the messages, nil for one bridgekit doesn't name.
    static func format(of symbology: VNBarcodeSymbology) -> String? {
        formats.first { $0.symbologies.contains(symbology) }?.name
    }

    /// How long (ns) the outline stays on a read code before the sheet closes.
    static let hold: UInt64 = 450_000_000

    /// The sheet's delegate: the first barcode with text ends it.
    @MainActor
    final class Session: NSObject, UIAdaptivePresentationControllerDelegate {
        private var onFinish: ((Reply) -> Void)?
        /// Set once a code is read: the outline holds on it, nothing else is read.
        var read = false
        let outline = Outline()

        init(onFinish: @escaping (Reply) -> Void) {
            self.onFinish = onFinish
        }

        /// Answers once; whatever arrives after the first answer is dropped.
        func finish(_ reply: Reply) {
            guard let onFinish else { return }
            self.onFinish = nil
            onFinish(reply)
        }

        // Swiped down.
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            finish(Reply(status: "cancelled"))
        }
    }

    /// The fixed frame to aim with: the camera dimmed around it, white
    /// corner marks on it. Touches go through to the scanner.
    @MainActor
    final class Viewfinder: UIView {
        let wide: Bool
        let options: ViewfinderOptions
        var onLayout: ((CGRect) -> Void)?
        private let dim = CAShapeLayer()
        private let marks = CAShapeLayer()
        let hint = UILabel()
        private var laidOut: CGRect = .null

        init(options: ViewfinderOptions = ViewfinderOptions(), wide: Bool) {
            self.wide = wide
            self.options = options
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            dim.fillRule = .evenOdd
            dim.fillColor = UIColor.black.withAlphaComponent(options.dimAlpha).cgColor
            marks.strokeColor = options.strokeColor.cgColor
            marks.fillColor = nil
            marks.lineWidth = 4
            marks.lineCap = .round
            marks.lineJoin = .round
            layer.addSublayer(dim)
            layer.addSublayer(marks)

            hint.text = options.hint
            hint.isHidden = (options.hint ?? "").isEmpty
            hint.font = .preferredFont(forTextStyle: .headline)
            hint.adjustsFontForContentSizeCategory = true
            hint.textColor = .white
            hint.textAlignment = .center
            hint.numberOfLines = 2
            hint.layer.shadowColor = UIColor.black.cgColor
            hint.layer.shadowOpacity = 0.5
            hint.layer.shadowRadius = 3
            hint.layer.shadowOffset = .zero
            addSubview(hint)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func layoutSubviews() {
            super.layoutSubviews()
            let frame = Scan.viewfinderFrame(in: bounds, wide: wide, aspect: options.aspect, preferredWidth: options.width)
            guard frame != laidOut else { return }
            laidOut = frame

            let radius = min(options.cornerRadius, min(frame.width, frame.height) / 2)
            let size = hint.sizeThatFits(CGSize(width: bounds.width - 64, height: .greatestFiniteMagnitude))
            hint.frame = CGRect(x: 32, y: frame.maxY + 20, width: bounds.width - 64, height: size.height)
            let hole = UIBezierPath(rect: bounds)
            hole.append(UIBezierPath(roundedRect: frame, cornerRadius: radius))
            dim.frame = bounds
            dim.path = hole.cgPath
            marks.frame = bounds
            marks.path = Viewfinder.corners(of: frame, radius: radius, length: min(frame.width, frame.height) / 5).cgPath
            onLayout?(frame)
        }

        /// The four corner marks: each a rounded corner with a short arm both ways.
        static func corners(of frame: CGRect, radius: CGFloat, length: CGFloat) -> UIBezierPath {
            let path = UIBezierPath()
            let arm = radius + length
            // Top left, top right, bottom right, bottom left: start on the
            // vertical arm, round the corner, end on the horizontal one.
            path.move(to: CGPoint(x: frame.minX, y: frame.minY + arm))
            path.addArc(withCenter: CGPoint(x: frame.minX + radius, y: frame.minY + radius), radius: radius,
                        startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
            path.addLine(to: CGPoint(x: frame.minX + arm, y: frame.minY))
            path.move(to: CGPoint(x: frame.maxX - arm, y: frame.minY))
            path.addArc(withCenter: CGPoint(x: frame.maxX - radius, y: frame.minY + radius), radius: radius,
                        startAngle: .pi * 1.5, endAngle: 0, clockwise: true)
            path.addLine(to: CGPoint(x: frame.maxX, y: frame.minY + arm))
            path.move(to: CGPoint(x: frame.maxX, y: frame.maxY - arm))
            path.addArc(withCenter: CGPoint(x: frame.maxX - radius, y: frame.maxY - radius), radius: radius,
                        startAngle: 0, endAngle: .pi * 0.5, clockwise: true)
            path.addLine(to: CGPoint(x: frame.maxX - arm, y: frame.maxY))
            path.move(to: CGPoint(x: frame.minX + arm, y: frame.maxY))
            path.addArc(withCenter: CGPoint(x: frame.minX + radius, y: frame.maxY - radius), radius: radius,
                        startAngle: .pi * 0.5, endAngle: .pi, clockwise: true)
            path.addLine(to: CGPoint(x: frame.minX, y: frame.maxY - arm))
            return path
        }
    }

    /// The outline on the code being read: a rounded quadrilateral through
    /// its four corners, in the scanner's overlay.
    @MainActor
    final class Outline {
        let layer = CAShapeLayer()

        init() {
            layer.strokeColor = UIColor.systemYellow.cgColor
            layer.fillColor = UIColor.systemYellow.withAlphaComponent(0.18).cgColor
            layer.lineWidth = 3
            layer.lineJoin = .round
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.35
            layer.shadowRadius = 3
            layer.shadowOffset = .zero
            layer.opacity = 0
        }

        func attach(to view: UIView) {
            // The path is in the view's points; the layer doesn't clip, so
            // its own frame needn't follow the view's.
            layer.frame = view.bounds
            view.layer.addSublayer(layer)
        }

        /// Moves to these corners (top left, top right, bottom right, bottom
        /// left), animating from where it was; solid once the code is read.
        func show(_ corners: [CGPoint], read: Bool = false) {
            let path = Outline.path(through: corners)
            if UIAccessibility.isReduceMotionEnabled || layer.opacity == 0 {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.path = path
                CATransaction.commit()
            } else {
                let move = CABasicAnimation(keyPath: "path")
                move.fromValue = layer.presentation()?.path ?? layer.path
                move.duration = 0.12
                layer.path = path
                layer.add(move, forKey: "path")
            }
            layer.opacity = 1
            if read {
                layer.fillColor = UIColor.systemYellow.withAlphaComponent(0.4).cgColor
                layer.lineWidth = 4
            }
        }

        func hide() {
            layer.opacity = 0
        }

        /// A closed path through the corners, its corners rounded by up to
        /// 6 points (less on a small code, so it keeps its shape).
        nonisolated static func path(through corners: [CGPoint]) -> CGPath {
            let path = CGMutablePath()
            guard corners.count == 4 else { return path }

            let shortest = zip(corners, corners.dropFirst() + [ corners[0] ])
                .map { hypot($0.x - $1.x, $0.y - $1.y) }.min() ?? 0
            let radius = min(6, shortest / 4)
            let start = CGPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2)
            path.move(to: start)
            for index in 1...4 {
                path.addArc(tangent1End: corners[index % 4], tangent2End: corners[(index + 1) % 4], radius: radius)
            }
            path.closeSubpath()
            return path
        }
    }
}

@available(iOS 16.0, *)
extension Scan.Session: DataScannerViewControllerDelegate {
    func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        read(addedItems, in: scanner)
    }

    func dataScanner(_ scanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        guard !read, let item = updatedItems.first else { return }
        outline.show(item.corners)
    }

    func dataScanner(_ scanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        if !read, allItems.isEmpty { outline.hide() }
    }

    func dataScanner(_ scanner: DataScannerViewController, didTapOn item: RecognizedItem) {
        read([item], in: scanner)
    }

    private func read(_ items: [RecognizedItem], in scanner: DataScannerViewController) {
        guard !read else { return }
        for item in items {
            guard case let .barcode(barcode) = item, let value = barcode.payloadStringValue, !value.isEmpty else { continue }
            read = true
            scanner.stopScanning()
            outline.show(item.corners, read: true)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            let reply = Scan.Reply(status: "scanned", value: value, format: Scan.format(of: barcode.observation.symbology))
            Task { [weak self, weak scanner] in
                try? await Task.sleep(nanoseconds: Scan.hold)
                scanner?.dismiss(animated: true)
                self?.finish(reply)
            }
            return
        }
    }
}

@available(iOS 16.0, *)
private extension RecognizedItem {
    /// Its corners in the scanner's view, clockwise from the top left.
    var corners: [CGPoint] {
        [ bounds.topLeft, bounds.topRight, bounds.bottomRight, bounds.bottomLeft ]
    }
}
