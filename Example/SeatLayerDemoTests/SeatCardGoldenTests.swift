import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// Rendered coverage of the seat card's five shapes: the plain question, the
/// one that offers a seat back, the one carrying a seat's own notes, the one
/// with a photograph of the view, and the one drawn inside the 3D venue.
///
/// The package unit suite runs on macOS, where the view files are not even
/// compiled, so these run in a simulator and compare a fixed phone canvas
/// against checked-in PNGs.
@available(iOS 16.0, *)
@MainActor
final class SeatCardGoldenTests: XCTestCase {
    func testAddCardGolden() throws {
        let fixture = makeFixture()
        XCTAssertNotNil(fixture.presentation.pendingSeat)
        try renderBothSchemes(named: "seat-card-add", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    /// The same card in the same place; only the primary answer changes.
    func testRemoveCardGolden() throws {
        let fixture = makeFixture(confirmSelection: false)
        let seat = try XCTUnwrap(fixture.controller.snapshot?.selection.first)
        fixture.presentation.askAboutRemoving(seat)
        XCTAssertNil(fixture.presentation.pendingSeat)
        XCTAssertNotNil(fixture.presentation.candidateSeat)
        try renderBothSchemes(named: "seat-card-remove", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    /// Full-bleed bands under the line that names the seat: an accommodation, restricted
    /// and obstructed each with a row of their own, premium, and the
    /// organizer's sentence hanging on the mark it explains.
    func testCardWithNotesGolden() throws {
        let fixture = makeFixture(notes: true)
        try renderBothSchemes(named: "seat-card-notes", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    /// The photograph, the two pills that open it, and the sight line in the
    /// trailing top corner. With a strip there is no 3D square in the decision
    /// row.
    func testCardWithPhotographGolden() async throws {
        let fixture = makeFixture(photograph: true)
        // Drawn once, here on the main actor, so the fetch itself is a plain
        // handover of bytes rather than a second rendering pass.
        let bytes = seatCardGoldenPhotograph()
        let loader = SeatLayerBuyerAssetLoader(
            eventKey: "golden-event",
            token: BuyerAccessToken(token: "golden"),
            fetch: { _, _ in bytes }
        )
        // Warmed before the render, so the strip is drawn from the loader's
        // cache in the first layout pass. Without this the picture arrives
        // some renders later than others and the golden is a coin toss.
        _ = await loader.load("/pub/events/golden-event/assets/seat-a11.png")
        try renderBothSchemes(named: "seat-card-photo", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
                .environment(\.seatLayerBuyerAssetLoader, loader)
        }
    }

    /// Inside the scene the venue is already the picture, so the strip gives
    /// way to one compact inspection row and the card takes its own dimensions.
    func testCardInside3DGolden() throws {
        let fixture = makeFixture(photograph: true, immersive: true)
        try renderBothSchemes(named: "seat-card-3d", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    /// The answers as the card draws them: side by side while the primary one
    /// can be read there, and one under the other where it can not.
    func testTheAnswersStackOnlyWhereTheyDoNotFit() throws {
        let height = SeatLayerPickerSizeTokens.confirmActionHeight
        let short = try renderedAnswersHeight(primary: "Add seat")
        let long = try renderedAnswersHeight(primary: String(repeating: "Add seat ", count: 5))
        XCTAssertEqual(short, height, accuracy: 2)
        XCTAssertEqual(long, 2 * height + seatLayerPickerAnswerGap, accuracy: 2)
    }

    /// The answers' height on the canvas, read from the rendered pixels down
    /// a column that crosses the primary answer.
    private func renderedAnswersHeight(primary: String) throws -> Double {
        let palette = resolveSeatLayerPickerPalette(
            style: SeatLayerPickerStyleEnvironment(),
            colorScheme: .dark,
            snapshot: nil
        )
        let view = SeatLayerPickerCardAnswers(
            closeName: "Cancel",
            onClose: {},
            look: SeatLayerPickerCardLook(
                symbol: "cube", label: "See it in 3D", name: "See it in 3D", action: {}
            ),
            extra: nil,
            primaryLabels: [primary],
            height: SeatLayerPickerSizeTokens.confirmActionHeight,
            palette: palette,
            closeStyle: nil
        ) {
            SeatLayerPickerAddSeatButton(
                label: primary,
                palette: palette,
                style: nil,
                destructive: false,
                added: false,
                invite: false,
                onInviteEnd: {},
                action: {}
            )
        }
        .frame(width: 310)
        let image = try XCTUnwrap(GoldenRenderer.image(of: view, colorScheme: .dark))
        let cgImage = try XCTUnwrap(image.cgImage)
        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        let column = width * 7 / 10
        let lit = (0..<height).filter { row in
            let at = (row * width + column) * 4
            return Int(pixels[at]) + Int(pixels[at + 1]) + Int(pixels[at + 2]) > 24
        }
        let first = try XCTUnwrap(lit.first)
        let last = try XCTUnwrap(lit.last)
        return Double(last - first + 1) / Double(image.scale)
    }

    // MARK: - Harness

    struct Fixture {
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        let style: SeatLayerPickerStyleEnvironment
    }

    private func renderBothSchemes<Content: View>(
        named name: String,
        fixture: Fixture,
        @ViewBuilder content: () -> Content
    ) throws {
        let view = content()
            .environmentObject(fixture.controller)
            .environmentObject(fixture.presentation)
            .environment(\.seatLayerPickerStyle, fixture.style)
        try assertGolden(name: name, colorScheme: .light, view)
        try assertGolden(name: name, colorScheme: .dark, view)
    }

    private func makeFixture(
        confirmSelection: Bool = true,
        notes: Bool = false,
        photograph: Bool = false,
        immersive: Bool = false
    ) -> Fixture {
        var options = SeatLayerPickerOptions()
        options.confirmSelection = confirmSelection
        options.layout = .phone

        let controller = SeatLayerPickerController(
            transport: SeatCardInertTransport(),
            bundleInfo: BundleInfo([
                "bundle": "golden",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array([
                    "native-chrome-contract-v1",
                    "seat-view-v1",
                    "venue-3d-v1",
                    seatLayerSeatViewThumbnailCapability,
                    seatLayerScreenPointCapability,
                ].map(JSONValue.string)),
                "commands": .array([
                    "picker.openSeatView",
                    "picker.setBuyerView",
                    "picker.setSelectionFocus",
                    "picker.frameSeat",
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
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: options
        )
        controller.accept(snapshot: snapshot(
            notes: notes,
            photograph: photograph,
            immersive: immersive
        ))

        var style = SeatLayerPickerStyleEnvironment()
        style.options = options
        return Fixture(controller: controller, presentation: presentation, style: style)
    }

    private func snapshot(
        notes: Bool,
        photograph: Bool,
        immersive: Bool
    ) -> JSONValue {
        var seat: [String: JSONValue] = [
            "id": "seat-1",
            "label": "A-11",
            "objectId": "row-a",
            "objectType": "seat",
            // Printed exactly as the runtime writes it, prefix and all: the
            // card never edits a label the venue authored.
            "rowLabel": "STL-A",
            "seatNumber": "11",
            "sectionLabel": "Stalls",
            "categoryKey": "standard",
            "currency": "EUR",
            "price": 45,
            "screenPoint": ["x": 172, "y": 260],
        ]
        if notes {
            seat["accessibility"] = .array(["step-free"])
            seat["commercial"] = [
                "restrictedView": true,
                "obstructedView": true,
                "premium": true,
                "note": "A handrail crosses the lower third of the view.",
            ]
        }
        if photograph {
            seat["seatViewThumb"] = [
                "reference": "/pub/events/golden-event/assets/seat-a11.png",
                "kind": "real",
            ]
            seat["sightlineMetres"] = 24
            seat["seatViewConfidence"] = [
                "headline": "Modelled from the venue plan",
                "modeledTarget": "Row A, eye height 1.2 m",
            ]
        }
        let seats: [JSONValue] = [.object(seat)]
        let items: [JSONValue] = [
            .object([
                "lineKey": "line-1",
                "label": "A-11",
                "objectId": "row-a",
                "objectType": "seat",
                "categoryKey": "standard",
                "unitPrice": 45,
                "currency": "EUR",
                "quantity": 1,
                "seatId": "seat-1",
            ]),
        ]
        return [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "golden-session",
            "revision": 1,
            "event": [
                "key": "golden-event",
                "name": "Opening Night",
                "currency": "EUR",
                "mode": "live",
            ],
            "features": ["seatView": true, "venue3d": true],
            "map": [
                "rung": .string(immersive ? "seats" : "zones"),
                "buyerView": .string(immersive ? "venue3d" : "map"),
                "accessNeeds": .array([]),
                "accessibilityFilter": .array([]),
                "hideLimitedView": false,
                "colorblindSafe": false,
            ],
            "catalog": [
                "categories": .array([
                    .object([
                        "key": "standard",
                        "label": "Standard",
                        "color": "#4C6FFF",
                        "price": 45,
                        "available": 240,
                    ]),
                ]),
            ],
            "selection": [
                "seats": .array(seats),
                "validity": [
                    "isValid": true,
                    "count": 1,
                    "required": 1,
                    "remaining": 0,
                    "seats": .array(seats),
                    "violations": .array([]),
                ],
            ],
            "cart": [
                "currency": "EUR",
                "quantity": 1,
                "total": 45,
                "items": .array(items),
            ],
            "hold": ["active": false],
        ]
    }
}

/// A deterministic stand-in for an authored seat photograph: a gradient with a
/// horizon, so a golden shows the strip's crop and its pills rather than a flat
/// colour that could equally be the loading gradient.
@MainActor
private func seatCardGoldenPhotograph() -> Data {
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

/// The goldens never mutate inventory; every command resolves to an empty
/// object so a stray call cannot hang a render.
private actor SeatCardInertTransport: SeatLayerPickerCommandTransport {
    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        .object([:])
    }
}
