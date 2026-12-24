import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// The view from the seat at the top of its card in 3D, as it is laid out: read
/// from a window, with a red picture in the place of the page's.
@available(iOS 16.0, *)
@MainActor
final class SeatCardViewOn3DTests: XCTestCase {
    /// 16:9 of the card's width, and at most 22 per cent of the screen's height.
    func testThePictureTakesTheCardsWholeWidth() async throws {
        let (window, page, _) = host(draws: true)
        defer { window.isHidden = true }
        try await settle()
        let picture = try XCTUnwrap(try redFrame(window))
        let width = SeatLayerPickerSizeTokens.confirmCardImmersiveMaxWidth
        XCTAssertEqual(Double(picture.width), width, accuracy: 3)
        XCTAssertEqual(
            Double(picture.height),
            min(width * 9 / 16, Double(UIScreen.main.bounds.height) * 0.22),
            accuracy: 3
        )
        let asked = await page.stills
        XCTAssertEqual(asked, 1)
    }

    func testThePictureIsLowBesideTicketTypes() async throws {
        let (window, _, _) = host(draws: true, tiers: [
            ["id": "adult", "name": "Adult", "price": 45],
            ["id": "child", "name": "Child", "price": 20],
        ])
        defer { window.isHidden = true }
        try await settle()
        let picture = try XCTUnwrap(try redFrame(window))
        XCTAssertEqual(Double(picture.height), 84, accuracy: 3)
        XCTAssertEqual(
            Double(picture.width), SeatLayerPickerSizeTokens.confirmCardImmersiveMaxWidth, accuracy: 3
        )
    }

    /// The buyer who looks from the seat has the view itself. Back over the
    /// venue the picture is there again, and the page is not asked again.
    func testThePictureLeavesAtTheSeatAndComesBack() async throws {
        let (window, page, controller) = host(draws: true)
        defer { window.isHidden = true }
        try await settle()
        controller.accept(snapshot: snapshot(revision: 2, target: "seat-1"))
        try await settle()
        XCTAssertNil(try redFrame(window))
        controller.accept(snapshot: snapshot(revision: 3))
        try await settle()
        XCTAssertNotNil(try redFrame(window))
        let asked = await page.stills
        XCTAssertEqual(asked, 1)
    }

    /// No picture, no frame: the card is the one an earlier page has.
    func testAViewThatCanNotBeDrawnLeavesTheCardAsItWas() async throws {
        let (earlier, _, _) = host(draws: true, names: false)
        let (window, page, _) = host(draws: false)
        defer {
            earlier.isHidden = true
            window.isHidden = true
        }
        try await settle()
        XCTAssertNil(try redFrame(earlier))
        let asked = await page.stills
        XCTAssertEqual(asked, 1)
        let (was, now) = (try pixels(earlier), try pixels(window))
        XCTAssertEqual(was.count, now.count)
        let differing = zip(was, now).filter { abs(Int($0) - Int($1)) > GoldenCanvas.channelTolerance }
        XCTAssertLessThan(Double(differing.count) / Double(max(1, was.count)), 0.002)
    }

    // MARK: - The venue's own photographs

    /// The ready-made picker asks for the photographs of its own event, and
    /// leaves a transport the app bound above it in place.
    func testTheReadyMadePickerBindsThePhotographsOfItsEvent() async throws {
        let configuration = SeatLayerConfiguration(event: "ev_demo")
        let own = SeatLayerBuyerAssetLoader(eventKey: "ev_demo", apiBase: "https://photos.example.test")
        for bound in [nil, own] {
            var found: SeatLayerBuyerAssetLoader?
            let picker = SeatLayerPicker(
                configuration: configuration,
                builders: SeatLayerPickerBuilders(
                    map: { _ in AnyView(LoaderProbe { found = $0 }) }
                ),
                onCheckout: { _ in }
            )
            let window = show(
                bound.map { AnyView(picker.environment(\.seatLayerBuyerAssetLoader, $0)) }
                    ?? AnyView(picker)
            )
            try await settle()
            XCTAssertEqual(found?.eventKey, "ev_demo")
            if let bound { XCTAssertTrue(found === bound) }
            window.isHidden = true
        }
    }

    // MARK: - Harness

