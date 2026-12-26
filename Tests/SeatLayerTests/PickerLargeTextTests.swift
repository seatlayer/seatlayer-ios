import XCTest
@testable import SeatLayer

/// How the picker's words keep whole where the text is large or the room is
/// short.
final class PickerLargeTextTests: XCTestCase {
    /// A line that holds so many characters.
    private func line(_ characters: Int) -> (String) -> Bool {
        { $0.count <= characters }
    }

    func testALongPlaceBreaksBetweenTwoFactsAndNeverInsideOne() {
        let facts = ["Block 214", "Row AA", "Seat 118"]
        XCTAssertEqual(
            seatLayerPickerUnbrokenPlace(facts, fits: line(40)), "Block 214 · Row AA · Seat 118"
        )
        XCTAssertEqual(
            seatLayerPickerUnbrokenPlace(facts, fits: line(20)),
            "Block\u{00A0}214 · Row\u{00A0}AA · Seat\u{00A0}118"
        )
        // One fact alone is longer than a line: it breaks as it can.
        XCTAssertEqual(
            seatLayerPickerUnbrokenPlace(facts, fits: line(8)), "Block 214 · Row AA · Seat 118"
        )
    }

    /// A line takes its order from its first letter, and that is the section's.
    func testAPlaceIsReadInTheOrderOfThePickersLanguage() {
        let arabic = "Stalls D · الصف D · مقعد 6"
        XCTAssertEqual(seatLayerPickerLineInOrder(arabic, rightToLeft: true), "\u{200F}" + arabic)
        // A section named in Arabic letters in an English picker.
        let english = "القاعة · Row D · Seat 6"
        XCTAssertEqual(seatLayerPickerLineInOrder(english, rightToLeft: false), "\u{200E}" + english)
        let latin = "Stalls D · Row D · Seat 6"
        XCTAssertEqual(seatLayerPickerLineInOrder(latin, rightToLeft: false), latin)
        XCTAssertEqual(seatLayerPickerLineInOrder(latin, rightToLeft: true), latin)
    }

    func testTwoAnswersStackWhereAWordDoesNotFitItsHalf() {
        func stack(_ width: Double) -> Bool {
            seatLayerPickerAnswersStack(
                ["Cancel", "Add 4 tickets"], width: width, gap: 10, padding: 10,
                measure: { Double($0.count) * 10 }
            )
        }
        // The longest word is 70 wide, and a half holds (width - 10) / 2 - 20.
        XCTAssertFalse(stack(190))
        XCTAssertTrue(stack(189))
    }

    func testTheScenesCaptionLeavesOutItsLastWordsAndNeverTheSeat() {
        let facts = ["Arena B", "Row C", "Seat 6"]
        let view = "View from your seat"
        XCTAssertEqual(
            seatLayerPickerVenueCaption(facts, view: view, fits: line(60)),
            "Arena B · Row C · Seat 6 · View from your seat"
        )
        XCTAssertEqual(
            seatLayerPickerVenueCaption(facts, view: view, fits: line(30)), "Arena B · Row C · Seat 6"
        )
        XCTAssertEqual(
            seatLayerPickerVenueCaption(facts, view: view, fits: line(10)),
            "Arena\u{00A0}B · Row\u{00A0}C · Seat\u{00A0}6"
        )
        XCTAssertEqual(seatLayerPickerVenueCaption([], view: view, fits: line(5)), view)
    }

    func testTheButtonWithAWordGivesUpWidthBeforeItsRowScrolls() {
        XCTAssertNil(seatLayerPickerWordButtonWidth(whole: 160, room: 390, others: 150))
        XCTAssertEqual(seatLayerPickerWordButtonWidth(whole: 180, room: 300, others: 150), 150)
        // Under that a word is too small to read, and the row scrolls.
        XCTAssertEqual(
            seatLayerPickerWordButtonWidth(whole: 180, room: 200, others: 150),
            seatLayerPickerWordButtonLeastWidth
        )
        XCTAssertNil(seatLayerPickerWordButtonWidth(whole: 90, room: 200, others: 150))
    }

    /// "360°-Ansicht des Veranstaltungsorts" is 230 wide and has 150.
    func testTheWordOfAButtonTakesASecondLineBeforeItIsCut() {
        XCTAssertEqual(seatLayerPickerWordButtonLines(text: 140, room: 150), 1)
        XCTAssertEqual(seatLayerPickerWordButtonLines(text: 200, room: 150), 1, "drawn smaller")
        XCTAssertEqual(seatLayerPickerWordButtonLines(text: 230, room: 150), 2)
    }

    func testACardFadesAtItsFootForAsLongAsMoreFollows() {
        XCTAssertFalse(seatLayerPickerCardHasMore(height: nil, end: nil, shown: 100))
        XCTAssertFalse(seatLayerPickerCardHasMore(height: 100.4, end: nil, shown: 100))
        XCTAssertTrue(seatLayerPickerCardHasMore(height: 160, end: nil, shown: 100))
        XCTAssertTrue(seatLayerPickerCardHasMore(height: 160, end: 130, shown: 100))
        XCTAssertFalse(seatLayerPickerCardHasMore(height: 160, end: 100, shown: 100))

        XCTAssertEqual(seatLayerPickerCardFadeHeight(shown: 200), 18)
        XCTAssertEqual(seatLayerPickerCardFadeHeight(shown: 40), 12, accuracy: 0.001)
    }
}
