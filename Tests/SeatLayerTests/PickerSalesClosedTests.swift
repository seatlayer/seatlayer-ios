import XCTest
@testable import SeatLayer

/// Why tickets can not be bought now, in the same words in every place.
final class PickerSalesClosedTests: XCTestCase {
    private let strings = SeatLayerPickerStrings()

    func testEveryReasonHasItsOwnWords() throws {
        for state in ["setup", "testable"] {
            let words = try words(state)
            XCTAssertEqual(words.title, "Sales haven’t opened yet")
            XCTAssertEqual(words.pill, words.title)
            XCTAssertEqual(words.button, words.title)
            XCTAssertEqual(words.sentence, strings.text(.salesNotOpenCopy))
            XCTAssertEqual(words.toast, words.sentence)
        }
        for state in ["paused", "live"] {
            let words = try words(state)
            XCTAssertEqual(words.title, "Online sales have closed")
            XCTAssertEqual(words.pill, strings.text(.salesClosedPill))
            XCTAssertEqual(words.button, strings.text(.salesClosedCta))
            XCTAssertEqual(words.sentence, "")
            XCTAssertEqual(words.toast, strings.text(.salesCloseSwitch))
        }
        let ended = try words("ended")
        XCTAssertEqual(ended.title, "This event has ended")
        XCTAssertEqual(ended.pill, ended.title)
        XCTAssertEqual(ended.button, strings.text(.salesClosedCta))
        XCTAssertEqual(ended.sentence, "")
        XCTAssertEqual(ended.toast, strings.text(.eventEndedToast))
    }

    func testAPageThatDoesNotSayWhyKeepsTheWordsItHad() throws {
        for state in [nil, "", "something-new"] {
            let words = try words(state)
            XCTAssertEqual(words.title, strings.text(.salesClosed))
            XCTAssertEqual(words.sentence, strings.text(.salesClosedCopy))
            XCTAssertEqual(words.pill, strings.text(.salesClosedPill))
            XCTAssertEqual(words.button, strings.text(.salesClosedCta))
            XCTAssertEqual(words.toast, strings.text(.salesClosedToast))
        }
    }

    func testTheBoxOfficeIsNamedWhereItSellsOn() throws {
        XCTAssertEqual(try words("paused", venueSelling: true).sentence, strings.text(.salesCloseVenue))
        // Seats that are held are the buyer's first question.
        let held = try words("paused", venueSelling: true, holds: true, tickets: 2)
        XCTAssertEqual(held.sentence, strings.text(SeatLayerPickerPluralKeys.salesCloseHeld, count: 2))
        XCTAssertTrue(held.sentence.contains("2"))
        // Seats that are only chosen are not held.
        XCTAssertEqual(try words("paused", tickets: 2).sentence, "")
    }

    func testHeldSeatsCanBePaidForUntilTheEventHasEnded() throws {
        XCTAssertTrue(seatLayerPickerClosedForThisBuyer(try snapshot("paused")))
        XCTAssertFalse(seatLayerPickerClosedForThisBuyer(try snapshot("paused", holds: true)))
        XCTAssertTrue(seatLayerPickerClosedForThisBuyer(try snapshot("ended", holds: true)))
        // An event whose waiting line speaks has not opened yet.
        XCTAssertFalse(seatLayerPickerClosedForThisBuyer(try snapshot("testable"), lineSpeaks: true))
    }

    func testOnlySalesThatCloseWhileTheBuyerLooksOnHaveJustClosed() {
        XCTAssertTrue(seatLayerPickerSalesJustClosed(before: false, now: true))
        // The first word of the page about an event that closed long ago.
        XCTAssertFalse(seatLayerPickerSalesJustClosed(before: nil, now: true))
        XCTAssertFalse(seatLayerPickerSalesJustClosed(before: true, now: true))
        XCTAssertFalse(seatLayerPickerSalesJustClosed(before: nil, now: false))
        XCTAssertFalse(seatLayerPickerSalesJustClosed(before: false, now: nil))
    }

    func testTheButtonSaysWhy() {
        func button(_ state: String?, held: Bool = false) -> SeatLayerPickerCheckoutCta {
            seatLayerCheckoutCtaState(
                SeatLayerPickerCheckoutCtaInput(
                    label: "Hold seats & checkout",
                    canCheckout: true,
                    salesClosed: true,
                    salesState: state,
                    ticketCount: 1,
                    holdActive: held
                ),
                strings: strings
            )
        }
        XCTAssertEqual(button("setup").label, strings.text(.salesNotOpenPill))
        XCTAssertEqual(button("paused").label, strings.text(.salesClosedCta))
        XCTAssertFalse(button("setup").enabled)
        XCTAssertTrue(button("paused", held: true).enabled)
        XCTAssertFalse(button("ended", held: true).enabled)
        XCTAssertEqual(button("ended", held: true).label, strings.text(.salesClosedCta))
    }

    func testTheReasonIsReadFromThePage() throws {
        let paused = try snapshot("paused", venueSelling: true).event
        XCTAssertEqual(paused.salesState, "paused")
        XCTAssertTrue(paused.venueSelling)
        let older = try snapshot(nil).event
        XCTAssertNil(older.salesState)
        XCTAssertFalse(older.venueSelling)
    }

    private func words(
        _ state: String?,
        venueSelling: Bool? = nil,
        holds: Bool = false,
        tickets: Int = 0
    ) throws -> SeatLayerPickerSalesClosedWords {
        SeatLayerPickerSalesClosedWords(
            try snapshot(state, venueSelling: venueSelling, holds: holds),
            tickets: tickets,
            strings: strings
        )
    }

    func testAPressOnTheMapReadsWhySalesAreClosed() throws {
        XCTAssertEqual(
            SeatLayerPickerRefusedPress.salesClosed.words(strings, snapshot: try snapshot("ended")),
            strings.text(.eventEndedToast)
        )
        XCTAssertEqual(
            SeatLayerPickerRefusedPress.salesClosed.words(strings, snapshot: try snapshot("paused")),
            "Seats can’t be picked: online sales have closed"
        )
    }

    private func snapshot(
        _ state: String?,
        venueSelling: Bool? = nil,
        holds: Bool = false
    ) throws -> SeatLayerPickerSnapshot {
        var event: [String: JSONValue] = ["key": "ev_1", "name": "Show", "salesClosed": true]
        if let state { event["salesState"] = .string(state) }
        if let venueSelling { event["venueSelling"] = .bool(venueSelling) }
        return try XCTUnwrap(decodeSeatLayerPickerSnapshot([
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "session-1",
            "revision": 1,
            "event": .object(event),
            "hold": ["active": .bool(holds)],
        ]))
    }
}
