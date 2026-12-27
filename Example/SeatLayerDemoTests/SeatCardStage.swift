import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// The event under a seat card: row D of the stalls, with seat 3 pressed.
struct SeatCardEvent: Sendable {
    /// What the pressed seat has over a plain one.
    var seat: [String: JSONValue] = [:]
    /// "map", or "venue3d" for the hall in 3D.
    var view = "map"
    /// The seat the buyer looks from in 3D.
    var target: String?
    var features: JSONValue = ["seatView": true, "venue3d": true]
    /// How many free seats there can be together; nil for a page that does not
    /// say.
    var most: Int?
    /// The whole suite the seat stands for.
    var suite: JSONValue?
    /// Where the page draws the seat.
    var point = CGPoint(x: 180, y: 330)

    static let types: JSONValue = .array([
        ["id": "adult", "name": "Adult", "price": 60],
        ["id": "child", "name": "Child under 14", "price": 30, "buyerMessage": "With an adult"],
        ["id": "senior", "name": "Senior", "price": 45],
    ])

    static let notes: [String: JSONValue] = [
        "accessibility": .array(["step-free"]),
        "aisle": true,
        "commercial": [
            "restrictedView": true,
            "note": "A handrail crosses the lower third of the view.",
        ],
        "entrance": "Gate B",
    ]

    static let photograph: [String: JSONValue] = [
        "seatViewThumb": ["reference": "/pub/events/golden-event/assets/seat.png", "kind": "real"],
        "sightlineMetres": 24,
    ]

    static let passport: [String: JSONValue] = [
        "seatViewConfidence": [
            "headline": "Modelled from the venue plan",
            "modeledTarget": "Row D, eye height 1.2 m",
        ],
    ]

    private func fields(_ number: Int) -> [String: JSONValue] {
        let plain: [String: JSONValue] = [
            "label": .string("D-\(number)"),
            "objectId": "row-d",
            "objectType": "seat",
            "sectionLabel": "Stalls D",
            "rowLabel": "D",
            "seatNumber": .string("\(number)"),
            "categoryKey": "standard",
            "currency": "EUR",
            "price": 60,
        ]
        // The seats beside it are of the same kind: they have its ticket types,
        // and nothing else of its own.
        return plain.merging(number == 3 ? seat : seat.filter { $0.key == "tiers" }) { $1 }
    }

    /// The event with `seats` chosen, the pressed one first.
    func snapshot(revision: Int, seats: [Int], together: Bool = false) -> JSONValue {
        let chosen: [JSONValue] = seats.map { number in
            var seat = fields(number)
            seat["id"] = .string("s\(number)")
            seat["screenPoint"] = [
                "x": .double(point.x + Double(40 * (number - 3))), "y": .double(point.y),
            ]
            return .object(seat)
        }
        let lines: [JSONValue] = seats.map { number in
            var line = fields(number)
            line["seatId"] = .string("s\(number)")
            line["unitPrice"] = line["price"]
            line["quantity"] = 1
            return .object(line)
        }
        var selection: [String: JSONValue] = ["seats": .array(chosen), "maxSelection": 10]
        if together, let most, let pressed = seats.first {
            selection["together"] = [
                "seatId": .string("s\(pressed)"),
                "seatIds": .array(seats.sorted().map { .string("s\($0)") }),
                "most": .int(most),
            ]
        }
        return [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "card-session",
            "revision": .int(revision),
            "event": [
                "key": "golden-event",
                "name": "Night at the Grand",
                "venue": "Grand Theatre",
                "startsAtLabel": "Fri 1 Jan, 19:30",
                "currency": "EUR",
                "mode": "live",
            ],
            "features": features,
            "map": [
                "rung": "seats",
                "buyerView": .string(view),
                "view3dTargetSeatId": target.map(JSONValue.string) ?? .null,
                "accessNeeds": .array([]),
                "accessibilityFilter": .array([]),
            ],
            "catalog": ["categories": .array([
                ["key": "standard", "label": "Standard", "color": "#2F9E44", "price": 60, "available": 90],
            ])],
            "selection": .object(selection),
            "suites": .array(suite.map { [$0] } ?? []),
            "cart": [
                "currency": "EUR",
                "quantity": .int(seats.count),
                "total": .int(60 * seats.count),
                "items": .array(lines),
            ],
            "hold": ["active": false],
        ]
    }
}

