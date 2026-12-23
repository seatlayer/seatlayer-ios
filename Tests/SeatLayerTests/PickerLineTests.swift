import Combine
import XCTest
@testable import SeatLayer

/// The waiting line: what the page sends about it, and what the button, the
/// header and the rest of the picker make of it.
@MainActor
final class PickerLineTests: XCTestCase {
    private let strings = SeatLayerPickerStrings(localeIdentifier: "en")
    private var cancellables: Set<AnyCancellable> = []

    private func line(_ text: String) throws -> SeatLayerPickerLine {
        try XCTUnwrap(decodeSeatLayerPickerLine(try PickerPage.json(text)))
    }

    private func snapshot(_ value: JSONValue) throws -> SeatLayerPickerSnapshot {
        try XCTUnwrap(decodeSeatLayerPickerSnapshot(value))
    }

    private func lineController(
        transport: any SeatLayerPickerCommandTransport = PickerPageTransport(),
        commands: [String] = [seatLayerJoinLineCommand]
    ) -> SeatLayerPickerController {
        PickerPage.controller(
            transport: transport,
            capabilities: [seatLayerWaitingLineCapability],
            commands: commands
        )
    }

    // MARK: - Decoding

    func testReadsTheThreePartsAsThePageSendsThem() throws {
        XCTAssertEqual(try line(PickerPage.lineBeforeOpening), SeatLayerPickerLine(
            button: .init(words: "Opens in 1:59:54"),
            note: .init(
                heading: "Tickets go on sale today at 5:15 PM",
                sentence: "Keep this page open. It opens by itself."
            )
        ))
        XCTAssertEqual(try line(PickerPage.lineWaiting), SeatLayerPickerLine(
            button: .init(words: "320 ahead of you", fill: 42)
        ))
        XCTAssertEqual(try line(PickerPage.lineTurn), SeatLayerPickerLine(
            turn: .init(words: "Your turn", endsAt: 1_798_039_347_811)
        ))
        XCTAssertEqual(try line(PickerPage.lineLeft).button?.joins, true)
    }

