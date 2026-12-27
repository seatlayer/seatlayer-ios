import XCTest
@testable import SeatLayer

final class PickerCartBarTests: XCTestCase {
    private func line(
        _ label: String,
        section: String? = nil,
        row: String? = nil,
        seat: String? = nil,
        display: String? = nil,
        type: String = "seat"
    ) -> SeatLayerPickerCartLine {
        SeatLayerPickerCartLine(
            lineKey: label, label: label, displayLabel: display, displayType: nil,
            objectId: label, objectType: type, categoryKey: "c", tierId: nil, tierName: nil,
            unitPrice: 10, currency: "EUR", quantity: 1, seatId: nil,
            sectionLabel: section, rowLabel: row, seatNumber: seat
        )
    }

    func testOneSectionIsNamedOnceThenEachSeat() {
        XCTAssertEqual(
            seatsLine([
                line("DC-C-6", section: "Dress Circle", row: "C", seat: "6"),
                line("DC-C-7", section: "Dress Circle", row: "C", seat: "7"),
            ]),
            "Dress Circle · Row C · 6, 7"
        )
    }

    func testSeatsOfOneRowAreSaidInTheOrderOfTheirNumbers() {
        let seats = ["11", "6", "10"].map { (number: String) in
            line("215-\(number)", section: "215", row: "215-28", seat: number)
        }
        XCTAssertEqual(seatsLine(seats), "215 · Row 28 · 6, 10, 11")
        XCTAssertEqual(
            seatsLine(seats + [line("215-30-1", section: "215", row: "30", seat: "1")]),
            "215 · 28-11, 28-6, 28-10, 30-1"
        )
        // One seat, and a place without a number, are named as before.
        XCTAssertEqual(seatsLine([seats[0]]), "215 · 28-11")
        XCTAssertEqual(seatsLine([line("a", row: "C", seat: "1"), line("b", row: "C", seat: "2")]), "Row C · 1, 2")
    }

    private func seatsLine(_ lines: [SeatLayerPickerCartLine]) -> String {
        seatLayerPickerCartSeatsLine(lines) { _ in "Row" }
    }

    /// Chairs of table 5 beside seats of row 5 share no word for where they are.
    func testATableAndARowOfOneNumberAreNotOneRow() {
        func said(_ words: [String], row: String = "5") -> String {
            seatLayerPickerCartSeatsLine([
                line("1", section: "Hall", row: row, seat: "1"),
                line("2", section: "Hall", row: row, seat: "2"),
            ]) { words[$0.label == "1" ? 0 : 1] }
        }
        XCTAssertEqual(said(["Table", "Table"]), "Hall · Table 5 · 1, 2")
        XCTAssertEqual(said(["Table", "Table"], row: "Table 5"), "Hall · Table 5 · 1, 2")
        XCTAssertEqual(said(["Table", "Row"]), "Hall · 5-1, 5-2")
    }

    /// The page sends such a table with its name as the row and no seat number.
    func testATableBookedAsOneIsCalledATable() {
        func said(_ lines: [SeatLayerPickerCartLine]) -> String {
            seatLayerPickerCartSeatsLine(lines, rowWord: { _ in "Row" }, tableTitle: {
                seatLayerPickerTableTitle($0, strings: SeatLayerPickerStrings(localeIdentifier: "en"))
            })
        }
        let seven = line("t7", section: "Terrace", row: "7", type: "table")
        XCTAssertEqual(said([seven]), "Terrace · Table 7")
        XCTAssertEqual(said([seven, line("t8", section: "Terrace", row: "Table 8", type: "table")]), "Terrace · Table 7, Table 8")
        XCTAssertEqual(said([line("t9", display: "9", type: "table")]), "Table 9")
        // A chair at a table that is sold by the seat.
        XCTAssertEqual(said([line("t7-2", section: "Terrace", row: "7", seat: "2", type: "table")]), "Terrace · 7-2")
    }

    func testSeveralSectionsNameEachSeatsSection() {
        XCTAssertEqual(
            seatsLine([
                line("a", section: "Stalls", row: "A", seat: "1"),
                line("b", section: "Circle", row: "B", seat: "2"),
            ]),
            "Stalls A-1, Circle B-2"
        )
    }

