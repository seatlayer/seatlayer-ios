import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// The seat card names its seat to the runtime, and the glass behind it
/// follows where the runtime says that seat is.
///
/// The card used to cut its hole at `selection[].screenPoint` plus its own
/// pans. The page moves its map without building a snapshot — a re-frame after
/// a resize or new insets, a glide still under way — so that could only say
/// where the seat had been. A runtime with `seat-focus-point-v1` reports the
/// focused seat's place on every camera frame, which needs the card to focus
/// its seat in the first place.
@available(iOS 16.0, *)
@MainActor
final class SeatCardFocusPointTests: XCTestCase {
    /// Where the snapshot drew the seat, before any pan.
    private let drawnAt = CGPoint(x: 172, y: 260)
    /// Where the runtime later reports it, after the page moved the map.
    private let reportedAt = CGPoint(x: 100, y: 150)

    func testTheCardNamesItsSeatOnOpenAndClearsItWhenItGoes() async throws {
        let fixture = makeFixture(focusPoints: true)
        let window = host(fixture)
        defer { window.isHidden = true }
        try await settle()
        let opened = await fixture.transport.focusIds()
        XCTAssertEqual(opened, ["seat-1"])

        fixture.presentation.confirmPending(animateToCart: false)
        try await settle()
        let closed = await fixture.transport.focusIds()
        XCTAssertEqual(closed, ["seat-1", nil])
    }

    func testTheHoleFollowsTheReportedPoint() async throws {
        let fixture = makeFixture(focusPoints: true)
        let window = host(fixture)
        defer { window.isHidden = true }
        try await settle()
        XCTAssertTrue(try isClear(window, at: drawnAt), "before a point: the snapshot's place")

        fixture.controller.accept(focusPoint: [
            "seatId": "seat-1",
            "x": .double(reportedAt.x),
            "y": .double(reportedAt.y),
        ])
        try await settle()

        XCTAssertTrue(try isClear(window, at: reportedAt))
        XCTAssertFalse(try isClear(window, at: drawnAt))
    }

    func testARuntimeWithoutTheCapabilityKeepsTheSnapshotsPlace() async throws {
        let fixture = makeFixture(focusPoints: false)
        let window = host(fixture)
        defer { window.isHidden = true }
        try await settle()

        fixture.controller.accept(focusPoint: [
            "seatId": "seat-1",
            "x": .double(reportedAt.x),
            "y": .double(reportedAt.y),
        ])
        try await settle()

        XCTAssertTrue(try isClear(window, at: drawnAt))
        XCTAssertFalse(try isClear(window, at: reportedAt))
    }

    /// Over the 3D venue the scene is the picture: no veil and no hole, only
    /// the card. The seat is still named to the runtime.
    func testNothingIsDrawnOverTheVenueButTheCard() async throws {
        let corner = CGPoint(x: 20, y: 100)
        let map = makeFixture(focusPoints: true)
        let mapWindow = host(map)
        defer { mapWindow.isHidden = true }
        try await settle()
        XCTAssertFalse(try isClear(mapWindow, at: corner), "the veil lies over the map")

        let venue = makeFixture(focusPoints: true, buyerView: "venue3d")
        let venueWindow = host(venue)
        defer { venueWindow.isHidden = true }
        try await settle()
        XCTAssertTrue(try isClear(venueWindow, at: corner))
        XCTAssertNotNil(venue.presentation.pendingSeat)
        let named = await venue.transport.focusIds()
        XCTAssertEqual(named, ["seat-1"])
    }

    // MARK: - Harness

    private struct Fixture {
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        let style: SeatLayerPickerStyleEnvironment
        let transport: FocusRecordingTransport
    }

