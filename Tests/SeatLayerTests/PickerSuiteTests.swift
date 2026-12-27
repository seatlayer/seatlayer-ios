import Combine
import XCTest
@testable import SeatLayer

/// Whole suites: a section sold as one. The page selects all of its seats on
/// one tap, and the picker asks, counts, prices and gives back one thing.
@MainActor
final class PickerSuiteTests: XCTestCase {
    private let strings = SeatLayerPickerStrings(localeIdentifier: "en")
    private var cancellables: Set<AnyCancellable> = []

    // MARK: - The page

    /// The suite as the page sent it, with eight seats in two rows.
    private let stallsD: JSONValue = [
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
        "labels": ["D-1", "D-2", "D-3", "D-4", "E-1", "E-2", "E-3", "E-4"],
        "seatIds": ["id-D-1", "id-D-2", "id-D-3", "id-D-4", "id-E-1", "id-E-2", "id-E-3", "id-E-4"],
    ]
    private let stallsDSeats = ["D-1", "D-2", "D-3", "D-4", "E-1", "E-2", "E-3", "E-4"]
    private let part: JSONValue = ["id": "stalls-3", "name": "Stalls D", "seats": 8]
    private let countText = "1 suite · 8 guests"

    /// What a selected seat and its cart line share. A seat of `stallsDSeats`
    /// is a part of the suite; any other is sold on its own.
    private func fields(_ label: String) -> [String: JSONValue] {
        let inSuite = stallsDSeats.contains(label)
        var fields: [String: JSONValue] = [
            "label": .string(label),
            "objectId": .string("row-\(label.prefix(1))"),
            "objectType": "seat",
            "sectionLabel": .string(inSuite ? "Stalls D" : "Arena"),
            "rowLabel": .string(String(label.prefix(1))),
            "seatNumber": .string(String(label.suffix(1))),
            "categoryKey": .string(inSuite ? "stalls" : "arena"),
            "currency": "EUR",
        ]
        if inSuite { fields["suite"] = part }
        return fields
    }

    private func seat(_ label: String, additions: [String: JSONValue] = [:]) -> JSONValue {
        var seat = fields(label)
        seat["id"] = .string("id-" + label)
        seat["price"] = stallsDSeats.contains(label) ? 75 : 40
        seat.merge(additions) { _, added in added }
        return .object(seat)
    }

    private func item(_ label: String) -> JSONValue {
        var line = fields(label)
        line["seatId"] = .string("id-" + label)
        line["unitPrice"] = stallsDSeats.contains(label) ? 75 : 40
        line["quantity"] = 1
        if stallsDSeats.contains(label) { line["suiteId"] = "stalls-3" }
        return .object(line)
    }

    /// A snapshot with `selected` on the map and the same seats in the cart,
    /// or `carted` where the cart says something else.
    private func page(
        revision: Int,
        selected: [String],
        carted: [String]? = nil,
        suites: [JSONValue]? = nil,
        countText: String? = nil,
        hold: JSONValue = ["active": false],
        seatAdditions: [String: JSONValue] = [:]
    ) -> JSONValue {
        let lines = carted ?? selected
        let total = lines.reduce(0) { $0 + (stallsDSeats.contains($1) ? 75 : 40) }
        var cart: [String: JSONValue] = [
            "currency": "EUR",
            "quantity": .int(lines.count),
            "total": .int(total),
            "items": .array(lines.map { item($0) }),
        ]
        cart["countText"] = countText.map { JSONValue.string($0) } ?? .null
        let hasSuite = selected.contains { stallsDSeats.contains($0) }
        return PickerPage.snapshot(revision: revision, hold: hold, additions: [
            "selection": [
                "seats": .array(selected.map { seat($0, additions: seatAdditions) }),
                "maxSelection": 10,
            ],
            "cart": .object(cart),
            "suites": .array(suites ?? (hasSuite ? [stallsD] : [])),
        ])
    }

    private func decoded(_ value: JSONValue) throws -> SeatLayerPickerSnapshot {
        try XCTUnwrap(decodeSeatLayerPickerSnapshot(value))
    }