/// A page that draws the view from a seat, and seats a buyer beside seat 3: 4,
/// 5 and then 2.
actor SeatCardPage: SeatLayerPickerCommandTransport {
    struct Call: Sendable, Equatable {
        let name: String
        let payload: JSONValue?
    }

    private(set) var calls: [Call] = []
    private let event: SeatCardEvent
    private let still: JSONValue
    private var revision = 1

    init(_ event: SeatCardEvent, still: JSONValue = .null) {
        self.event = event
        self.still = still
    }

    func payloads(of name: String) -> [JSONValue] {
        calls.filter { $0.name == name }.map { $0.payload ?? .null }
    }

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        calls.append(Call(name: name, payload: payload))
        switch name {
        case "picker.seatStill":
            return ["image": still]
        case "picker.setSelectionFocus":
            guard let most = event.most, payload?["seatId"]?.stringValue == "s3",
                  let count = payload?["count"]?.intValue else { return [:] }
            let seats = Array([3, 4, 5, 2].prefix(min(max(1, count), most)))
            return answer(seats, together: true)
        case "picker.deselectObjects", "picker.removeCartLine":
            return answer([], together: false)
        default:
            return [:]
        }
    }

    private func answer(_ seats: [Int], together: Bool) -> JSONValue {
        revision += 1
        return [
            "revision": .int(revision),
            "snapshot": event.snapshot(revision: revision, seats: seats, together: together),
        ]
    }
}

/// The seat card on a screen, over a page that answers it: for the tests that
/// press it, measure it and look at its pixels.
@available(iOS 16.0, *)
@MainActor
final class SeatCardStage {
    /// What the card stands in.
    enum Place {
        /// In the middle of a white screen, as in a layout of the app's own.
        case alone(maxHeight: Double? = nil)
        /// At the foot of a white map, in the layer that a layout of the app's
        /// own can use.
        case layer
        /// In the ready-made picker.
        case picker(SeatLayerPickerLayoutMode)
    }

    let page: SeatCardPage
    let controller: SeatLayerPickerController
    let presentation: SeatLayerPickerPresentationModel
    let options: SeatLayerPickerOptions
    private let loader: SeatLayerBuyerAssetLoader
    private let locale: String
    /// What the ready-made picker has in the place of the page's map.
    var map = AnyView(Color.white)
    private(set) var actions: [SeatLayerPickerConfirmationAction] = []
    private var windows: [UIWindow] = []

    init(
        _ event: SeatCardEvent = SeatCardEvent(),
        still: Data? = nil,
        photograph: Data? = nil,
        capabilities: [String] = [],
        locale: String = "en",
        asks: Bool = true,
        options change: (inout SeatLayerPickerOptions) -> Void = { _ in }
    ) {
        var options = SeatLayerPickerOptions()
        options.confirmSelection = asks
        options.haptics = false
        change(&options)
        self.options = options
        self.locale = locale
        page = SeatCardPage(
            event,
            still: still.map { .string("data:image/png;base64," + $0.base64EncodedString()) } ?? .null
        )
        loader = SeatLayerBuyerAssetLoader(
            eventKey: "golden-event",
            token: BuyerAccessToken(token: "golden"),
            fetch: { _, _ in
                guard let photograph else { throw SeatLayerAssetUnavailable() }
                return photograph
            }
        )
        let offered = [
            "native-chrome-contract-v1",
            "seat-view-v1",
            "venue-3d-v1",
            seatLayerSeatViewThumbnailCapability,
            seatLayerScreenPointCapability,
        ] + (still == nil ? [] : ["seat-still-3d-v1", "seat-still-map-v1"])
            + (event.most == nil ? [] : ["seats-together-v1"]) + capabilities
        controller = SeatLayerPickerController(
            transport: page,
            bundleInfo: BundleInfo([
                "bundle": "golden",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(offered.map(JSONValue.string)),
                "commands": .array([
                    "picker.deselectObjects",
                    "picker.frameSeat",
                    "picker.openSeatView",
                    "picker.removeCartLine",
                    "picker.seatStill",
                    "picker.setBuyerView",
                    "picker.setSeatTier",
                    "picker.setSelectionFocus",
                    "picker.zoomIn",
                    "picker.zoomOut",
                    "picker.zoomToFit",
                ].map(JSONValue.string)),
                "events": .array(["picker.snapshot"]),
            ]),
            revisionWaitNanoseconds: 1_000_000
        )
        controller.markReady(
            ReadyInfo([
                "protocol": 2,
                "mode": "live",
                "transport": "ios",
                "chart": ["event": "golden-event"],
            ]),
            payload: nil
        )
        controller.mapFramed = true
        presentation = SeatLayerPickerPresentationModel(controller: controller, options: options)
        controller.accept(snapshot: event.snapshot(revision: 1, seats: [3]))
    }

