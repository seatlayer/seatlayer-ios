import XCTest
@testable import SeatLayer

/// What a cart card says: a name, and the facts under it.
final class PickerCartFactsTests: XCTestCase {
    private let strings = SeatLayerPickerStrings()

    func testASeatSaysItsSectionThenItsRowAndNumber() {
        let text = card(line(section: "Stalls D", row: "D", number: "6"))
        XCTAssertEqual(text.name, "Stalls D")
        XCTAssertEqual(text.line, "Row D · Seat 6")
        // The word and the value are drawn in two weights.
        XCTAssertEqual(text.facts.map(\.word), ["Row", "Seat"])
        XCTAssertEqual(text.facts.map(\.value), ["D", "6"])
    }

    /// Section 6 has a seat 6 as well.
    func testANumberLikeTheSectionsNameIsStillSaid() {
        XCTAssertEqual(card(line(section: "6", row: "D", number: "6")).line, "Row D · Seat 6")
    }

    /// What the card of a row says once, and what each of its seats says.
    func testANumberedSeatOfARowNamesItsParts() {
        let seat = card(line(section: "215", row: "215-28", number: "5", tier: "Child"), tierChoices: 2)
        XCTAssertEqual(seat.row?.text, "Row 28")
        XCTAssertEqual(seat.seatNumber, "5")
        XCTAssertEqual(seat.type, "Child")
        let table = card(line(section: "Gallery", row: "T2", number: nil, objectType: "table", quantity: 4))
        XCTAssertNil(table.row)
        XCTAssertNil(table.seatNumber)
        XCTAssertNil(card(line(section: "Stalls", row: nil, number: "5")).row)
    }

    /// The category leads the card as its dot, so its word is not said again.
    func testTheCategoryIsSaidOnlyWhereThereIsNoSection() {
        XCTAssertFalse(card(line(section: "Stalls D", row: "D", number: "6")).line.contains("Standard"))
        XCTAssertEqual(card(line(section: nil, row: "D", number: "6")).name, "Standard")
    }

    /// A row named after its section prints short under it.
    func testAQualifiedRowPrintsShortUnderItsSection() {
        let text = card(line(section: "211", row: "211-Q", number: "12"))
        XCTAssertEqual(text.line, "Row Q · Seat 12")
    }

    func testAChosenTicketTypeEndsTheLineAndAnOnlyOneDoesNot() {
        let child = line(section: "Stalls D", row: "D", number: "6", tier: "Child")
        XCTAssertEqual(card(child, tierChoices: 2).line, "Row D · Seat 6 · Child")
        XCTAssertEqual(card(child, tierChoices: 1).line, "Row D · Seat 6")
    }

    func testAStandingAreaSaysHowManyTicketsItHolds() {
        let text = card(line(
            section: "Arena floor", row: nil, number: nil, objectType: "ga", quantity: 2
        ))
        XCTAssertEqual(text.name, "Arena floor")
        XCTAssertEqual(text.line, strings.ticketCount(2))
    }

    func testATableSaysItsNameThenItsGuests() {
        let text = card(line(
            section: "Gallery", row: "T2", number: nil, objectType: "table", quantity: 4
        ))
        XCTAssertEqual(text.name, "Table T2")
        XCTAssertEqual(text.line, "4 guests")
    }

    /// A chair that is sold on its own has a number, and its table in the place of
    /// a row.
    func testAChairSaysItsTableAndItsNumber() {
        func chair(_ table: String) -> SeatLayerPickerCartCardText {
            card(line(section: "Hall", row: table, number: "2", objectType: "table"))
        }
        XCTAssertEqual(chair("5").name, "Hall")
        XCTAssertEqual(chair("5").line, "Table 5 · Seat 2")
        XCTAssertEqual(chair("5").row?.text, "Table 5")
        XCTAssertEqual(chair("5").seatNumber, "2")
        XCTAssertEqual(chair("Table 5").line, "Table 5 · Seat 2")
    }

    /// A long line wraps between two facts, never inside one.
    func testAFactIsKeptOnOneLine() {
        XCTAssertEqual(seatLayerPickerKeptTogether("Row D"), "Row\u{00a0}D")
    }

    private func card(
        _ line: SeatLayerPickerCartLine,
        tierChoices: Int = 0
    ) -> SeatLayerPickerCartCardText {
        seatLayerPickerCartCardText(
            line: line,
            seat: nil,
            suite: nil,
            sectionCode: nil,
            categoryLabel: "Standard",
            tierChoices: tierChoices,
            strings: strings
        )
    }

    private func line(
        section: String?,
        row: String?,
        number: String?,
        objectType: String = "seat",
        quantity: Int = 1,
        tier: String? = nil
    ) -> SeatLayerPickerCartLine {
        SeatLayerPickerCartLine(
            lineKey: "line",
            label: "label",
            displayLabel: nil,
            displayType: nil,
            objectId: "object",
            objectType: objectType,
            categoryKey: "standard",
            tierId: tier.map { $0.lowercased() },
            tierName: tier,
            unitPrice: 180,
            currency: "EUR",
            quantity: quantity,
            seatId: nil,
            sectionLabel: section,
            rowLabel: row,
            seatNumber: number
        )
    }
}