    /// The card layer over a white map, in a window that stays up.
    private func host(_ fixture: Fixture) -> UIWindow {
        SeatLayerPickerMotion.capturing = true
        let root = ZStack {
            Color.white
            SeatLayerPickerSeatCardLayer()
        }
        .environmentObject(fixture.controller)
        .environmentObject(fixture.presentation)
        .environment(\.seatLayerPickerStyle, fixture.style)
        .environment(\.colorScheme, .light)
        let controller = UIHostingController(rootView: root)
        controller.view.frame = CGRect(origin: .zero, size: GoldenCanvas.size)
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
        window.rootViewController = controller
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

    /// Whether the map shows through at `point`: white, not under the veil.
    private func isClear(_ window: UIWindow, at point: CGPoint) throws -> Bool {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cgImage = try XCTUnwrap(image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(
            cgImage,
            in: CGRect(
                x: -point.x,
                y: point.y - CGFloat(cgImage.height) + 1,
                width: CGFloat(cgImage.width),
                height: CGFloat(cgImage.height)
            )
        )
        return Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2]) > 3 * 230
    }

    private func makeFixture(focusPoints: Bool, buyerView: String = "map") -> Fixture {
        var options = SeatLayerPickerOptions()
        options.layout = .phone
        let transport = FocusRecordingTransport()
        var capabilities = ["native-chrome-contract-v1", seatLayerScreenPointCapability]
        if focusPoints { capabilities.append(seatLayerSeatFocusPointCapability) }
        let controller = SeatLayerPickerController(
            transport: transport,
            bundleInfo: BundleInfo([
                "bundle": "focus",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(capabilities.map(JSONValue.string)),
                "commands": .array(["picker.setSelectionFocus"]),
                "events": .array(["picker.snapshot", "picker.focusPoint"]),
            ]),
            revisionWaitNanoseconds: 1_000_000
        )
        controller.markReady(
            ReadyInfo([
                "protocol": 2,
                "mode": "live",
                "transport": "ios",
                "chart": ["event": "focus-event"],
            ]),
            payload: nil
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: options
        )
        controller.accept(snapshot: snapshot(buyerView: buyerView))
        var style = SeatLayerPickerStyleEnvironment()
        style.options = options
        return Fixture(
            controller: controller,
            presentation: presentation,
            style: style,
            transport: transport
        )
    }

    private func snapshot(buyerView: String) -> JSONValue {
        let seat: JSONValue = [
            "id": "seat-1",
            "label": "A-11",
            "objectId": "row-a",
            "objectType": "seat",
            "rowLabel": "A",
            "seatNumber": "11",
            "sectionLabel": "Stalls",
            "categoryKey": "standard",
            "currency": "EUR",
            "price": 45,
            "screenPoint": ["x": .double(drawnAt.x), "y": .double(drawnAt.y)],
        ]
        return [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "focus-session",
            "revision": 1,
            "event": ["key": "focus-event", "name": "Opening Night", "currency": "EUR", "mode": "live"],
            "map": [
                "rung": "zones",
                "buyerView": .string(buyerView),
                "accessNeeds": .array([]),
                "accessibilityFilter": .array([]),
                "hideLimitedView": false,
                "colorblindSafe": false,
            ],
            "catalog": [
                "categories": .array([
                    ["key": "standard", "label": "Standard", "color": "#4C6FFF", "price": 45, "available": 240],
                ]),
            ],
            "selection": [
                "seats": .array([seat]),
                "validity": [
                    "isValid": true,
                    "count": 1,
                    "required": 1,
                    "remaining": 0,
                    "seats": .array([seat]),
                    "violations": .array([]),
                ],
            ],
            "cart": [
                "currency": "EUR",
                "quantity": 1,
                "total": 45,
                "items": .array([
                    [
                        "lineKey": "line-1",
                        "label": "A-11",
                        "objectId": "row-a",
                        "objectType": "seat",
                        "categoryKey": "standard",
                        "unitPrice": 45,
                        "currency": "EUR",
                        "quantity": 1,
                        "seatId": "seat-1",
                    ],
                ]),
            ],
            "hold": ["active": false],
        ]
    }
}

/// Records the seats the card focuses; every command answers `{}`.
private actor FocusRecordingTransport: SeatLayerPickerCommandTransport {
    private var focused: [String?] = []

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        if name == "picker.setSelectionFocus" {
            focused.append(payload?["seatId"]?.stringValue)
        }
        return .object([:])
    }

    func focusIds() -> [String?] { focused }
}