    /// Asks about giving back the seat that is in the cart already.
    func askToRemove() throws {
        presentation.askAboutRemoving(try XCTUnwrap(controller.snapshot?.selection.first))
    }

    /// Has the view from the seat fetched, or drawn, before the first picture
    /// is taken of the card.
    func warm() async {
        guard let seat = presentation.pendingSeat,
              let source = controller.seatViewSource(
                  for: seat, options: options, loader: loader, missed: []
              ) else { return }
        await presentation.seatViewPicture.load(source, controller: controller, loader: loader)
    }

    // MARK: - On the screen

    /// The card, or the picker, as a view.
    func view(_ place: Place = .alone()) -> AnyView {
        var style = SeatLayerPickerStyleEnvironment()
        style.options = options
        style.strings = SeatLayerPickerStrings(localeIdentifier: locale)
        let content: AnyView
        switch place {
        case .alone(let maxHeight):
            content = AnyView(SeatLayerPickerSeatConfirmation(maxHeight: maxHeight) { [weak self] action, _ in
                self?.actions.append(action)
            })
        case .layer:
            content = AnyView(SeatLayerPickerSeatCardLayer { [weak self] action, _ in
                self?.actions.append(action)
            })
        case .picker(let mode):
            var options = options
            options.layout = mode
            content = AnyView(SeatLayerPicker(
                configuration: SeatLayerConfiguration(event: "golden-event"),
                controller: controller,
                presentation: presentation,
                options: options,
                strings: style.strings,
                builders: SeatLayerPickerBuilders(map: { [map] _ in map }),
                onCheckout: { _ in },
                onClose: {}
            ))
        }
        return AnyView(
            content
                .environmentObject(controller)
                .environmentObject(presentation)
                .environment(\.seatLayerPickerStyle, style)
                .environment(\.seatLayerBuyerAssetLoader, loader)
        )
    }

