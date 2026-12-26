import XCTest
@testable import SeatLayer

/// The seats of one row on one card.
final class PickerCartRowsTests: XCTestCase {
    func testTheSeatsOfOneRowShareACardInTheOrderOfTheirNumbers() {
        // The row stands where its first seat was chosen.
        XCTAssertEqual(
            cards([seat("215", "28", "10"), seat("215", "30", "1"), seat("215", "28", "5"), seat("215", "28", "6")]),
            [["5", "6", "10"], ["1"]]
        )
    }

    func testAnotherSectionAndWhatHasNoRowKeepCardsOfTheirOwn() {
        let table = SeatLayerPickerCartCardText(name: "Table T2", facts: [])
        XCTAssertEqual(
            cards([seat("215", "28", "5"), seat("216", "28", "6"), table, table]),
            [["5"], ["6"], ["-"], ["-"]]
        )
    }

    func testSeatsCountAsNumbers() {
        XCTAssertEqual(
            ["10A", "10", "6", "B11", "B2", "A3", "006"].sorted {
                seatLayerPickerSeatOrder($0, $1) == .orderedAscending
            },
            ["6", "006", "10", "10A", "A3", "B2", "B11"]
        )
        XCTAssertEqual(seatLayerPickerSeatOrder("6", "006"), .orderedSame)
    }

    func testSeatsThatCostTheSameStandTogetherWhereTheFirstOfThemStands() {
        let seats = [("5", "80"), ("6", "60"), ("10", "80")]
        XCTAssertEqual(
            seatLayerPickerCartSets(seats) { [$0.1] }.map { $0.map(\.0) },
            [["5", "10"], ["6"]]
        )
    }

    func testChipsStandInAsManyLinesAsTheyNeed() {
        XCTAssertEqual(seatLayerPickerCartChipLines([80, 80, 80], gap: 2, room: 244), [0..<3])
        XCTAssertEqual(seatLayerPickerCartChipLines([80, 80, 80], gap: 2, room: 243), [0..<2, 2..<3])
        // A chip wider than the room still has its line.
        XCTAssertEqual(seatLayerPickerCartChipLines([300, 80], gap: 2, room: 200), [0..<1, 1..<2])
        XCTAssertEqual(seatLayerPickerCartChipLines([], gap: 2, room: 200), [])
    }

    func testAChipOfTheNextLineStartsAtItsStart() {
        let widths: [Double] = [80, 90, 80]
        XCTAssertEqual(
            seatLayerPickerCartChipPlaces(widths, gap: 2, lines: [0..<2, 2..<3]),
            [
                SeatLayerPickerCartChipPlace(line: 0, start: 0),
                SeatLayerPickerCartChipPlace(line: 0, start: 82),
                SeatLayerPickerCartChipPlace(line: 1, start: 0),
            ]
        )
        XCTAssertEqual(seatLayerPickerCartChipPlaces([], gap: 2, lines: []), [])
    }

    private func seat(_ section: String, _ row: String, _ number: String) -> SeatLayerPickerCartCardText {
        let fact = SeatLayerPickerCartFact(word: "Row", value: row)
        return SeatLayerPickerCartCardText(
            name: section,
            facts: [fact, SeatLayerPickerCartFact(word: "Seat", value: number)],
            row: fact,
            seatNumber: number
        )
    }

    private func cards(_ tickets: [SeatLayerPickerCartCardText]) -> [[String]] {
        seatLayerPickerCartCards(tickets) { $0 }.map { $0.map { $0.seatNumber ?? "-" } }
    }
}
