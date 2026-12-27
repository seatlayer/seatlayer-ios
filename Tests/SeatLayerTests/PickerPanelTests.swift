import XCTest
@testable import SeatLayer

/// What the wide layout's side panel decides before it draws anything.
final class PickerPanelTests: XCTestCase {
    // MARK: - The price list

    func testEveryCategoryOnSaleHasARowWithItsNameAndItsPrice() throws {
        let rows = SeatLayerPickerPanelModel.priceRows(
            snapshot: try makeSnapshot(filter: ["stalls"]),
            amount: { "€\(Int($0))" },
            soldOutSuffix: "Sold out",
            countsSeats: true
        )

        XCTAssertEqual(rows.map(\.categoryKey), ["golden", "stalls", "guest"])
        XCTAssertEqual(rows.map(\.name), ["Golden Circle", "Stalls", "Guest list"])
        // A price the page did not send is not made up.
        XCTAssertEqual(rows.map(\.amount), ["€180", "€75–€90", nil])
        XCTAssertEqual(rows.map(\.selected), [false, true, false])
        XCTAssertEqual(rows.map(\.soldOut), [true, false, false])
        XCTAssertTrue(rows[0].accessibilityLabel.hasSuffix("Sold out"))
        XCTAssertTrue(rows[1].accessibilityLabel.contains("Stalls"))
    }

    func testAZeroFromAPageThatCountsNoSeatsIsNotSoldOut() throws {
        let rows = SeatLayerPickerPanelModel.priceRows(
            snapshot: try makeSnapshot(),
            amount: { "€\(Int($0))" },
            soldOutSuffix: "Sold out",
            countsSeats: false
        )
        XCTAssertEqual(rows.map(\.soldOut), [false, false, false])
    }

    func testBeforeAnEventIsReadThereIsNoRow() {
        XCTAssertTrue(SeatLayerPickerPanelModel.priceRows(
            snapshot: nil, amount: { "\($0)" }, soldOutSuffix: "", countsSeats: true
        ).isEmpty)
    }

    // MARK: - The panel

    func testTheSectionsAreListedOnlyWhereTheyAreAskedForOrHeard() {
        let plain = SeatLayerPickerChromeOptions()
        XCTAssertFalse(plain.sectionNavigator)
        func lists(_ chrome: SeatLayerPickerChromeOptions, host: Bool = false, heard: Bool = false) -> Bool {
            SeatLayerPickerPanelModel.listsSections(chrome, hostDraws: host, screenReader: heard)
        }
        XCTAssertFalse(lists(plain))
        XCTAssertTrue(lists(SeatLayerPickerChromeOptions(sectionNavigator: true)))
        XCTAssertTrue(lists(plain, host: true))
        XCTAssertTrue(lists(plain, heard: true))
    }

    func testTheFirstTicketTakesThePlaceOfTheBestSeatsCard() {
        func offers(closed: Bool = false, tickets: Int) -> Bool {
            SeatLayerPickerPanelModel.offersBestSeats(salesClosed: closed, tickets: tickets)
        }
        XCTAssertTrue(offers(tickets: 0))
        XCTAssertFalse(offers(tickets: 1))
        XCTAssertFalse(offers(closed: true, tickets: 0))
    }

    func testAnEmptyCartHasNoHeadingWhileSalesAreClosed() {
        XCTAssertTrue(SeatLayerPickerPanelModel.headsSeats(salesClosed: false, tickets: 0))
        XCTAssertFalse(SeatLayerPickerPanelModel.headsSeats(salesClosed: true, tickets: 0))
        XCTAssertTrue(SeatLayerPickerPanelModel.headsSeats(salesClosed: true, tickets: 2))
    }

    func testInLargeTextThePanelScrollsAsOneList() {
        XCTAssertFalse(SeatLayerPickerPanelModel.scrollsAsOneList(textScale: 1))
        XCTAssertFalse(SeatLayerPickerPanelModel.scrollsAsOneList(textScale: 1.24))
        XCTAssertTrue(SeatLayerPickerPanelModel.scrollsAsOneList(textScale: 1.35))
        XCTAssertTrue(SeatLayerPickerPanelModel.scrollsAsOneList(textScale: 1.6))
    }

    func testTheHeadersLineSaysWhenAndWhere() throws {
        func line(_ date: String?, _ venue: String?) throws -> String? {
            SeatLayerPickerPanelModel.eventLine(try makeSnapshot(date: date, venue: venue).event)
        }
        XCTAssertEqual(try line("Fri 1 Jan, 19:30", "Grand Theatre"), "Fri 1 Jan, 19:30 · Grand Theatre")
        XCTAssertEqual(try line(nil, "Grand Theatre"), "Grand Theatre")
        XCTAssertEqual(try line("Fri 1 Jan, 19:30", " "), "Fri 1 Jan, 19:30")
        XCTAssertNil(try line(nil, nil))
        XCTAssertNil(SeatLayerPickerPanelModel.eventLine(nil))
    }

    // MARK: - Fixture

    private func makeSnapshot(
        filter: [String] = [],
        date: String? = nil,
        venue: String? = nil
    ) throws -> SeatLayerPickerSnapshot {
        var event: [String: JSONValue] = ["key": "event", "currency": "EUR"]
        if let date { event["startsAtLabel"] = .string(date) }
        if let venue { event["venue"] = .string(venue) }
        return try XCTUnwrap(decodeSeatLayerPickerSnapshot([
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "panel-session",
            "revision": 1,
            "event": .object(event),
            "map": [
                "rung": "zones",
                "buyerView": "map",
                "categoryFilter": .array(filter.map(JSONValue.string)),
            ],
            "catalog": ["categories": .array([
                ["key": "golden", "label": "Golden Circle", "price": 180, "free": 0],
                ["key": "stalls", "label": "Stalls", "priceMin": 75, "priceMax": 90],
                ["key": "guest", "label": "Guest list", "price": 0],
                ["key": "crew", "label": "Crew", "notForSale": true],
            ])],
        ]))
    }
}