    /// Puts it in a window that stays up until `close`.
    @discardableResult
    func show(
        _ place: Place = .alone(),
        size: CGSize = GoldenCanvas.size,
        text: DynamicTypeSize = .large,
        rightToLeft: Bool = false,
        moving: Bool = false
    ) async throws -> UIWindow {
        SeatLayerPickerMotion.capturing = !moving
        ScreenReader.wake()
        let root = ZStack {
            Color.white
            view(place)
        }
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, text)
        .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
        .transaction { if !moving { $0.disablesAnimations = true } }
        let hosting = UIHostingController(rootView: root)
        hosting.view.frame = CGRect(origin: .zero, size: size)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: size)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: size))
        }
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = hosting
        window.isHidden = false
        window.layoutIfNeeded()
        windows.append(window)
        try await settle()
        return window
    }

    func close() {
        for window in windows {
            window.isHidden = true
            window.rootViewController = nil
        }
        windows = []
    }

    /// Lets the page answer, and the screen follow.
    func settle(turns: Int = 6) async throws {
        for _ in 0..<turns {
            try await Task.sleep(nanoseconds: 50_000_000)
            turnRunLoop()
        }
    }

    /// One short run-loop turn, so SwiftUI lays out what the last change
    /// asked for. Not callable from an async context under Swift 6.
    private func turnRunLoop() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }

    /// The foot of the screen, picture by picture.
    func film(_ name: String, pictures: Int = 40, _ start: () -> Void) throws {
        let window = try XCTUnwrap(windows.last)
        let crop = CGRect(x: 0, y: window.bounds.height - 420, width: window.bounds.width, height: 420)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        func shot() -> UIImage {
            UIGraphicsImageRenderer(size: crop.size, format: format).image { _ in
                window.drawHierarchy(
                    in: CGRect(x: 0, y: -crop.minY, width: window.bounds.width, height: window.bounds.height),
                    afterScreenUpdates: false
                )
            }
        }
        var shots = [shot()]
        var times = [0]
        start()
        let began = Date()
        for _ in 1..<pictures {
            RunLoop.current.run(until: Date().addingTimeInterval(0.012))
            shots.append(shot())
            times.append(Int(Date().timeIntervalSince(began) * 1_000))
        }
        print("FILM \(name) \(times)")
        let size = CGSize(width: 398 * 8, height: 428 * ((pictures + 7) / 8))
        let sheet = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.gray.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, shot) in shots.enumerated() {
                shot.draw(at: CGPoint(x: 398 * (index % 8), y: 428 * (index / 8)))
            }
        }
        try sheet.pngData()?.write(to: GoldenStore.url(for: "film-\(name)"))
    }

    // MARK: - What is on it

    /// Everything a screen reader can stop at, from the first to the last.
    var elements: [ScreenReader.Element] {
        guard let window = windows.last else { return [] }
        return ScreenReader.elements(in: window)
    }

    func element(_ identifier: String) -> ScreenReader.Element? {
        elements.first { $0.identifier == identifier }
    }

    /// Presses the button `identifier`, as a screen reader does.
    func press(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        let button = try XCTUnwrap(
            element(identifier),
            "\(identifier) is not among \(elements.map { $0.identifier ?? $0.label })",
            file: file,
            line: line
        )
        XCTAssertTrue(button.press(), "\(identifier) takes no press", file: file, line: line)
        try await settle()
    }

    // MARK: - Its pixels

    /// The window's pixels, one point each, four bytes a pixel.
    static func pixels(_ window: UIWindow) throws -> [UInt8] {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let drawing = try XCTUnwrap(image.cgImage)
        let (width, height) = (Int(window.bounds.width), Int(window.bounds.height))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(drawing, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bytes
    }

    /// The box around everything red in the window, or nil where nothing is.
    static func redFrame(_ window: UIWindow) throws -> CGRect? {
        let bytes = try pixels(window)
        return frame(width: Int(window.bounds.width), count: bytes.count) { index in
            bytes[index] > 200 && bytes[index + 1] < 90 && bytes[index + 2] < 90
        }
    }

    /// The box around everything that is not in the window as it was `before`.
    static func changedFrame(_ window: UIWindow, since before: [UInt8]) throws -> CGRect? {
        let bytes = try pixels(window)
        guard bytes.count == before.count else { return window.bounds }
        return frame(width: Int(window.bounds.width), count: bytes.count) { index in
            (index..<index + 3).contains {
                abs(Int(bytes[$0]) - Int(before[$0])) > GoldenCanvas.channelTolerance
            }
        }
    }

    /// The box around the pixels that `counts` says yes to, each by its first
    /// byte.
    private static func frame(width: Int, count: Int, where counts: (Int) -> Bool) -> CGRect? {
        var columns: ClosedRange<Int>?
        var rows: ClosedRange<Int>?
        for index in stride(from: 0, to: count, by: 4) where counts(index) {
            let (x, y) = ((index / 4) % width, (index / 4) / width)
            columns = min(columns?.lowerBound ?? x, x)...max(columns?.upperBound ?? x, x)
            rows = min(rows?.lowerBound ?? y, y)...max(rows?.upperBound ?? y, y)
        }
        guard let columns, let rows else { return nil }
        return CGRect(x: columns.lowerBound, y: rows.lowerBound, width: columns.count, height: rows.count)
    }

    /// A deterministic stand-in for a venue's photograph: a gradient with a
    /// horizon, so a picture shows the view's crop and what stands on it rather
    /// than a flat colour that could equally be the frame before its picture.
    static func photograph() -> Data {
        let size = CGSize(width: 640, height: 200)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [
                UIColor(red: 0.16, green: 0.20, blue: 0.34, alpha: 1).cgColor,
                UIColor(red: 0.62, green: 0.48, blue: 0.38, alpha: 1).cgColor,
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0, 1]
            ) {
                context.cgContext.drawLinearGradient(
                    gradient,
                    start: .zero,
                    end: CGPoint(x: 0, y: size.height),
                    options: []
                )
            }
            UIColor(white: 0.92, alpha: 0.9).setFill()
            context.fill(CGRect(x: 0, y: size.height * 0.55, width: size.width, height: 3))
        }
        return image.pngData() ?? Data()
    }

    /// A picture of one colour, in the shape of the page's.
    static func picture(red: CGFloat = 1, green: CGFloat = 0, blue: CGFloat = 0) -> Data {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let size = CGSize(width: 160, height: 90)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: red, green: green, blue: blue, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }.pngData() ?? Data()
    }
}