    func testAPartThatCannotBeReadIsLeftOutAndTheOthersStand() throws {
        let odd = try line("""
        { "button": { "words": "  ", "fill": 10 },
          "note": { "heading": 7, "sentence": "Keep this page open." },
          "turn": { "words": "Your turn", "endsAt": "soon" }, "later": [1] }
        """)
        XCTAssertNil(odd.button)
        XCTAssertEqual(odd.note, .init(heading: "", sentence: "Keep this page open."))
        XCTAssertNil(odd.turn)
        XCTAssertEqual(try line(#"{ "button": { "words": "a", "fill": 140 } }"#).button?.fill, 100)
        XCTAssertEqual(try line(#"{ "button": { "words": "a", "fill": -3 } }"#).button?.fill, 0)
        XCTAssertNil(try line(#"{ "button": { "words": "a", "fill": "half" } }"#).button?.fill)
        XCTAssertNil(decodeSeatLayerPickerLine(.null))
        XCTAssertNil(decodeSeatLayerPickerLine("line"))
        XCTAssertNil(decodeSeatLayerPickerLine(nil))
    }

    // MARK: - The last one heard is the truth

    func testTheSnapshotAndTheEventEachReplaceWhatStoodBefore() throws {
        let controller = lineController()
        let before = try PickerPage.json(PickerPage.lineBeforeOpening)
        controller.accept(snapshot: PickerPage.snapshot(revision: 1, line: before))
        XCTAssertEqual(controller.line?.button?.words, "Opens in 1:59:54")

        controller.accept(line: try PickerPage.event(line: PickerPage.lineWaiting))
        XCTAssertEqual(controller.line?.button?.words, "320 ahead of you")
        XCTAssertNil(controller.line?.note)
        XCTAssertEqual(controller.snapshot?.line?.button?.words, "Opens in 1:59:54")

        // An older snapshot is not newer news.
        controller.accept(snapshot: PickerPage.snapshot(revision: 1, line: before))
        XCTAssertEqual(controller.line?.button?.words, "320 ahead of you")

        controller.accept(snapshot: PickerPage.snapshot(revision: 2, line: .null))
        XCTAssertNil(controller.line)

        controller.accept(line: try PickerPage.event(line: PickerPage.lineTurn))
        XCTAssertEqual(controller.line?.turn?.words, "Your turn")
        // What cannot be read changes nothing; null is the page's own word.
        controller.accept(line: ["line": "soon"])
        controller.accept(line: [:])
        controller.accept(line: nil)
        XCTAssertEqual(controller.line?.turn?.words, "Your turn")
        controller.accept(line: ["line": .null])
        XCTAssertNil(controller.line)
    }

    func testAPageWithoutTheCapabilityHasNoLine() throws {
        let controller = PickerPage.controller(capabilities: [])
        let before = try PickerPage.json(PickerPage.lineBeforeOpening)
        controller.accept(snapshot: PickerPage.snapshot(revision: 1, line: before, salesClosed: true))
        controller.accept(line: try PickerPage.event(line: PickerPage.lineWaiting))
        XCTAssertNil(controller.line)
        XCTAssertFalse(controller.supportsWaitingLine)
        XCTAssertTrue(controller.saysSalesClosed)
    }

    func testAPageThatIsReplacedTakesItsLineWithIt() throws {
        let controller = lineController()
        controller.accept(line: try PickerPage.event(line: PickerPage.lineWaiting))
        controller.beginLoading()
        XCTAssertNil(controller.line)
        XCTAssertEqual(controller.lineShape, SeatLayerPickerLineShape())
    }

    func testACountdownRedrawsOnlyWhatReadsTheLine() throws {
        let controller = lineController()
        controller.accept(line: try PickerPage.event(line: PickerPage.lineBeforeOpening))
        var picker = 0
        var lines = 0
        controller.objectWillChange.sink { _ in picker += 1 }.store(in: &cancellables)
        controller.waitingLine.objectWillChange.sink { _ in lines += 1 }.store(in: &cancellables)

        for second in 10..<20 {
            controller.accept(line: ["line": [
                "button": ["words": .string("Opens in 1:59:\(second)")],
                "note": [
                    "heading": "Tickets go on sale today at 5:15 PM",
                    "sentence": "Keep this page open. It opens by itself.",
                ],
            ]])
        }
        XCTAssertEqual(lines, 10)
        XCTAssertEqual(picker, 0, "a second of the countdown must not redraw the picker")

        controller.accept(line: try PickerPage.event(line: PickerPage.lineTurn))
        XCTAssertEqual(picker, 1, "the button and the note went, and the turn came")
    }

    // MARK: - The button

    private func cta(
        _ button: SeatLayerPickerLineButton?,
        _ mutate: (inout SeatLayerPickerCheckoutCtaInput) -> Void = { _ in }
    ) -> SeatLayerPickerCheckoutCta {
        var input = SeatLayerPickerCheckoutCtaInput(
            label: "Hold seats & checkout",
            canCheckout: true,
            ticketCount: 2,
            line: button,
            canJoinLine: true
        )
        mutate(&input)
        return seatLayerCheckoutCtaState(input, strings: strings)
    }

    func testTheLinesWordsComeBeforeEveryOtherLabel() {
        let waiting = SeatLayerPickerLineButton(words: "320 ahead of you", fill: 42)
        let changes: [(inout SeatLayerPickerCheckoutCtaInput) -> Void] = [
            { _ in },
            { $0.salesClosed = true },
            { $0.promptOpen = true },
            { $0.seatCardOpen = true },
            { $0.creatingHold = true },
            { $0.ticketCount = 0; $0.canOfferFind = true },
            {
                $0.validity = SelectionValidity(
                    isValid: false, count: 1, required: 2, remaining: 1, seats: [], violations: []
                )
            },
        ]
        for change in changes {
            let result = cta(waiting, change)
            XCTAssertEqual(result.label, "320 ahead of you")
            XCTAssertFalse(result.enabled)
            XCTAssertFalse(result.findsBestSeats)
            XCTAssertFalse(result.joinsLine)
            XCTAssertTrue(result.saysLine)
            XCTAssertEqual(result.fill, 42)
        }
    }

    func testAButtonThatJoinsIsPressedOnceAndWaitsForTheAnswer() {
        let joins = SeatLayerPickerLineButton(words: "Join the line", fill: 10, joins: true)
        let ready = cta(joins)
        XCTAssertTrue(ready.enabled)
        XCTAssertTrue(ready.joinsLine)
        XCTAssertNil(ready.fill, "the ground of the primary button is the accent")
        let empty = cta(joins) { $0.ticketCount = 0; $0.canCheckout = false }
        XCTAssertTrue(empty.enabled, "an empty cart can join")
        XCTAssertFalse(cta(joins) { $0.canJoinLine = false }.enabled)
        XCTAssertFalse(cta(joins) { $0.seatCardOpen = true }.enabled)
        XCTAssertFalse(cta(joins) { $0.promptOpen = true }.enabled)
    }

    func testSeatsAlreadyHeldKeepTheirOwnButton() {
        let waiting = SeatLayerPickerLineButton(words: "320 ahead of you", fill: 42)
        let held = cta(waiting) { $0.holdActive = true }
        XCTAssertEqual(held.label, strings.text(.continueToCheckout))
        XCTAssertTrue(held.enabled)
        XCTAssertFalse(held.saysLine)
        XCTAssertEqual(cta(nil), cta(nil) { $0.canJoinLine = false }, "no line, today's button")
        XCTAssertEqual(cta(nil).label, "Hold seats & checkout")
    }

    func testTheRowIsMeasuredOnceForACountdown() {
        XCTAssertEqual(seatLayerPickerLineRuler("Opens in 1:59:54"), "Opens in 0:00:00")
        XCTAssertEqual(
            seatLayerPickerLineRuler("Opens in 1:59:54"),
            seatLayerPickerLineRuler("Opens in 1:12:07")
        )
        XCTAssertEqual(seatLayerPickerLineRuler("À vous — ½"), "À vous — ½")
    }

    func testWordsTooLongForTheRowGoUnderItAndAreNotCut() {
        func widths(_ words: [Double]) -> SeatLayerPickerCartBarWidths {
            .init(whole: words.reduce(0, +) + 4 * Double(max(0, words.count - 1)), parts: words)
        }
        let own = widths([50, 50])
        let long = [widths([110, 110, 110]), widths([100, 100, 100]), widths([90, 90, 90])]
        let line = seatLayerPickerCartBarPlan(
            width: 393, own: [own], label: long, labelIsOwn: false, neverCut: true
        )
        XCTAssertTrue(line.under)
        XCTAssertEqual(line.letters, 0)
        let other = seatLayerPickerCartBarPlan(width: 393, own: [own], label: long, labelIsOwn: false)
        XCTAssertFalse(other.under)
        XCTAssertEqual(other.letters, 2)
    }

    // MARK: - Joining

    func testAPressSendsOneCommandAndASecondPressNone() async throws {
        let transport = PickerPageTransport(
            answers: [seatLayerJoinLineCommand: ["joined": true]],
            delayNanoseconds: 30_000_000
        )
        let controller = lineController(transport: transport)
        controller.accept(line: try PickerPage.event(line: PickerPage.lineLeft))

        let first = Task { @MainActor in try await controller.joinLine() }
        while !controller.joiningLine { await Task.yield() }
        let second = try await controller.joinLine()
        let joined = try await first.value

        XCTAssertTrue(joined)
        XCTAssertFalse(second)
        XCTAssertFalse(controller.joiningLine)
        let calls = await transport.calls
        XCTAssertEqual(calls.map(\.name), [seatLayerJoinLineCommand])
    }

    func testARefusedJoinIsNotSentAgainAndFreesTheButton() async throws {
        let transport = PickerPageTransport(refusals: [
            seatLayerJoinLineCommand: .timeout(command: seatLayerJoinLineCommand, seconds: 45),
        ])
        let controller = lineController(transport: transport)
        do {
            try await controller.joinLine()
            XCTFail("the refusal reaches the caller")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "sl_timeout")
        }
        XCTAssertFalse(controller.joiningLine)
        let calls = await transport.calls
        XCTAssertEqual(calls.count, 1)
    }

    func testARefusedHoldKeepsTheCartAndSaysTheLinesSentence() async throws {
        let refusal = SeatLayerError.bridge(BridgeErrorPayload(PickerPage.lineWaitingRefusal))
        let transport = PickerPageTransport(refusals: ["picker.continue": refusal])
        let controller = lineController(transport: transport, commands: ["picker.continue"])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: PickerPage.snapshot(revision: 1, additions: [
            "cart": ["items": [["label": "A-1", "unitPrice": 25, "currency": "EUR", "quantity": 1]]],
        ]))

        _ = try? await presentation.checkout { _ in XCTFail("nothing was handed over") }

        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])
        let error = try XCTUnwrap(presentation.lastActionError)
        let words = seatLayerPickerErrorWords(
            error, failure: controller.failure(for: error), strings: strings
        )
        XCTAssertEqual(words.message, "320 ahead of you")
        XCTAssertFalse(seatLayerPickerToldAsMessage(error, failure: controller.failure(for: error)))
        let calls = await transport.calls
        XCTAssertEqual(calls.count, 1, "a refused hold is not asked for again")
    }

    // MARK: - Closed sales, the header, the map

    func testWhileTheLineSpeaksNothingSaysThatSalesAreClosed() throws {
        let controller = lineController(commands: ["picker.bestAvailable"])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        let before = try PickerPage.json(PickerPage.lineBeforeOpening)
        controller.accept(snapshot: PickerPage.snapshot(revision: 1, line: before, salesClosed: true))
        let closed = try XCTUnwrap(controller.snapshot)

        XCTAssertFalse(controller.saysSalesClosed)
        XCTAssertTrue(controller.lineShape.speaks)
        XCTAssertEqual(seatLayerPickerInventoryStatus(closed, lineSpeaks: true), .availableOrUnknown)
        XCTAssertEqual(seatLayerPickerInventoryStatus(closed), .salesClosed)
        XCTAssertFalse(seatLayerPickerSalesClosedWithNoHold(closed, lineSpeaks: true))
        XCTAssertTrue(seatLayerPickerFinderAllowed(closed, lineSpeaks: true))
        XCTAssertTrue(presentation.canMutateInventory, "choosing works while waiting")

        // The line has nothing more to say about an event that is over.
        controller.accept(line: ["line": .null])
        XCTAssertTrue(controller.saysSalesClosed)
        XCTAssertFalse(presentation.canMutateInventory)
    }

    func testTheMapStaysOpenWhileTheLineSpeaksOverAClosedEvent() throws {
        func decision(lineSpeaks: Bool) throws -> SeatLayerPickerLayoutDecision {
            SeatLayerPickerLayoutDecision(SeatLayerPickerLayoutContext(
                snapshot: try snapshot(PickerPage.snapshot(revision: 1, salesClosed: true)),
                bundle: nil,
                seatView: nil,
                phase: .ready(ReadyInfo(nil)),
                supportsVenue3D: false,
                options: SeatLayerPickerOptions(),
                pendingSeatId: nil,
                hasActivePrompt: false,
                isRegularWidth: false,
                isAccessibilityTypeSize: false,
                phoneCartHeight: 80,
                lineSpeaks: lineSpeaks
            ))
        }
        XCTAssertFalse(try decision(lineSpeaks: true).interactionBlocked)
        XCTAssertFalse(try decision(lineSpeaks: true).statusOverlayVisible)
        XCTAssertTrue(try decision(lineSpeaks: false).interactionBlocked)
    }

    func testTheHeaderWearsOnePill() throws {
        let turn = SeatLayerPickerLineShape(try line(PickerPage.lineTurn))
        let waiting = SeatLayerPickerLineShape(try line(PickerPage.lineWaiting))
        let none = SeatLayerPickerLineShape()
        let held: JSONValue = ["active": true, "expiresAt": 1_798_039_347_811, "ownership": "picker"]
        func pill(
            _ line: SeatLayerPickerLineShape,
            closed: Bool = false,
            hold: JSONValue = ["active": false],
            showsClock: Bool = true
        ) throws -> SeatLayerPickerHeaderPill {
            seatLayerPickerHeaderPill(
                try snapshot(PickerPage.snapshot(revision: 1, salesClosed: closed, hold: hold)),
                line: line,
                showsClock: showsClock
            )
        }
        XCTAssertEqual(try pill(turn), .turn)
        XCTAssertEqual(try pill(turn, closed: true), .turn)
        XCTAssertEqual(try pill(turn, hold: held), .hold(expiresAt: 1_798_039_347_811))
        XCTAssertEqual(try pill(turn, showsClock: false), .nothing)
        XCTAssertEqual(try pill(waiting, closed: true), .nothing)
        XCTAssertEqual(try pill(waiting, closed: true, hold: held), .hold(expiresAt: 1_798_039_347_811))
        // Without a line, the header as it was.
        XCTAssertEqual(try pill(none), .nothing)
        XCTAssertEqual(try pill(none, closed: true), .salesClosed)
        XCTAssertEqual(try pill(none, closed: true, hold: held), .salesClosed)
        XCTAssertEqual(try pill(none, hold: held), .hold(expiresAt: 1_798_039_347_811))
        XCTAssertEqual(seatLayerPickerHeaderPill(nil, line: turn, showsClock: true), .nothing)
    }

    func testCheckoutIsClosedWhileTheLineHoldsTheButton() throws {
        let controller = lineController(commands: ["picker.continue"])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        let cart: [String: JSONValue] = [
            "cart": ["items": [["label": "A-1", "unitPrice": 25, "currency": "EUR", "quantity": 1]]],
        ]
        controller.accept(snapshot: PickerPage.snapshot(revision: 1, additions: cart))
        XCTAssertTrue(presentation.canCheckout)
        controller.accept(line: try PickerPage.event(line: PickerPage.lineWaiting))
        XCTAssertFalse(presentation.canCheckout)
        XCTAssertTrue(presentation.canMutateCart, "the cart stays the buyer's")
        controller.accept(snapshot: PickerPage.snapshot(
            revision: 2,
            line: try PickerPage.json(PickerPage.lineWaiting),
            hold: ["active": true, "ownership": "picker"],
            additions: cart
        ))
        XCTAssertTrue(presentation.canCheckout, "seats already held go on")
    }
}