    func testAPlaceWithoutRowAndSeatIsItsOwnNameOnce() {
        XCTAssertEqual(
            seatsLine([
                line("__sl_ga__floor", display: "Standing"),
                line("__sl_ga__floor", display: "Standing"),
                line("T2", display: "Table T2"),
            ]),
            "Standing, Table T2"
        )
    }

    func testTheRowDropsTheSectionsCode() {
        XCTAssertEqual(
            seatsLine([line("x", section: "Gallery", row: "Gallery-H", seat: "3")]),
            "Gallery · H-3"
        )
    }

    func testTheTotalIsNeverCut() {
        XCTAssertTrue(seatLayerPickerCartBarTotal(count: 60, total: 40, room: 120).beside)
        let under = seatLayerPickerCartBarTotal(count: 80, total: 60, room: 120)
        XCTAssertFalse(under.beside)
        XCTAssertEqual(under.scale, 1)
        XCTAssertEqual(seatLayerPickerCartBarTotal(count: 80, total: 200, room: 120).scale, 0.6, accuracy: 0.001)
        XCTAssertEqual(seatLayerPickerCartBarTotal(count: 80, total: 400, room: 120).scale, 0.5)
    }

    func testTheWordsNeverGrowPastTheirRoom() {
        // Plenty of room, a little, none, and the total on its own line.
        XCTAssertEqual(seatLayerPickerCartBarTotal(count: 60, total: 40, room: .infinity).swell, 1.3)
        XCTAssertEqual(seatLayerPickerCartBarTotal(count: 60, total: 43, room: 121).swell, 1.1, accuracy: 0.001)
        XCTAssertEqual(seatLayerPickerCartBarTotal(count: 60, total: 53, room: 120).swell, 1)
        XCTAssertEqual(seatLayerPickerCartBarTotal(count: 80, total: 60, room: 120).swell, 1)
    }

    private func widths(_ words: [Double], gap: Double = 4) -> SeatLayerPickerCartBarWidths {
        .init(whole: words.reduce(0, +) + gap * Double(max(0, words.count - 1)), parts: words)
    }

    func testAShortLabelStandsBesideTheWordsAtItsOwnWidth() {
        // 393 pt phone: inner 369, the button may take 169.7, its words 141.7.
        let checkout = widths([60, 20, 60])
        let plan = seatLayerPickerCartBarPlan(width: 393, own: [checkout], label: [checkout], labelIsOwn: true)
        XCTAssertFalse(plan.under)
        // Its own width, 177, is more than the 46% it may take.
        XCTAssertEqual(plan.buttonWidth, 169.74, accuracy: 0.01)
        XCTAssertEqual(plan.letters, 0)
        XCTAssertGreaterThan(plan.wordsWidth, 0)
    }

    func testOwnWordsThatNeedThreeLinesPutTheButtonUnder() {
        let long = widths([90, 90, 90, 90])
        let plan = seatLayerPickerCartBarPlan(width: 320, own: [long], label: [long], labelIsOwn: true)
        XCTAssertTrue(plan.under)
        XCTAssertEqual(plan.buttonWidth, 296)
    }

    func testAnAppsLabelTakesSmallerLettersBeforeTheRowChanges() {
        let own = widths([50, 50])
        let app = [widths([80, 80, 80]), widths([60, 60, 60]), widths([50, 50, 50])]
        let plan = seatLayerPickerCartBarPlan(width: 393, own: [own], label: app, labelIsOwn: false)
        XCTAssertFalse(plan.under)
        XCTAssertEqual(plan.letters, 1)
    }

    func testBalancedLinesAreAsNarrowAsTheirLineCountAllows() {
        let label = widths([50, 50, 50, 50])
        XCTAssertEqual(seatLayerPickerCartBarLines(label, room: 120), 2)
        XCTAssertEqual(seatLayerPickerCartBarBalanced(label, room: 141), 104, accuracy: 0.6)
        XCTAssertEqual(seatLayerPickerCartBarParts("Continue to checkout"), ["Continue", "to", "checkout"])
        XCTAssertEqual(seatLayerPickerCartBarParts("お支払いへ").count, 5)
    }
}