/// What a screen reader finds in a window.
@MainActor
enum ScreenReader {
    @MainActor
    struct Element {
        let label: String
        let identifier: String?
        let traits: UIAccessibilityTraits
        let frame: CGRect
        /// The names of the actions it offers beside a press.
        let actions: [String]
        private let node: NSObject

        fileprivate init(_ node: NSObject) {
            self.node = node
            label = node.accessibilityLabel ?? ""
            identifier = Self.identifier(of: node)
            traits = node.accessibilityTraits
            frame = node.accessibilityFrame
            actions = (node.accessibilityCustomActions ?? []).map(\.name)
        }

        /// SwiftUI's own elements have an identifier without saying that they
        /// conform to the protocol for it.
        private static func identifier(of node: NSObject) -> String? {
            if let named = node as? UIAccessibilityIdentification { return named.accessibilityIdentifier }
            guard node.responds(to: NSSelectorFromString("accessibilityIdentifier")) else { return nil }
            return node.value(forKey: "accessibilityIdentifier") as? String
        }

        var isEnabled: Bool { !traits.contains(.notEnabled) }

        func press() -> Bool { node.accessibilityActivate() }
    }

    private static var awake = false

    /// SwiftUI describes its views only where something could ask for them: a
    /// screen reader, or a test that drives the screen.
    static func wake() {
        guard !awake else { return }
        awake = true
        let root = ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? ""
        guard let library = dlopen(root + "/usr/lib/libAccessibility.dylib", RTLD_NOW),
              let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return }
        typealias Switch = @convention(c) (Int32) -> Void
        unsafeBitCast(symbol, to: Switch.self)(1)
    }

    /// Everything it can stop at, and the groups that have a name, in the order
    /// of the tree.
    static func elements(in window: UIWindow) -> [Element] {
        var found: [Element] = []
        walk(window, depth: 0, into: &found)
        return found
    }

    private static func walk(_ node: NSObject, depth: Int, into found: inout [Element]) {
        guard depth < 80, !node.accessibilityElementsHidden else { return }
        if node.isAccessibilityElement {
            found.append(Element(node))
            return
        }
        if !(node is UIView), !(node.accessibilityLabel ?? "").isEmpty { found.append(Element(node)) }
        if let children = node.accessibilityElements, !children.isEmpty {
            for case let child as NSObject in children { walk(child, depth: depth + 1, into: &found) }
        } else if let view = node as? UIView {
            for child in view.subviews where !child.isHidden {
                walk(child, depth: depth + 1, into: &found)
            }
        }
    }
}
