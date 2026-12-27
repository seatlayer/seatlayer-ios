import Combine
import XCTest
@testable import SeatLayer

/// The presses on the map that nothing can come of: seats while sales are closed,
/// and standing areas that have nothing for this order.
@MainActor
final class PickerRefusedPressTests: XCTestCase {
    private let strings = SeatLayerPickerStrings()

    // MARK: - While sales are closed

    /// The page has selected the seat by then. No card asks about it, no cart
    /// counts it, and the page is told to let it go.
    func testAPressWhileSalesAreClosedIsGivenBack() async throws {
        for confirms in [true, false] {
            for hold in [nil, "picker", "host"] as [String?] {
                let picker = self.picker(confirms: confirms)
                picker.say(page(["A-1"], hold: hold, held: hold == nil ? [] : ["A-1"], closed: true))
                await picker.after(page(["A-1"], hold: hold, held: hold == nil ? [] : ["A-1"], closed: true))
                picker.say(page(["A-1", "A-2"], hold: hold, held: hold == nil ? [] : ["A-1"], closed: true))

                let presentation = picker.presentation
                XCTAssertNil(presentation.pendingSeat)
                XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])
                XCTAssertEqual(presentation.confirmedTicketCount, 1)
                XCTAssertEqual(presentation.pendingCount, 0)
                XCTAssertEqual(picker.refused(), [.salesClosed], "once for each press")
                // A second press, before the page has answered, asks nothing.
                presentation.acceptRetap(try seat(presentation, "A-2"))
                XCTAssertNil(presentation.candidateSeat)

                await picker.settle()
                let given = await picker.given()
                XCTAssertEqual(given, [["A-2"]])
                XCTAssertTrue(presentation.returningSeats.isEmpty)
                XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])

                // What the cart has can still leave it.
                presentation.acceptRetap(try seat(presentation, "A-1"))
                XCTAssertEqual(presentation.cardIntent, .remove)
            }
        }
    }

    func testATableIsGivenBackWhoeverAsksForItsGuests() async {
        for asker in [SeatLayerPickerTableAsker.card, .prompt, .app] {
            let picker = self.picker()
            picker.presentation.letTablesBeAsked(by: asker)
            picker.say(page([], closed: true))
            await picker.after(page([], closed: true))
            picker.say(page(["V6"], closed: true, tables: true))
            XCTAssertNil(picker.presentation.pendingTable)
            XCTAssertNil(picker.presentation.pendingSeat)
            XCTAssertNil(picker.presentation.activePrompt)
            XCTAssertTrue(picker.presentation.confirmedCartLines.isEmpty)
            await picker.settle()
            let given = await picker.given()
            XCTAssertEqual(given, [["V6"]])
        }
    }

    /// A seat whose card was up when sales closed was never agreed to. The message
    /// that sales have closed is said without a press.
    func testAnOpenQuestionGoesWithTheSaleAndTheCartStays() async throws {
        let picker = self.picker()
        picker.say(page(["A-1"]))
        picker.presentation.confirmPending()
        picker.say(page(["A-1", "A-2"]))
        XCTAssertEqual(picker.presentation.pendingSeat?.label, "A-2")
        await picker.after(page(["A-1"], closed: true))
        picker.say(page(["A-1", "A-2"], closed: true))
        XCTAssertNil(picker.presentation.pendingSeat)
        XCTAssertEqual(picker.presentation.confirmedCartLines.map(\.label), ["A-1"])
        XCTAssertEqual(picker.refused(), [])
        await picker.settle()
        let given = await picker.given()
        XCTAssertEqual(given, [["A-2"]])
    }

    /// An answer that is on its way stands. Where the page then refuses it, the
    /// question is over as well.
    func testAnAnswerOnItsWayStandsWhenSalesClose() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "sales_closed", message: "ended"))
        for refuses in [false, true] {
            let picker = self.picker(refusals: refuses ? ["picker.setTableQuantity": refusal] : [:])
            let presentation = picker.presentation
            presentation.letTablesBeAsked(by: .card)
            picker.say(page(["V6"], tables: true))
            async let answer = presentation.addPending(tierId: nil)
            while !presentation.actionInFlight { await Task.yield() }
            await picker.after(page([], closed: true))
            picker.say(page(["V6"], closed: true, tables: true))
            XCTAssertEqual(presentation.pendingSeat?.label, "V6")
            let taken = await answer
            XCTAssertEqual(taken == nil, refuses)
            XCTAssertNil(presentation.pendingSeat)
            await picker.settle()
            let given = await picker.given()
            XCTAssertEqual(given, refuses ? [["V6"]] : [])
            XCTAssertEqual(presentation.confirmedCartLines.map(\.label), refuses ? [] : ["V6"])
        }
    }

    /// Seats that nobody pressed: those of a session that comes back, and those the
    /// app chooses.
    func testWhatWasChosenWithoutAPressStays() async throws {
        let resumed = picker()
        resumed.say(page(["A-1", "A-2"], closed: true))
        XCTAssertNil(resumed.presentation.pendingSeat)
        XCTAssertEqual(resumed.presentation.confirmedCartLines.count, 2)

        let chosen = picker()
        chosen.say(page([], closed: true))
        await chosen.after(page(["A-1"], closed: true))
        _ = try await chosen.controller.selectObjects(["A-1"])
        await chosen.settle()
        XCTAssertEqual(chosen.presentation.confirmedCartLines.map(\.label), ["A-1"])
        XCTAssertEqual(chosen.refused(), [])
        let given = await chosen.given()
        XCTAssertEqual(given, [])
    }

    /// A seat that the page has kept all the same is in the cart, and leaves it by
    /// its ×.
    func testASeatThePageKeepsIsShown() async {
        let refusal = SeatLayerError.bridge(.init(code: "conflict", message: "no"))
        let picker = self.picker(refusals: ["picker.deselectObjects": refusal])
        picker.say(page([], closed: true))
        picker.say(page(["A-1"], closed: true))
        XCTAssertTrue(picker.presentation.confirmedCartLines.isEmpty)
        await picker.settle()
        XCTAssertTrue(picker.presentation.returningSeats.isEmpty)
        XCTAssertEqual(picker.presentation.confirmedCartLines.map(\.label), ["A-1"])
        XCTAssertEqual(picker.controller.lastError?.code, "conflict")
    }

    /// Before the event's sale opens its waiting line speaks, and choosing works as
    /// on any event.
    func testAnEventThatWaitsToOpenTakesPresses() throws {
        let transport = Page()
        let controller = PickerPage.controller(
            transport: transport, capabilities: [seatLayerWaitingLineCapability], commands: []
        )
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        let line = try PickerPage.json(PickerPage.lineBeforeOpening)
        controller.accept(snapshot: page([], closed: true, line: line).at(1))
        XCTAssertTrue(controller.lineShape.speaks)
        controller.accept(snapshot: page(["A-1"], closed: true, line: line).at(2))
        XCTAssertEqual(presentation.pendingSeat?.label, "A-1")
    }

    // MARK: - Standing areas

    func testWhyAStandingAreaHasNothingForThisOrder() throws {
        func why(
            _ area: GAArea, _ inCart: Int = 0, hold: String? = nil, closed: Bool = false,
            wheelchair: Bool = false, handedOff: Bool = false
        ) throws -> SeatLayerPickerRefusedPress? {
            seatLayerPickerAreaRefusal(
                area,
                snapshot: try XCTUnwrap(decodeSeatLayerPickerSnapshot(
                    page([], hold: hold, tickets: inCart, wheelchair: wheelchair).at(1)
                )),
                salesClosed: closed,
                hasHandoff: handedOff
            )
        }
        let lawn = GAArea(id: "lawn", available: 40)
        let full = GAArea(id: "full", available: 0)
        let box = GAArea(id: "box", capacity: 6, available: 6, bookingMode: "whole")
        let party = GAArea(id: "party", available: 1, bookingMode: "variable", minOccupancy: 4, maxOccupancy: 8)
        XCTAssertNil(try why(lawn))
        XCTAssertEqual(try why(full), .soldOut)
        XCTAssertEqual(try why(party), .soldOut, "fewer places than the least party")
        XCTAssertEqual(try why(lawn, wheelchair: true), .soldOut)
        XCTAssertEqual(try why(lawn, 10), .orderLimit(10))
        XCTAssertNil(try why(box, 4))
        XCTAssertEqual(try why(box, 5), .orderLimit(10), "sold whole, and five are left")
        XCTAssertNil(try why(lawn, hold: "picker"))
        XCTAssertEqual(try why(lawn, hold: "host"), .onHold(.alreadyHeld))
        XCTAssertEqual(try why(lawn, hold: "host", handedOff: true), .onHold(.inCheckout))
        XCTAssertEqual(try why(full, closed: true), .salesClosed)
    }

    func testEachReasonHasThePickersOwnWords() {
        XCTAssertEqual(SeatLayerPickerRefusedPress.salesClosed.words(strings), strings.text(.salesClosedToast))
        XCTAssertEqual(SeatLayerPickerRefusedPress.soldOut.words(strings), strings.text(.soldOutTitle))
        XCTAssertEqual(
            SeatLayerPickerRefusedPress.orderLimit(10).words(strings),
            "You can select up to 10 tickets for this order."
        )
        XCTAssertEqual(
            SeatLayerPickerRefusedPress.onHold(.inCheckout).words(strings),
            strings.text(.holdInCheckoutTitle)
        )
    }

    func testAPressOnAnAreaWithNothingToSellLeavesNoQuestionOpen() {
        let picker = self.picker()
        picker.presentation.giveBackFullAreas(true)
        picker.say(page([]))
        picker.controller.accept(generalAdmissionCandidate: GAArea(id: "full", available: 0))
        XCTAssertNil(picker.controller.generalAdmissionCandidate)
        XCTAssertNil(picker.presentation.activePrompt)
        XCTAssertEqual(picker.refused(), [.soldOut])

        picker.controller.accept(generalAdmissionCandidate: GAArea(id: "lawn", available: 4))
        XCTAssertEqual(picker.presentation.activePrompt?.id, "area:lawn")
        // It stays for its answer, also when the last places go meanwhile.
        picker.say(page([], tickets: 10))
        XCTAssertEqual(picker.presentation.activePrompt?.id, "area:lawn")
        XCTAssertEqual(picker.refused(), [.soldOut])
    }

    /// A part of the app's own hears of every area while the event is on sale, as
    /// it always did.
    func testAnAppThatAsksForThePlacesHearsOfAFullAreaToo() {
        let picker = self.picker()
        picker.say(page([]))
        picker.controller.accept(generalAdmissionCandidate: GAArea(id: "full", available: 0))
        XCTAssertEqual(picker.presentation.activePrompt?.id, "area:full")
        picker.say(page([], closed: true))
        picker.controller.accept(generalAdmissionCandidate: GAArea(id: "lawn", available: 4))
        XCTAssertNil(picker.controller.generalAdmissionCandidate)
        XCTAssertEqual(picker.refused(), [.salesClosed])
    }

    // MARK: - Fixtures

    /// What the page says, without its revision.
    private struct Words {
        var fields: [String: JSONValue]
        let line: JSONValue?
        let closed: Bool
        let hold: JSONValue

        func at(_ revision: Int) -> JSONValue {
            PickerPage.snapshot(
                revision: revision, line: line, salesClosed: closed, hold: hold, additions: fields
            )
        }
    }

    /// Answers a command with the page as it is after it.
    private actor Page: SeatLayerPickerCommandTransport {
        private(set) var given: [[String]] = []
        private var answers: [JSONValue] = []
        private let refusals: [String: SeatLayerError]

        init(refusals: [String: SeatLayerError] = [:]) { self.refusals = refusals }

        func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
            if name == "picker.deselectObjects" {
                given.append(payload?["objects"]?.arrayValue?.compactMap(\.stringValue) ?? [])
            }
            try await Task.sleep(nanoseconds: 20_000_000)
            if let refusal = refusals[name] { throw refusal }
            guard name != "picker.setTableQuantity", !answers.isEmpty else { return [:] }
            return ["snapshot": answers.removeFirst()]
        }

        func answer(_ snapshot: JSONValue) { answers.append(snapshot) }
    }

    @MainActor
    private final class Picker {
        let transport: Page
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        private var revision = 0
        private var presses: [SeatLayerPickerRefusedPress] = []
        private var watch: AnyCancellable?

        init(transport: Page, confirms: Bool) {
            self.transport = transport
            controller = PickerPage.controller(
                transport: transport,
                capabilities: ["table-quantity-v1"],
                commands: ["picker.setTableQuantity", "picker.deselectObjects", "picker.selectObjects"]
            )
            presentation = SeatLayerPickerPresentationModel(
                controller: controller, options: .init(confirmSelection: confirms)
            )
            watch = presentation.refusedPresses.sink { [weak self] in self?.presses.append($0) }
        }

        func say(_ words: Words) {
            revision += 1
            controller.accept(snapshot: words.at(revision))
        }

        /// The page once it has done the next command that it does not refuse.
        func after(_ words: Words) async {
            await transport.answer(words.at(revision + 100))
        }

        func refused() -> [SeatLayerPickerRefusedPress] { presses }
        func given() async -> [[String]] { await transport.given }

        /// Waits until nothing is on its way back.
        func settle() async {
            for _ in 0..<200 where !presentation.returningSeats.isEmpty {
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
        }
    }

    private func picker(
        confirms: Bool = true, refusals: [String: SeatLayerError] = [:]
    ) -> Picker {
        Picker(transport: Page(refusals: refusals), confirms: confirms)
    }

    private func seat(
        _ presentation: SeatLayerPickerPresentationModel, _ label: String
    ) throws -> SelectedSeat {
        try XCTUnwrap(presentation.controller.snapshot?.selection.first { $0.label == label })
    }

    /// The page with `labels` selected, those in `held` on its hold, and `tickets`
    /// of something else in the order.
    private func page(
        _ labels: [String],
        hold: String? = nil,
        held: [String] = [],
        closed: Bool = false,
        tables: Bool = false,
        tickets: Int = 0,
        wheelchair: Bool = false,
        line: JSONValue? = nil
    ) -> Words {
        let seats: [JSONValue] = labels.map { label in
            var seat: [String: JSONValue] = [
                "id": .string("id-" + label), "label": .string(label), "categoryKey": "standard",
                "price": 25, "currency": "EUR", "objectType": tables ? "table" : "seat",
            ]
            if tables {
                seat.merge([
                    "bookingMode": "variable", "minOccupancy": 2, "maxOccupancy": 6, "quantity": 2,
                ]) { $1 }
            }
            return .object(seat)
        }
        let items: [JSONValue] = labels.map { label in
            [
                "lineKey": .string(label), "label": .string(label), "objectId": .string(label),
                "seatId": .string("id-" + label), "objectType": tables ? "table" : "seat",
                "categoryKey": "standard", "unitPrice": 25, "currency": "EUR", "quantity": 1,
                "held": .bool(held.contains(label)),
            ]
        }
        return Words(
            fields: [
                "selection": ["maxSelection": 10, "seats": .array(seats)],
                "cart": [
                    "currency": "EUR", "quantity": .int(labels.count + tickets),
                    "total": .int(labels.count * 25), "items": .array(items),
                ],
                "map": ["accessibilityFilter": wheelchair ? ["wheelchair"] : []],
            ],
            line: line,
            closed: closed,
            hold: hold.map { ["active": true, "ownership": .string($0)] } ?? ["active": false]
        )
    }
}