    /// - Parameters:
    ///   - draws: whether the page has a picture to give.
    ///   - names: whether the page says that it can draw one.
    private func host(
        draws: Bool,
        names: Bool = true,
        tiers: [JSONValue] = []
    ) -> (UIWindow, StillPage, SeatLayerPickerController) {
        SeatLayerPickerMotion.capturing = true
        let page = StillPage(image: draws ? .string(redPicture()) : .null)
        var options = SeatLayerPickerOptions()
        options.confirmSelection = true
        options.haptics = false
        let capabilities = ["seat-view-v1", "venue-3d-v1"] + (names ? ["seat-still-3d-v1"] : [])
        let controller = SeatLayerPickerController(
            transport: page,
            bundleInfo: BundleInfo([
                "bundle": "still",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(capabilities.map(JSONValue.string)),
                "commands": ["picker.openSeatView", "picker.setBuyerView", "picker.seatStill"],
                "events": ["picker.snapshot"],
            ]),
            revisionWaitNanoseconds: 1_000_000
        )
        controller.markReady(
            ReadyInfo([
                "protocol": 2,
                "mode": "live",
                "transport": "ios",
                "chart": ["event": "ev_demo"],
            ]),
            payload: nil
        )
        let presentation = SeatLayerPickerPresentationModel(controller: controller, options: options)
        controller.accept(snapshot: snapshot(tiers: tiers))
        var style = SeatLayerPickerStyleEnvironment()
        style.options = options

        let root = ZStack {
            Color.white
            SeatLayerPickerSeatConfirmation()
        }
        .environmentObject(controller)
        .environmentObject(presentation)
        .environment(\.seatLayerPickerStyle, style)
        .environment(\.colorScheme, .light)
        .transaction { $0.disablesAnimations = true }
        return (show(root), page, controller)
    }

    private func show(_ root: some View) -> UIWindow {
        let hosting = UIHostingController(rootView: root)
        hosting.view.frame = CGRect(origin: .zero, size: GoldenCanvas.size)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: GoldenCanvas.size)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: GoldenCanvas.size))
        }
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = hosting
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    private func settle() async throws {
        for _ in 0..<6 {
            try await Task.sleep(nanoseconds: 50_000_000)
            turnRunLoop()
        }
    }

    /// One short run-loop turn, so SwiftUI lays out what the last change
    /// asked for. Not callable from an async context under Swift 6.
    private func turnRunLoop() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }

    private func redPicture() -> String {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let size = CGSize(width: 160, height: 90)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 1, green: 0, blue: 0, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        return "data:image/png;base64," + (image.pngData() ?? Data()).base64EncodedString()
    }

    /// The window's pixels, one point each, four bytes a pixel.
    private func pixels(_ window: UIWindow) throws -> [UInt8] {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let drawing = try XCTUnwrap(image.cgImage)
        let (width, height) = (Int(GoldenCanvas.size.width), Int(GoldenCanvas.size.height))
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
    private func redFrame(_ window: UIWindow) throws -> CGRect? {
        let bytes = try pixels(window)
        let width = Int(GoldenCanvas.size.width)
        var columns: ClosedRange<Int>?
        var rows: ClosedRange<Int>?
        for index in stride(from: 0, to: bytes.count, by: 4)
        where bytes[index] > 200 && bytes[index + 1] < 90 && bytes[index + 2] < 90 {
            let (x, y) = ((index / 4) % width, (index / 4) / width)
            columns = min(columns?.lowerBound ?? x, x)...max(columns?.upperBound ?? x, x)
            rows = min(rows?.lowerBound ?? y, y)...max(rows?.upperBound ?? y, y)
        }
        guard let columns, let rows else { return nil }
        return CGRect(x: columns.lowerBound, y: rows.lowerBound, width: columns.count, height: rows.count)
    }

    /// The buyer over the 3D venue, at the place of `target` when it is given.
    private func snapshot(
        revision: Int = 1,
        target: String? = nil,
        tiers: [JSONValue] = []
    ) -> JSONValue {
        var seat: [String: JSONValue] = [
            "id": "seat-1",
            "label": "A-1",
            "objectId": "row-a",
            "objectType": "seat",
            "sectionLabel": "Gallery",
            "rowLabel": "A",
            "seatNumber": "1",
            "categoryKey": "standard",
            "currency": "EUR",
            "price": 45,
        ]
        if !tiers.isEmpty { seat["tiers"] = .array(tiers) }
        return [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "still-session",
            "revision": .int(revision),
            "event": ["key": "ev_demo", "name": "Night at the Grand", "currency": "EUR", "mode": "live"],
            "features": ["seatView": true, "venue3d": true],
            "map": [
                "rung": "seats",
                "buyerView": "venue3d",
                "view3dTargetSeatId": target.map(JSONValue.string) ?? .null,
            ],
            "catalog": ["categories": [
                ["key": "standard", "label": "Standard", "color": "#4C6FFF", "price": 45, "available": 90],
            ]],
            "selection": ["seats": [.object(seat)]],
            "hold": ["active": false],
        ]
    }
}

/// A page that answers a still with one picture, and counts them.
private actor StillPage: SeatLayerPickerCommandTransport {
    private(set) var stills = 0
    private let image: JSONValue

    init(image: JSONValue) { self.image = image }

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        guard name == "picker.seatStill" else { return .object([:]) }
        stills += 1
        return ["image": image]
    }
}

/// Reads the transport a part of the picker finds around it.
private struct LoaderProbe: View {
    @Environment(\.seatLayerBuyerAssetLoader) private var loader
    let found: (SeatLayerBuyerAssetLoader) -> Void

    var body: some View {
        Color.clear.onAppear { found(loader) }
    }
}
