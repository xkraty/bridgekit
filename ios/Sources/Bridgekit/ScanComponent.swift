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
//  only codes inside it are read (the scanner's regionOfInterest).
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
        let viewfinder = Scan.Viewfinder(wide: Scan.isLinearOnly(request.formats))
        viewfinder.onLayout = { [weak scanner] frame in scanner?.regionOfInterest = frame }
        viewfinder.frame = scanner.overlayContainerView.bounds
        viewfinder.autoresizingMask = [ .flexibleWidth, .flexibleHeight ]
        scanner.overlayContainerView.addSubview(viewfinder)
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

        init(formats: [String]) { self.formats = formats }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            formats = try container.decodeIfPresent([String].self, forKey: .formats) ?? []
        }

        private enum CodingKeys: String, CodingKey { case formats }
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
    /// the middle, a square for 2D codes or a wide band for barcodes.
    nonisolated static func viewfinderFrame(in bounds: CGRect, wide: Bool) -> CGRect {
        let width = min(bounds.width - 64, wide ? 340 : 260).rounded()
        let height = (wide ? min(width * 0.5, 170) : width).rounded()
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
        var onLayout: ((CGRect) -> Void)?
        private let dim = CAShapeLayer()
        private let marks = CAShapeLayer()
        private var laidOut: CGRect = .null

        init(wide: Bool) {
            self.wide = wide
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            dim.fillRule = .evenOdd
            dim.fillColor = UIColor.black.withAlphaComponent(0.45).cgColor
            marks.strokeColor = UIColor.white.cgColor
            marks.fillColor = nil
            marks.lineWidth = 4
            marks.lineCap = .round
            marks.lineJoin = .round
            layer.addSublayer(dim)
            layer.addSublayer(marks)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func layoutSubviews() {
            super.layoutSubviews()
            let frame = Scan.viewfinderFrame(in: bounds, wide: wide)
            guard frame != laidOut else { return }
            laidOut = frame

            let radius: CGFloat = 18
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
