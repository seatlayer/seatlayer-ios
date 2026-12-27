import XCTest
@testable import SeatLayer

final class PickerPrewarmTests: XCTestCase {
    private let pageA = URL(string: "https://cdn.seatlayer.io/runtime-a/mobile.html")!
    private let pageB = URL(string: "https://cdn.seatlayer.io/runtime-b/mobile.html")!

    func testSamePagePrewarmIsIdempotentAndConsumableOnce() {
        var ledger = SeatLayerPickerPrewarmLedger()
        let first = ledger.start(pageURL: pageA, now: 100, ttl: 30)
        let second = ledger.start(pageURL: pageA, now: 110, ttl: 30)

        XCTAssertEqual(first, .replace(
            previousGeneration: nil,
            entry: .init(generation: 1, pageURL: pageA, expiresAt: 130)
        ))
        XCTAssertEqual(second, .reuse(generation: 1))
        XCTAssertEqual(ledger.consume(pageURL: pageA, now: 120), 1)
        XCTAssertNil(ledger.consume(pageURL: pageA, now: 121))
    }

    /// The second call gives the page its own time, and never takes any away.
    func testAnotherCallForTheSamePageKeepsItForLonger() {
        var ledger = SeatLayerPickerPrewarmLedger()
        _ = ledger.start(pageURL: pageA, now: 100, ttl: 30)
        XCTAssertEqual(ledger.start(pageURL: pageA, now: 120, ttl: 30), .reuse(generation: 1))
        XCTAssertEqual(ledger.entry?.expiresAt, 150)
        XCTAssertEqual(ledger.start(pageURL: pageA, now: 125, ttl: 5), .reuse(generation: 1))
        XCTAssertEqual(ledger.entry?.expiresAt, 150)
        XCTAssertEqual(ledger.consume(pageURL: pageA, now: 140), 1)
    }

    func testPageMismatchReplacesButDoesNotConsumeWrongHost() {
        var ledger = SeatLayerPickerPrewarmLedger()
        _ = ledger.start(pageURL: pageA, now: 100, ttl: 30)
        let replacement = ledger.start(pageURL: pageB, now: 105, ttl: 20)

        XCTAssertEqual(replacement, .replace(
            previousGeneration: 1,
            entry: .init(generation: 2, pageURL: pageB, expiresAt: 125)
        ))
        XCTAssertNil(ledger.consume(pageURL: pageA, now: 110))
        XCTAssertEqual(ledger.consume(pageURL: pageB, now: 110), 2)
    }

    func testExpiryAndCancelReleaseOwnership() {
        var ledger = SeatLayerPickerPrewarmLedger()
        _ = ledger.start(pageURL: pageA, now: 100, ttl: 5)
        XCTAssertEqual(ledger.expire(now: 105), 1)
        XCTAssertNil(ledger.consume(pageURL: pageA, now: 105))

        _ = ledger.start(pageURL: pageA, now: 110, ttl: 5)
        XCTAssertEqual(ledger.cancel(), 2)
        XCTAssertNil(ledger.entry)
        XCTAssertNil(ledger.cancel())
    }

    func testLedgerContainsNoEventOrCredentialInput() {
        var ledger = SeatLayerPickerPrewarmLedger()
        _ = ledger.start(pageURL: pageA, now: 100, ttl: 30)

        XCTAssertEqual(ledger.entry?.pageURL, pageA)
        XCTAssertEqual(ledger.entry?.expiresAt, 130)
        // Event identity and buyer credentials enter only after the host is
        // consumed by SeatLayerView.load(configuration:).
        XCTAssertEqual(Mirror(reflecting: ledger.entry!).children.count, 3)
    }

    /// The page waits ten seconds for an answer. A buyer who reads the event
    /// screen for longer must get a page that is loaded again, not one that
    /// has given up.
    func testAnOlderPreparedPageIsLoadedAgain() {
        XCTAssertTrue(seatLayerPickerPrewarmCanAnswer(loadedAt: 100, now: 100))
        XCTAssertTrue(seatLayerPickerPrewarmCanAnswer(loadedAt: 100, now: 105.9))
        XCTAssertFalse(seatLayerPickerPrewarmCanAnswer(loadedAt: 100, now: 106))
        XCTAssertFalse(seatLayerPickerPrewarmCanAnswer(loadedAt: 100, now: 125))
        XCTAssertFalse(seatLayerPickerPrewarmCanAnswer(loadedAt: nil, now: 100))
        XCTAssertLessThan(seatLayerPickerPrewarmAnswerWindow, 10)
    }

    private let event: JSONValue = ["event": "ev_1", "publicKey": "pk_live_1"]
    private let opening = Envelope(kind: .evt, type: "page.opening")

    private func hello(_ capabilities: [JSONValue]) -> Envelope {
        Envelope(kind: .hello, type: "hello", payload: ["capabilities": .array(capabilities)])
    }

    /// Once beside its scripts, and once more to make it wait.
    func testAPreparedPageIsToldItsEventTwice() {
        var page = SeatLayerPickerPreparedPage(event: event)
        let prepare = Envelope(kind: .cmd, type: "page.prepare", payload: event)

        let first = page.hear(opening)
        XCTAssertEqual(first.heard, .drop)
        XCTAssertEqual(first.answer, prepare)
        XCTAssertFalse(page.waits)

        let second = page.hear(hello(["page-prepare-v1"]))
        XCTAssertEqual(second.heard, .keep)
        XCTAssertEqual(second.answer, prepare)
        XCTAssertTrue(page.waits)
        XCTAssertTrue(seatLayerPickerPrewarmCanAnswer(loadedAt: 100, now: 400, waits: page.waits))
    }

    func testAPageThatDoesNotKnowTheMessageIsToldNothing() {
        var page = SeatLayerPickerPreparedPage(event: event)
        let heard = page.hear(hello(["first-view-v1"]))
        XCTAssertEqual(heard.heard, .keep)
        XCTAssertNil(heard.answer)
        XCTAssertFalse(page.waits)
    }

    func testAPageWithoutAnEventWaitsAndTakesALaterOne() {
        var page = SeatLayerPickerPreparedPage()
        XCTAssertNil(page.hear(opening).answer)
        XCTAssertNil(page.name(nil))
        XCTAssertEqual(
            page.hear(hello(["page-prepare-v1"])).answer,
            Envelope(kind: .cmd, type: "page.prepare", payload: [:])
        )
        XCTAssertEqual(
            page.name(event),
            Envelope(kind: .cmd, type: "page.prepare", payload: event)
        )
        XCTAssertNil(page.name(event))
    }

    func testPrewarmTTLNormalizationRejectsInvalidAndBoundsHugeIntervals() {
        XCTAssertNil(normalizedSeatLayerPickerPrewarmTTL(0))
        XCTAssertNil(normalizedSeatLayerPickerPrewarmTTL(-1))
        XCTAssertNil(normalizedSeatLayerPickerPrewarmTTL(.nan))
        XCTAssertNil(normalizedSeatLayerPickerPrewarmTTL(.infinity))
        XCTAssertEqual(normalizedSeatLayerPickerPrewarmTTL(30), 30)
        XCTAssertEqual(normalizedSeatLayerPickerPrewarmTTL(.greatestFiniteMagnitude), 86_400)
    }
}