    private func pickerController(
        transport: any SeatLayerPickerCommandTransport = PickerPageTransport()
    ) -> SeatLayerPickerController {
        PickerPage.controller(
            transport: transport,
            capabilities: ["whole-suites-v1"],
            commands: [
                "picker.selectObjects",
                "picker.deselectObjects",
                "picker.removeCartLine",
                "picker.setSeatTier",
            ]
        )
    }

    // MARK: - Decoding

    func testReadsTheSuiteItsSeatsItsLinesAndTheCount() throws {
        let snapshot = try decoded(page(revision: 1, selected: stallsDSeats, countText: countText))
        let suite = try XCTUnwrap(snapshot.suites.first)
        XCTAssertEqual(snapshot.suites.count, 1)
        XCTAssertEqual(suite.id, "stalls-3")
        XCTAssertEqual(suite.name, "Stalls D")
        XCTAssertEqual(suite.guests, 8)
        XCTAssertEqual(suite.detail, "8 guests · Whole suite")
        XCTAssertEqual(suite.placeText, "Rows D–E, seats 1–4")
        XCTAssertEqual(suite.includedText, "Private bar and parking")
        XCTAssertEqual(suite.addText, "Add suite")
        XCTAssertEqual(suite.removeText, "Remove suite")
        XCTAssertEqual(suite.price, 600)
        XCTAssertEqual(suite.currency, "EUR")
        XCTAssertEqual(suite.labels, stallsDSeats)
        XCTAssertEqual(suite.seatIds.first, "id-D-1")

        let named = SeatLayerPickerSeatSuite(id: "stalls-3", name: "Stalls D", seats: 8)
        XCTAssertEqual(snapshot.selection.count, 8)
        XCTAssertTrue(snapshot.selection.allSatisfy { $0.suite == named })
        XCTAssertEqual(snapshot.cartLines.count, 8)
        XCTAssertTrue(snapshot.cartLines.allSatisfy { $0.suiteId == "stalls-3" })
        XCTAssertEqual(snapshot.cartCountText, "1 suite · 8 guests")
        XCTAssertEqual(snapshot.suite(of: snapshot.selection[3]), suite)
        XCTAssertEqual(snapshot.suite(of: snapshot.cartLines[3]), suite)
    }

    func testASuiteThatCannotBeReadIsLeftOutAndNeverItsSeat() throws {
        for odd in [#""yes""#, "7", "null", "[]", #"{"id":4,"name":"Stalls D"}"#, #"{"id":"s"}"#] {
            let text = #"{"id":"a","label":"A-1","suite":"# + odd + "}"
            let seat = try JSONDecoder().decode(SelectedSeat.self, from: Data(text.utf8))
            XCTAssertEqual(seat.label, "A-1", odd)
            XCTAssertNil(seat.suite, odd)
        }
        let uncounted = #"{"id":"a","label":"A-1","suite":{"id":"s","name":"S","seats":"many"}}"#
        XCTAssertEqual(
            try JSONDecoder().decode(SelectedSeat.self, from: Data(uncounted.utf8)).suite,
            SeatLayerPickerSeatSuite(id: "s", name: "S", seats: 0)
        )

        let suites = decodeSeatLayerPickerSuites([
            "suite",
            ["id": "nameless"],
            ["id": "a", "name": "A", "guests": .double(1e300), "price": .int(-1), "labels": ["1", 2, "3"]],
            ["id": "a", "name": "A again"],
            ["id": "b", "name": "B", "price": "free", "placeText": .null, "guestsText": 4],
        ])
        XCTAssertEqual(suites.map(\.name), ["A", "B"])
        XCTAssertEqual(suites[0].guests, 2, "the seats stand in for a count that is no number")
        XCTAssertNil(suites[0].price)
        XCTAssertNil(suites[1].price)
        XCTAssertNil(suites[1].placeText)
        XCTAssertEqual(suites[1].detail, "")
        XCTAssertEqual(decodeSeatLayerPickerSuites(nil), [])
        XCTAssertEqual(decodeSeatLayerPickerSuites("suites"), [])
    }

