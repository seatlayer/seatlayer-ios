import SwiftUI
import XCTest
@testable import SeatLayer

/// Rendered coverage of what a page can sell and say beside single seats: a
/// section sold as one suite, and an event that lets buyers hold by turns.
@available(iOS 16.0, *)
@MainActor
final class LineAndSuiteGoldenTests: XCTestCase {
    /// One card for eight seats: the suite's name and guests in the grid, its
    /// kind and its own price in the band, and its two rows of words.
    func testSuiteCardGolden() throws {
        let fixture = makeFixture(selected: suiteSeats, confirmSelection: true)
        XCTAssertNotNil(fixture.presentation.pendingSeat)
        try renderBothSchemes(named: "suite-card", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    /// A suite is one card between its neighbours, and the row says the page's
    /// own count.
    func testSuiteInTheCartGolden() throws {
        let fixture = makeFixture(
            selected: ["A-7"] + suiteSeats + ["A-8"],
            countText: "1 suite · 8 guests, 2 tickets"
        )
        fixture.presentation.sheetDetent = .open
        try renderBothSchemes(named: "suite-cart", fixture: fixture) {
            VStack {
                Spacer()
                SeatLayerPickerCartSheet(onCheckout: { _ in })
            }
        }
    }

    /// Before the sale opens: the box above the cart row, and a countdown on
    /// the disabled button.
    func testLineBeforeOpeningGolden() throws {
        let fixture = makeFixture(line: [
            "button": ["words": "Opens in 1:59:54", "fill": .null, "joins": false],
            "note": [
                "heading": "Tickets go on sale today at 5:15 PM",
                "sentence": "Keep this page open. It opens by itself.",
            ],
            "turn": .null,
        ])
        try renderBar(named: "line-before-opening", fixture: fixture)
    }

    /// In the line: how far the buyer has come is painted under the words.
    func testLineWaitingGolden() throws {
        let fixture = makeFixture(line: [
            "button": ["words": "320 ahead of you", "fill": 42, "joins": false],
            "note": .null,
            "turn": .null,
        ])
        try renderBar(named: "line-waiting", fixture: fixture)
    }

    /// The buyer's turn wears the hold's pill, with its words before the clock.
    /// It ended, so the clock stands at 0:00 and the picture does not depend on
    /// when it is taken.
    func testLineTurnGolden() throws {
        let fixture = makeFixture(line: [
            "button": .null,
            "note": .null,
            "turn": ["words": "Your turn", "endsAt": 1_000],
        ])
        try renderBothSchemes(
            named: "line-turn",
            fixture: fixture,
            allowedDifferingFraction: GoldenCanvas.smallChromeDifferingFraction
        ) {
            VStack {
                SeatLayerPickerHeader(onClose: {}, compact: true)
                Spacer()
            }
        }
    }

    // MARK: - Harness

    private struct Fixture {
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        let style: SeatLayerPickerStyleEnvironment
    }

    private func renderBar(named name: String, fixture: Fixture) throws {
        fixture.presentation.sheetDetent = .peek
        try renderBothSchemes(named: name, fixture: fixture) {
            VStack {
                Spacer()
                SeatLayerPickerCartSheet(onCheckout: { _ in })
            }
        }
    }

    private func renderBothSchemes<Content: View>(
        named name: String,
        fixture: Fixture,
        allowedDifferingFraction: Double = GoldenCanvas.allowedDifferingFraction,
        @ViewBuilder content: () -> Content
    ) throws {
        let view = content()
            .environmentObject(fixture.controller)
            .environmentObject(fixture.presentation)
            .environment(\.seatLayerPickerStyle, fixture.style)
        for scheme in [ColorScheme.light, .dark] {
            try assertGolden(
                name: name,
                colorScheme: scheme,
                view,
                allowedDifferingFraction: allowedDifferingFraction
            )
        }
    }

    private func makeFixture(
        selected: [String] = [],
        countText: String? = nil,
        line: JSONValue = .null,
        confirmSelection: Bool = false
    ) -> Fixture {
        var options = SeatLayerPickerOptions()
        options.confirmSelection = confirmSelection
        options.enableBestAvailable = true
        options.layout = .phone

        let controller = SeatLayerPickerController(
            transport: LineAndSuiteInertTransport(),
            bundleInfo: BundleInfo([
                "bundle": "golden",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array([
                    "native-chrome-contract-v1",
                    "waiting-line-v1",
                    "whole-suites-v1",
                ].map(JSONValue.string)),
                "commands": .array([
                    "picker.bestAvailable",
                    "picker.joinLine",
                    "picker.removeCartLine",
                ].map(JSONValue.string)),
                "events": .array(["picker.snapshot", "picker.line"]),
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
        controller.accept(snapshot: snapshot(selected: selected, countText: countText, line: line))

        var style = SeatLayerPickerStyleEnvironment()
        style.options = options
        return Fixture(controller: controller, presentation: presentation, style: style)
    }

    private let suiteSeats = ["D-1", "D-2", "D-3", "D-4", "E-1", "E-2", "E-3", "E-4"]

    private func ticket(_ label: String) -> [String: JSONValue] {
        let inSuite = suiteSeats.contains(label)
        var ticket: [String: JSONValue] = [
            "label": .string(label),
            "objectId": .string("row-\(label.prefix(1))"),
            "objectType": "seat",
            "sectionLabel": .string(inSuite ? "Stalls D" : "Arena"),
            "rowLabel": .string(String(label.prefix(1))),
            "seatNumber": .string(String(label.suffix(1))),
            "categoryKey": .string(inSuite ? "stalls" : "arena"),
            "currency": "EUR",
        ]
        if inSuite { ticket["suite"] = ["id": "stalls-3", "name": "Stalls D", "seats": 8] }
        return ticket
    }

    private func snapshot(selected: [String], countText: String?, line: JSONValue) -> JSONValue {
        let seats: [JSONValue] = selected.map { label in
            var seat = ticket(label)
            seat["id"] = .string("id-" + label)
            seat["price"] = suiteSeats.contains(label) ? 75 : 40
            return .object(seat)
        }
        let items: [JSONValue] = selected.map { label in
            var item = ticket(label)
            item["seatId"] = .string("id-" + label)
            item["unitPrice"] = suiteSeats.contains(label) ? 75 : 40
            item["quantity"] = 1
            if suiteSeats.contains(label) { item["suiteId"] = "stalls-3" }
            return .object(item)
        }
        let hasSuite = selected.contains { suiteSeats.contains($0) }
        let suite: JSONValue = [
            "id": "stalls-3",
            "name": "Stalls D",
            "guests": 8,
            "guestsText": "8 guests",
            "kindText": "Whole suite",
            "placeText": "Rows D–E, seats 1–4",
            "includedText": "Private bar and parking",
            "addText": "Add suite",
            "removeText": "Remove suite",
            "price": 600,
            "currency": "EUR",
            "labels": .array(suiteSeats.map(JSONValue.string)),
            "seatIds": .array(suiteSeats.map { JSONValue.string("id-" + $0) }),
        ]
        let total = selected.reduce(0) { $0 + (suiteSeats.contains($1) ? 75 : 40) }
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
            "map": ["rung": "zones", "buyerView": "map"],
            "catalog": [
                "categories": .array([
                    ["key": "stalls", "label": "Stalls", "color": "#4C6FFF", "price": 75, "available": 240],
                    ["key": "arena", "label": "Arena", "color": "#B4614F", "price": 40, "available": 32],
                ]),
            ],
            "selection": ["seats": .array(seats), "maxSelection": 10],
            "cart": [
                "currency": "EUR",
                "quantity": .int(selected.count),
                "total": .int(total),
                "items": .array(items),
                "countText": countText.map { JSONValue.string($0) } ?? .null,
            ],
            "suites": .array(hasSuite ? [suite] : []),
            "line": line,
            "hold": ["active": false],
        ]
    }
}

/// The goldens never mutate inventory; every command resolves to an empty
/// object so a stray call cannot hang a render.
private actor LineAndSuiteInertTransport: SeatLayerPickerCommandTransport {
    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        .object([:])
    }
}
