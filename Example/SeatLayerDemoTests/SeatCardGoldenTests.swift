import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// Rendered coverage of the seat card's shapes: the plain question, the one that
/// offers a seat back, the one carrying a seat's own notes, the one with a
/// photograph of the view, the one drawn inside the 3D venue, several seats on
/// one card, an app's own words, and a suite that has no price.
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

    /// A quiet box for each note under the seat's name: an accommodation,
    /// restricted and obstructed each with a row of their own, premium, and the
    /// organizer's sentence hanging on the mark it explains. Where the seat is
    /// stands in a line of its own.
    func testCardWithNotesGolden() throws {
        let fixture = makeFixture(notes: true)
        try renderBothSchemes(named: "seat-card-notes", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    /// The photograph from edge to edge, with the sight line, the way out and
    /// the way to look standing on it.
    func testCardWithPhotographGolden() async throws {
        let fixture = makeFixture(photograph: true)
        // Drawn once, here on the main actor, so the fetch itself is a plain
        // handover of bytes rather than a second rendering pass.
        let bytes = SeatCardStage.photograph()
        let loader = SeatLayerBuyerAssetLoader(
            eventKey: "golden-event",
            token: BuyerAccessToken(token: "golden"),
            fetch: { _, _ in bytes }
        )
        // The card has its picture before the first layout pass. Without this
        // it arrives some renders later than others and the golden is a coin
        // toss.
        await fixture.presentation.seatViewPicture.load(
            .photograph(reference: "/pub/events/golden-event/assets/seat-a11.png"),
            controller: fixture.controller,
            loader: loader
        )
        try renderBothSchemes(named: "seat-card-photo", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
                .environment(\.seatLayerBuyerAssetLoader, loader)
        }
    }

    /// Inside the scene the card also says how the venue was modelled.
    func testCardInside3DGolden() throws {
        let fixture = makeFixture(photograph: true, immersive: true)
        try renderBothSchemes(named: "seat-card-3d", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    /// Three seats beside each other: their numbers, what one of them costs and
    /// what they cost together.
    func testCardWithSeatsTogetherGolden() async throws {
        let stage = SeatCardStage(SeatCardEvent(most: 5))
        await stage.controller.setSelectionFocus("s3", count: 3)
        XCTAssertEqual(stage.presentation.pendingSeat.map(stage.presentation.seatsAskedAbout)?.count, 3)
        try render(named: "seat-card-together", stage)
    }

    /// An app's own words in a box of their own, and no price and no category.
    func testCardWithAnAppsOwnWordsGolden() throws {
        let stage = SeatCardStage { options in
            options.seatCard.showPrice = false
            options.seatCard.showCategory = false
            options.seatCard.text = { _, _ in ["A free drink with this seat", "Show your ticket at the bar."] }
        }
        try render(named: "seat-card-own-words", stage)
    }

    /// A suite sold on request: what the page says in the place of a price, and
    /// a press that asks for it.
    func testCardOfASuiteOnRequestGolden() throws {
        let stage = SeatCardStage()
        stage.controller.suiteRequest = SeatLayerPickerSuiteRequest(
            id: "suite-4",
            name: "Suite 4",
            guests: 12,
            guestsText: "12 guests",
            kindText: "Whole suite",
            placeText: "Rows A–B, seats 1–6",
            includedText: "Private bar and parking",
            priceText: "Price on request",
            askText: "Ask for this suite",
            categoryKey: "standard",
            seatId: "s3",
            seatIds: ["s3"],
            form: SeatLayerSuiteRequestForm(title: "Ask for Suite 4", send: "Send request")
        )
        let view = SeatLayerPickerSuiteRequestLayer(topInset: 0, bottomInset: 0)
            .environmentObject(stage.controller)
            .environmentObject(stage.presentation)
            .transaction { $0.disablesAnimations = true }
        try assertGolden(name: "suite-request-card", colorScheme: .light, view, settle: 0.4)
        try assertGolden(name: "suite-request-card", colorScheme: .dark, view, settle: 0.4)
    }

    /// The card of a standing area, a sheet on the foot of the screen: what it
    /// is and costs, its ticket types, and how many.
    func testCardOfAStandingAreaGolden() throws {
        let stage = SeatCardStage(asks: false)
        stage.controller.accept(generalAdmissionCandidate: GAArea(
            id: "floor",
            label: "floor-1",
            available: 600,
            categoryKey: "standard",
            currency: "EUR",
            tiers: [
                CategoryTier(id: "adult", name: "Adult", price: 50),
                CategoryTier(id: "student", name: "Student", price: 35),
            ],
            wheelchairPlaces: 8,
            wheelchairAvailable: 6,
            displayLabel: "Dance Floor",
            displayType: "Standing",
            entrance: "Gate B"
        ))
        let prompt = try XCTUnwrap(stage.presentation.activePrompt)
        let view = SeatLayerPickerPlacesLayer(
            prompt: prompt, topInset: 0, bottomInset: 0, screenFoot: 0
        )
        .environmentObject(stage.controller)
        .environmentObject(stage.presentation)
        .transaction { $0.disablesAnimations = true }
        try assertGolden(name: "standing-card", colorScheme: .light, view, settle: 0.4)
        try assertGolden(name: "standing-card", colorScheme: .dark, view, settle: 0.4)
    }

    /// A table that takes a number of guests: their number, what all of them cost,
    /// and in the cart the two answers beside each other.
    func testCardOfATableGolden() throws {
        let fixture = makeFixture(table: true)
        fixture.presentation.letTablesBeAsked(by: .card)
        let table = try XCTUnwrap(fixture.presentation.pendingSeat)
        try renderBothSchemes(named: "table-card", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
        fixture.presentation.confirmPending(animateToCart: false)
        fixture.presentation.askAboutRemoving(table)
        fixture.presentation.stepGuests(of: table, by: 1, inCart: true)
        try renderBothSchemes(named: "table-card-in-cart", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    /// The card's buttons as they are drawn: side by side while the words of
    /// both can be read there, and one under the other where they can not.
    func testTheButtonsStackOnlyWhereTheyDoNotFit() throws {
        let height = SeatLayerPickerSizeTokens.confirmActionHeight
        let short = try renderedButtonsHeight(answer: "Add seat")
        let long = try renderedButtonsHeight(answer: "Add every seat of this row")
        XCTAssertEqual(short, height, accuracy: 2)
        XCTAssertEqual(long, 2 * height + SeatLayerPickerSizeTokens.confirmActionGap, accuracy: 2)
    }

    /// The buttons' height on the canvas, read from the rendered pixels down
    /// a column that crosses the answer.
    private func renderedButtonsHeight(answer: String) throws -> Double {
        let palette = resolveSeatLayerPickerPalette(
            style: SeatLayerPickerStyleEnvironment(),
            colorScheme: .dark,
            snapshot: nil
        )
        let view = SeatLayerPickerCardGo(
            answerLabels: [answer],
            look: SeatLayerPickerCardLook(
                symbol: "cube", label: "Look around", name: "Look around", action: {}
            ),
            width: 330,
            foot: 0,
            palette: palette,
            lookStyle: nil
        ) {
            SeatLayerPickerCardPrimary(label: answer, palette: palette, style: nil, action: {})
        }
        .frame(width: 330)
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

    private func render(named name: String, _ stage: SeatCardStage) throws {
        let view = stage.view().transaction { $0.disablesAnimations = true }
        try assertGolden(name: name, colorScheme: .light, view)
        try assertGolden(name: name, colorScheme: .dark, view)
    }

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
        immersive: Bool = false,
        table: Bool = false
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
                    "table-quantity-v1",
                ].map(JSONValue.string)),
                "commands": .array([
                    "picker.setTableQuantity",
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
            immersive: immersive,
            table: table
        ))

        var style = SeatLayerPickerStyleEnvironment()
        style.options = options
        return Fixture(controller: controller, presentation: presentation, style: style)
    }

    private func snapshot(
        notes: Bool,
        photograph: Bool,
        immersive: Bool,
        table: Bool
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
            seat["aisle"] = true
            seat["entrance"] = "Gate B"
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
        if table {
            seat["objectType"] = "table"
            seat["bookingMode"] = "variable"
            seat["rowLabel"] = "V6"
            seat["seatNumber"] = .null
            seat["minOccupancy"] = 2
            seat["maxOccupancy"] = 6
            seat["capacity"] = 6
            seat["quantity"] = 4
        }
        let seats: [JSONValue] = [.object(seat)]
        let items: [JSONValue] = [
            .object([
                "lineKey": "line-1",
                "label": "A-11",
                "objectId": "row-a",
                "objectType": table ? "table" : "seat",
                "categoryKey": "standard",
                "unitPrice": 45,
                "currency": "EUR",
                "quantity": .int(table ? 4 : 1),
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

/// The goldens never mutate inventory; every command resolves to an empty
/// object so a stray call cannot hang a render.
private actor SeatCardInertTransport: SeatLayerPickerCommandTransport {
    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        .object([:])
    }
}