    func testAPageWithoutSuitesKeepsItsOwnCountAndTotal() throws {
        let controller = pickerController()
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: page(revision: 1, selected: ["A-1", "A-2"]))
        // One card for each seat, the newest first.
        XCTAssertEqual(presentation.pendingSeat?.label, "A-2")
        presentation.confirmPending()
        XCTAssertEqual(presentation.pendingSeat?.label, "A-1")
        presentation.confirmPending()

        XCTAssertEqual(controller.snapshot?.suites, [])
        XCTAssertNil(presentation.confirmedCountText)
        XCTAssertEqual(presentation.confirmedTicketCount, 2)
        XCTAssertEqual(presentation.confirmedCartTotals.total, 80)
        let snapshot = try XCTUnwrap(controller.snapshot)
        XCTAssertEqual(seatLayerPickerTicketsTowardLimit(snapshot), 2)
        XCTAssertEqual(
            seatLayerPickerCartRows(snapshot.cartLines, suites: snapshot.suites).map(\.id),
            seatLayerPickerCartRowIdentities(snapshot.cartLines)
        )
    }

    // MARK: - One question

    func testOneTapOnASuiteAsksOnceAndNothingOfItIsInTheCartBefore() throws {
        let controller = pickerController()
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        var added: [String] = []
        presentation.seatSelections.sink { added.append($0.label) }.store(in: &cancellables)

        controller.accept(snapshot: page(revision: 1, selected: stallsDSeats, countText: countText))
        XCTAssertEqual(presentation.pendingSeat?.label, "D-1", "the first of the suite's new seats")
        XCTAssertTrue(presentation.confirmedCartLines.isEmpty)
        XCTAssertEqual(presentation.confirmedTicketCount, 0)
        XCTAssertEqual(presentation.confirmedCartTotal, 0)
        XCTAssertNil(presentation.confirmedCountText)
        XCTAssertFalse(presentation.canCheckout)

        presentation.confirmPending()
        XCTAssertNil(presentation.pendingSeat, "one answer is for the whole suite")
        XCTAssertEqual(added, ["D-1"])
        XCTAssertEqual(presentation.selectionFlight?.label, "Stalls D")
        XCTAssertEqual(presentation.confirmedCartLines.count, 8)
        XCTAssertEqual(presentation.confirmedCartTotals.total, 600)
        XCTAssertEqual(presentation.confirmedCartTotals.currency, "EUR")
        XCTAssertEqual(presentation.confirmedCountText, "1 suite · 8 guests")
        XCTAssertTrue(presentation.canCheckout)

        controller.accept(snapshot: page(revision: 2, selected: stallsDSeats, countText: countText))
        XCTAssertNil(presentation.pendingSeat)
    }

    func testASuiteAskedAboutLeavesTheRestOfTheCartAsItWas() {
        let controller = pickerController()
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: page(revision: 1, selected: ["A-1"]))
        presentation.confirmPending()

        controller.accept(snapshot: page(
            revision: 2,
            selected: ["A-1"] + stallsDSeats,
            countText: "1 suite · 8 guests, 1 ticket"
        ))
        XCTAssertEqual(presentation.pendingSeat?.label, "D-1")
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])
        XCTAssertEqual(presentation.confirmedCartTotals.total, 40)
        XCTAssertEqual(presentation.confirmedCartTotals.currency, "EUR")
        XCTAssertNil(presentation.confirmedCountText, "the cart had no words of the page before")

        presentation.confirmPending()
        XCTAssertEqual(presentation.confirmedCartTotals.total, 640)
        XCTAssertEqual(presentation.confirmedCountText, "1 suite · 8 guests, 1 ticket")
    }

    func testTheCountStaysWhatItWasWhileACardAsksAboutSomethingNew() async {
        let controller = pickerController()
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: page(revision: 1, selected: stallsDSeats, countText: countText))
        presentation.confirmPending()

        for revision in 2...3 {
            controller.accept(snapshot: page(
                revision: revision,
                selected: stallsDSeats + ["A-1"],
                countText: "1 suite · 8 guests, 1 ticket"
            ))
            XCTAssertEqual(presentation.pendingSeat?.label, "A-1")
            XCTAssertEqual(presentation.confirmedCountText, "1 suite · 8 guests")
            XCTAssertEqual(presentation.confirmedCartTotals.total, 600)
        }
        let confirmed = await presentation.confirmPending(tierId: nil)
        XCTAssertTrue(confirmed)
        XCTAssertEqual(presentation.confirmedCountText, "1 suite · 8 guests, 1 ticket")
    }

    func testCancelGivesBackTheSuiteWithOneCommandForOneSeat() async {
        let transport = PickerPageTransport()
        let controller = pickerController(transport: transport)
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: page(revision: 1, selected: stallsDSeats, countText: countText))

        let cancelled = await presentation.cancelPending()
        XCTAssertTrue(cancelled)
        let calls = await transport.calls
        XCTAssertEqual(calls, [.init(name: "picker.deselectObjects", payload: ["objects": ["D-1"]])])
        // The page's next snapshot has not come yet: its seven other seats are
        // no new questions.
        XCTAssertNil(presentation.pendingSeat)

        controller.accept(snapshot: page(revision: 2, selected: []))
        controller.accept(snapshot: page(revision: 3, selected: stallsDSeats, countText: countText))
        XCTAssertEqual(presentation.pendingSeat?.label, "D-1", "a new tap is a new question")
    }

    func testATapOnAnySeatOfAChosenSuiteAsksToRemoveAllOfIt() async throws {
        let transport = PickerPageTransport()
        let controller = pickerController(transport: transport)
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: page(revision: 1, selected: stallsDSeats, countText: countText))
        presentation.confirmPending()

        let tapped = try XCTUnwrap(controller.snapshot?.selection.first { $0.label == "E-2" })
        controller.accept(seatRetap: tapped)
        XCTAssertEqual(presentation.candidateSeat?.label, "E-2")
        XCTAssertEqual(presentation.cardIntent, .remove)
        XCTAssertEqual(presentation.confirmedCartLines.count, 8, "it is still in the cart")

        try await presentation.removeCartLine(tapped.label)
        let calls = await transport.calls
        XCTAssertEqual(calls, [.init(name: "picker.removeCartLine", payload: ["label": "E-2"])])
    }

    func testAHeldSuiteLeavesItsHoldWhenItsCardIsAnswered() async throws {
        let transport = PickerPageTransport()
        let controller = pickerController(transport: transport)
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: page(revision: 1, selected: stallsDSeats, countText: countText))
        presentation.confirmPending()
        controller.accept(snapshot: page(
            revision: 2,
            selected: stallsDSeats,
            countText: countText,
            hold: ["active": true, "expiresAt": 1_900_000_000_000, "ownership": "picker"]
        ))

        let tapped = try XCTUnwrap(controller.snapshot?.selection.first { $0.label == "E-2" })
        controller.accept(seatRetap: tapped)
        XCTAssertEqual(presentation.cardIntent, .remove)
        try await presentation.removeCartLine(tapped.label)
        // Deselecting would leave the seats held, and paid for at checkout.
        let calls = await transport.calls
        XCTAssertEqual(calls, [.init(name: "picker.removeCartLine", payload: ["label": "E-2"])])
    }

    func testASuiteHasNoTicketTypeToChoose() async {
        let transport = PickerPageTransport()
        let controller = pickerController(transport: transport)
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: page(
            revision: 1,
            selected: stallsDSeats,
            seatAdditions: ["tiers": [
                ["id": "adult", "name": "Adult", "price": 75],
                ["id": "child", "name": "Child", "price": 50],
            ]]
        ))
        presentation.choosePendingTier("child")
        XCTAssertNil(presentation.pendingTierId)
        let confirmed = await presentation.confirmPending(tierId: "child")
        XCTAssertTrue(confirmed)
        let calls = await transport.calls
        XCTAssertEqual(calls, [])
    }

    // MARK: - The cart

    func testASuiteThePageHasNotDescribedSaysHowManyGuestsItHas() {
        let named = SeatLayerPickerSuite(id: "stalls-3", name: "Stalls D", guests: 8)
        XCTAssertEqual(cartText(of: named), SeatLayerPickerCartCardText(
            name: "Stalls D", facts: [SeatLayerPickerCartFact(word: "Guests 8")]
        ))
        let told = SeatLayerPickerSuite(
            id: "stalls-3", name: "Stalls D", guests: 8, guestsText: "8 guests", kindText: "Whole suite"
        )
        XCTAssertEqual(cartText(of: told).line, "8 guests · Whole suite")
    }

    private func cartText(of suite: SeatLayerPickerSuite) -> SeatLayerPickerCartCardText {
        seatLayerPickerCartCardText(
            line: SeatLayerPickerCartLine(
                lineKey: "suite:stalls-3",
                label: "D-1",
                displayLabel: nil,
                displayType: nil,
                objectId: "D-1",
                objectType: "seat",
                categoryKey: "stalls",
                tierId: nil,
                tierName: nil,
                unitPrice: 80,
                currency: "EUR",
                quantity: 1,
                seatId: "D-1",
                sectionLabel: "Stalls",
                rowLabel: "D",
                seatNumber: "1"
            ),
            seat: nil,
            suite: suite,
            sectionCode: nil,
            categoryLabel: "Stalls",
            tierChoices: 0,
            strings: strings
        )
    }

    func testTheCartGivesASuiteBackWithOneRemoval() async throws {
        let transport = PickerPageTransport()
        let controller = pickerController(transport: transport)
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: page(revision: 1, selected: stallsDSeats + ["A-1"]))
        presentation.confirmPending()
        presentation.confirmPending()
        XCTAssertNil(presentation.pendingSeat)

        try await presentation.removeCartLines(stallsDSeats)
        var calls = await transport.calls
        XCTAssertEqual(calls, [.init(name: "picker.removeCartLine", payload: ["label": "D-1"])])

        // Its undo chooses it again the same way.
        controller.accept(snapshot: page(revision: 2, selected: ["A-1"]))
        let undone = try await presentation.undoRemoval()
        XCTAssertTrue(undone)
        calls = await transport.calls
        XCTAssertEqual(calls.last, .init(name: "picker.selectObjects", payload: ["objects": ["D-1"]]))
        XCTAssertEqual(calls.count, 2)
    }

    func testARefusedRemovalNamesTheSuite() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "conflict", message: "conflict"))
        let controller = pickerController(
            transport: PickerPageTransport(refusals: ["picker.removeCartLine": refusal])
        )
        controller.accept(snapshot: page(revision: 1, selected: stallsDSeats))
        _ = try? await controller.removeCartLine(label: "D-3")
        XCTAssertEqual(controller.failure(for: refusal)?.label, "Stalls D")
    }

    func testARefusalNamesTheSuiteOnceAndNotItsSeats() async throws {
        let taken: [JSONValue] = [["label": "D-1"], ["label": "D-2"], ["label": "D-3"], ["label": "D-4"]]
        let refusal = SeatLayerError.bridge(.init(
            code: "conflict",
            message: "conflict",
            details: ["conflicts": .array(taken)]
        ))
        let controller = pickerController(
            transport: PickerPageTransport(refusals: ["picker.selectObjects": refusal])
        )
        controller.accept(snapshot: page(revision: 1, selected: stallsDSeats))
        _ = try? await controller.selectObjects(["D-1"])
        let words = seatLayerPickerErrorWords(
            refusal,
            failure: controller.failure(for: refusal),
            strings: strings
        )
        XCTAssertEqual(words.message, "Stalls D is no longer available. Choose another seat.")
        XCTAssertEqual(
            seatLayerPickerNamesWithSuites(["A-1", "D-1", "D-2"], suites: ["D-1": "S", "D-2": "S"]),
            ["A-1", "S"]
        )
        XCTAssertEqual(seatLayerPickerNamesWithSuites(["A-1", "A-1"], suites: [:]), ["A-1", "A-1"])
    }

    func testASuiteIsOneCardWhereItsFirstLineStood() throws {
        let snapshot = try decoded(page(
            revision: 1,
            selected: ["A-1", "D-1", "D-2", "A-2", "D-3", "D-4", "E-1", "E-2", "E-3", "E-4"]
        ))
        let rows = seatLayerPickerCartRows(snapshot.cartLines, suites: snapshot.suites)
        XCTAssertEqual(rows.map(\.id), ["seat:id-A-1", "suite:stalls-3", "seat:id-A-2"])
        XCTAssertEqual(rows[1].line.label, "D-1")
        XCTAssertEqual(rows[1].suite?.price, 600)
        XCTAssertEqual(rows[1].suite?.detail, "8 guests · Whole suite")
        XCTAssertNil(rows[0].suite)
        XCTAssertEqual(
            seatLayerPickerCartSeatsLine(snapshot.cartLines) { _ in "Row" },
            "Arena A-1, Stalls D, Arena A-2"
        )
        XCTAssertEqual(
            seatLayerPickerCartSeatsLine(snapshot.cartLines.filter { $0.suite != nil }) { _ in "Row" },
            "Stalls D"
        )
    }

    func testTheTotalHasThePageOwnPriceForASuite() throws {
        guard case .object(var dearer) = stallsD else { return XCTFail("the suite is an object") }
        dearer["price"] = 650
        let snapshot = try decoded(page(
            revision: 1,
            selected: stallsDSeats + ["A-1"],
            suites: [.object(dearer)]
        ))
        let totals = seatLayerPickerCartTotals(snapshot.cartLines, suites: snapshot.suites)
        XCTAssertEqual(totals.total, 690, "never the sum of its lines")
        XCTAssertEqual(totals.quantity, 9)
        XCTAssertEqual(totals.currency, "EUR")
    }

    func testASuiteThePageHasNotDescribedYetShowsItsNameAndNoPrice() throws {
        let snapshot = try decoded(page(revision: 1, selected: stallsDSeats + ["A-1"], suites: []))
        let suite = try XCTUnwrap(snapshot.suite(of: snapshot.selection[0]))
        XCTAssertEqual(suite.name, "Stalls D")
        XCTAssertEqual(suite.guests, 8)
        XCTAssertNil(suite.price)
        XCTAssertEqual(seatLayerPickerSuiteNotes(suite), [])
        XCTAssertEqual(
            seatLayerPickerCardPrimaryWords(
                snapshot.selection[0], suite: suite, question: .add, strings: strings
            ),
            "Add seat"
        )
        XCTAssertEqual(
            seatLayerPickerCartRows(snapshot.cartLines, suites: snapshot.suites).map(\.id),
            ["suite:stalls-3", "seat:id-A-1"]
        )

        // The page's total is the cart's when the cart is whole; without it
        // the picker prints none.
        let whole = seatLayerPickerCartTotals(snapshot.cartLines, suites: [], pageTotal: 640)
        XCTAssertEqual(whole.total, 640)
        XCTAssertEqual(whole.currency, "EUR")
        XCTAssertNil(seatLayerPickerCartTotals(snapshot.cartLines, suites: []).currency)
    }

    func testALineIsNamedByItsSeatOrByItsSection() throws {
        var bySeat = page(revision: 1, selected: ["D-1"])
        bySeat = replacingItems(in: bySeat, with: [["label": "D-1", "unitPrice": 75]])
        XCTAssertEqual(try decoded(bySeat).cartLines.first?.suiteId, "stalls-3")

        let byId = replacingItems(in: page(revision: 1, selected: []), with: [
            ["label": "D-1", "suiteId": "stalls-3", "sectionLabel": "Stalls D", "suite": 7],
        ])
        XCTAssertEqual(
            try decoded(byId).cartLines.first?.suite,
            SeatLayerPickerSeatSuite(id: "stalls-3", name: "Stalls D", seats: 0)
        )
    }

    private func replacingItems(in page: JSONValue, with items: [JSONValue]) -> JSONValue {
        guard case .object(var root) = page else { return page }
        root["cart"] = ["currency": "EUR", "items": .array(items)]
        return .object(root)
    }

    // MARK: - Counting

    func testALimitCountsASuiteAsOneTicket() throws {
        let snapshot = try decoded(page(revision: 1, selected: stallsDSeats + ["A-1"]))
        XCTAssertEqual(snapshot.ticketCount, 9)
        XCTAssertEqual(seatLayerPickerTicketsTowardLimit(snapshot), 2)
        XCTAssertEqual(
            seatLayerStandingAmounts(GAArea(id: "ga", available: 99), snapshot: snapshot),
            SeatLayerStandingAmounts(minimum: 1, maximum: 8)
        )
    }

    /// While a hold stands the page's cart is the hold's, and a suite chosen
    /// since is in the selection alone.
    func testASuiteChosenSinceTheHoldIsOneMoreToSecure() {
        let controller = pickerController()
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        let hold: JSONValue = ["active": true, "ownership": "picker"]
        controller.accept(snapshot: page(revision: 1, selected: ["A-1"], hold: hold))
        XCTAssertNil(presentation.pendingSeat)

        controller.accept(snapshot: page(
            revision: 2, selected: ["A-1"] + stallsDSeats, carted: ["A-1"], hold: hold
        ))
        XCTAssertEqual(presentation.pendingSeat?.label, "D-1")
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])
        XCTAssertEqual(presentation.pendingCount, 1)
        XCTAssertEqual(controller.snapshot?.cartTotal, 640)

        presentation.confirmPending()
        XCTAssertNil(presentation.pendingSeat)
        XCTAssertEqual(presentation.confirmedCartTotals.total, 640)
    }

    // MARK: - The card's words

    func testTheCardSaysTheSuiteAndNeverOneSeatOfIt() throws {
        let snapshot = try decoded(page(revision: 1, selected: stallsDSeats))
        let seat = snapshot.selection[0]
        let suite = try XCTUnwrap(snapshot.suite(of: seat))
        XCTAssertEqual(
            seatLayerPickerSeatPlace(seat, suite: suite, strings: strings, sectionCode: nil).section,
            "Stalls D"
        )
        XCTAssertEqual(
            seatLayerPickerSeatPlace(seat, suite: suite, strings: strings, sectionCode: nil).facts,
            ["8 guests"]
        )
        let notes = seatLayerPickerSuiteNotes(suite)
        XCTAssertEqual(notes.map(\.title), ["Rows D–E, seats 1–4", "Private bar and parking"])
        XCTAssertEqual(notes.map(\.iconKey), ["", ""])
        XCTAssertEqual(
            seatLayerPickerCardPrimaryWords(seat, suite: suite, question: .add, strings: strings),
            "Add suite"
        )
        XCTAssertEqual(
            seatLayerPickerCardPrimaryWords(seat, suite: suite, question: .remove, strings: strings),
            "Remove suite"
        )
        XCTAssertEqual(
            seatLayerPickerCardPrimaryWords(seat, suite: nil, question: .remove, strings: strings),
            "Remove seat"
        )
    }

    // MARK: - The handoff

    func testTheHandoffKeepsALinePerSeatEachWithItsSuite() throws {
        let items = (stallsDSeats + ["A-1"]).map { label -> JSONValue in
            var line = fields(label)
            line["unitPrice"] = stallsDSeats.contains(label) ? 180 : 40
            line["quantity"] = 1
            return .object(line)
        }
        let handoff = try XCTUnwrap(decodeSeatLayerPickerCheckoutHandoff([
            "holdId": "h_1",
            "expiresAt": 1_798_039_856_519,
            "currency": "EUR",
            "total": 1480,
            "lineItems": .array(items),
        ]))
        XCTAssertEqual(handoff.lineItems.count, 9)
        XCTAssertEqual(
            handoff.lineItems.first?.suite,
            SeatLayerPickerSeatSuite(id: "stalls-3", name: "Stalls D", seats: 8)
        )
        XCTAssertNil(handoff.lineItems.last?.suite)
        XCTAssertEqual(handoff.total, 1480)
        XCTAssertEqual(seatLayerPickerBookedNames(handoff.lineItems), ["Stalls D", "A-1"])
    }
}
