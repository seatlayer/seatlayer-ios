import Combine
import XCTest
@testable import SeatLayer

/// "Seats together": the seat card asks about a seat and the free ones beside
/// it, and one answer is the answer for all of them.
@MainActor
final class PickerSeatsTogetherTests: XCTestCase {
    private var cancellables: Set<AnyCancellable> = []

    // MARK: - What the page says

    func testReadsTheSeatsOfOneCard() throws {
        let snapshot = try XCTUnwrap(decodeSeatLayerPickerSnapshot(
            Row.chosen([3, 4, 5, 2], revision: 1, most: 6)
        ))
        XCTAssertEqual(
            snapshot.together,
            SeatLayerSeatsTogether(seatId: "s3", seatIds: ["s2", "s3", "s4", "s5"], most: 6)
        )
        let pressed = try XCTUnwrap(snapshot.selection.first { $0.id == "s3" })
        // The pressed one first, then the others as they stand in the row.
        XCTAssertEqual(snapshot.seatsTogether(with: pressed).map(\.id), ["s3", "s2", "s4", "s5"])
        let other = try XCTUnwrap(snapshot.selection.first { $0.id == "s4" })
        XCTAssertEqual(snapshot.seatsTogether(with: other).map(\.id), ["s4"])
    }

    func testAReportThatDoesNotNameItsOwnSeatIsNone() {
        for report: JSONValue in [
            .null,
            [:],
            ["seatId": "s3"],
            ["seatId": "", "seatIds": [""]],
            ["seatId": "s3", "seatIds": ["s4", "s5"], "most": 4],
        ] {
            XCTAssertNil(SeatLayerSeatsTogether(report))
        }
        // Without a limit there can be as many as there are.
        XCTAssertEqual(SeatLayerSeatsTogether(["seatId": "s3", "seatIds": ["s3", "s4"]])?.most, 2)
    }

    // MARK: - Asking for more and fewer

    func testTheCardOffersTheSeatsBesideThePressedOne() async throws {
        let picker = try await Picker(Row())
        XCTAssertEqual(picker.together, SeatLayerPickerTogetherCount(count: 1, most: 4))
        XCTAssertEqual(picker.names.title, "Row D, seat 3")

        await picker.ask(for: 2)
        await picker.ask(for: 3)
        let asked = await picker.row.asked
        XCTAssertEqual(asked, [1, 2, 3])
        XCTAssertEqual(picker.together?.count, 3)
        XCTAssertEqual(picker.names.title, "Row D, seats 3 to 5")
        XCTAssertEqual(
            picker.price, SeatLayerPickerSeatCardPrice(total: 180, each: 60, currency: "EUR")
        )
        // Still one question about one seat, and nothing is in the cart.
        XCTAssertEqual(picker.presentation.pendingSeat?.id, "s3")
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 0)
        XCTAssertEqual(picker.presentation.confirmedCartTotal, 0)
        XCTAssertTrue(picker.presentation.confirmedCartLines.isEmpty)
        XCTAssertFalse(picker.presentation.canCheckout)

        await picker.ask(for: 2)
        XCTAssertEqual(picker.names.title, "Row D, seats 3 and 4")
    }

    /// The number on the card is the one the buyer has pressed, also while the
    /// page still answers for an earlier one.
    func testTheNumberIsWhatTheBuyerPressedWhileThePageAnswers() async throws {
        let picker = try await Picker(Row())
        await picker.row.hold()
        let seat = try picker.seat
        picker.presentation.askSeatsTogether(seat, count: 2)
        picker.presentation.askSeatsTogether(seat, count: 3)
        XCTAssertEqual(picker.together?.count, 3)
        XCTAssertEqual(picker.names.title, "Row D, seat 3", "the seats are those the page has named")

        // The first answer is no reason to show its number.
        await picker.row.release(1)
        await picker.until { picker.presentation.seatsAskedAbout(with: seat).count == 2 }
        XCTAssertEqual(picker.together?.count, 3)

        await picker.row.release()
        await picker.until { picker.presentation.askedSeats == nil }
        XCTAssertEqual(picker.together?.count, 3)
        XCTAssertEqual(picker.names.title, "Row D, seats 3 to 5")
    }

    func testTheNumberStopsAtWhatTheRowHasAndAtOne() async throws {
        let picker = try await Picker(Row(most: 2))
        await picker.ask(for: 0)
        await picker.ask(for: 2)
        await picker.ask(for: 3)
        let asked = await picker.row.asked
        XCTAssertEqual(asked, [1, 2])
        let strings = SeatLayerPickerStrings()
        let row = try XCTUnwrap(picker.together).row(strings: strings)
        XCTAssertFalse(row.canTakeMore)
        XCTAssertTrue(row.canTakeFewer)
        XCTAssertFalse(SeatLayerPickerTogetherCount(count: 1, most: 2).row(strings: strings).canTakeFewer)
    }

    /// Presses that come quicker than the card is drawn again: each is a step
    /// from the number before it.
    func testQuickPressesAllCount() async throws {
        let picker = try await Picker(Row())
        await picker.row.hold()
        let seat = try picker.seat
        for _ in 0..<3 { picker.presentation.stepSeatsTogether(seat, by: 1) }
        XCTAssertEqual(picker.presentation.askedSeats, 4)
        await picker.row.release()
        await picker.presentation.askingForSeats?.value
        XCTAssertEqual(picker.names.title, "Row D, seats 2 to 5")

        for _ in 0..<2 { picker.presentation.stepSeatsTogether(seat, by: -1) }
        XCTAssertEqual(picker.presentation.askedSeats, 2)
        await picker.presentation.askingForSeats?.value
        XCTAssertEqual(picker.names.title, "Row D, seats 3 and 4")
    }

    func testAPressPastTheMostOrUnderOneAsksForNothing() async throws {
        let picker = try await Picker(Row(most: 2))
        let seat = try picker.seat
        picker.presentation.stepSeatsTogether(seat, by: -1)
        XCTAssertNil(picker.presentation.askingForSeats)
        for _ in 0..<3 { picker.presentation.stepSeatsTogether(seat, by: 1) }
        XCTAssertEqual(picker.presentation.askedSeats, 2)
        await picker.presentation.askingForSeats?.value
        picker.presentation.stepSeatsTogether(seat, by: 1)
        XCTAssertNil(picker.presentation.askedSeats)
        let asked = await picker.row.asked
        XCTAssertEqual(asked, [1, 2])
    }

    /// Without a request on its way a step counts from what the page has said
    /// last, also where that is another number than was asked for.
    func testAStepCountsFromWhatThePageSaidLast() async throws {
        let picker = try await Picker(Row())
        await picker.ask(for: 4)
        picker.controller.accept(snapshot: Row.chosen([3, 4], revision: 40, most: 4))
        let seat = try picker.seat
        picker.presentation.stepSeatsTogether(seat, by: 1)
        XCTAssertEqual(picker.presentation.askedSeats, 3)
        await picker.presentation.askingForSeats?.value
        let asked = await picker.row.asked
        XCTAssertEqual(asked, [1, 4, 3])
    }

    /// A seat that another buyer takes leaves the card: the page says so, and
    /// the card follows it.
    func testTheSeatsCanChangeWhileTheCardAsks() async throws {
        let picker = try await Picker(Row())
        await picker.ask(for: 3)
        picker.controller.accept(snapshot: Row.chosen([3, 2, 4], revision: 40, most: 3))
        XCTAssertEqual(picker.names.title, "Row D, seats 2 to 4")
        XCTAssertEqual(picker.together, SeatLayerPickerTogetherCount(count: 3, most: 3))
        XCTAssertEqual(picker.presentation.pendingSeat?.id, "s3")
    }

    // MARK: - One answer

    func testOneAnswerPutsAllOfThemInTheCart() async throws {
        let picker = try await Picker(Row())
        await picker.ask(for: 3)
        let taken = await picker.presentation.addPending(tierId: nil)
        XCTAssertEqual(taken?.map(\.label), ["D-3", "D-4", "D-5"])
        // The app is told of each, in the same order.
        XCTAssertEqual(picker.told, ["D-3", "D-4", "D-5"])
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 3)
        XCTAssertEqual(picker.presentation.confirmedCartTotal, 180)
        // None is asked about again, and none is given back.
        XCTAssertNil(picker.presentation.pendingSeat)
        await picker.controller.setSelectionFocus(nil)
        picker.controller.accept(snapshot: Row.chosen([3, 4, 5], revision: 40))
        XCTAssertNil(picker.presentation.pendingSeat)
        let given = await picker.row.calls.filter { $0.name == "picker.deselectObjects" }
        XCTAssertEqual(given, [])
    }

    /// A press on "+" and one on the button right after it.
    func testTheAnswerIsForTheSeatsThatWereAskedFor() async throws {
        let picker = try await Picker(Row())
        await picker.row.hold()
        let seat = try picker.seat
        picker.presentation.askSeatsTogether(seat, count: 2)
        picker.presentation.askSeatsTogether(seat, count: 3)
        let answer = Task { await picker.presentation.addPending(tierId: nil) }
        await picker.until { picker.presentation.actionInFlight }
        XCTAssertEqual(picker.told, [])
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 0)
        await picker.row.release()
        let taken = await answer.value
        XCTAssertEqual(taken?.map(\.label), ["D-3", "D-4", "D-5"])
        XCTAssertEqual(picker.told, ["D-3", "D-4", "D-5"])
    }

    /// The button says "Added" before the card goes. Meanwhile its seats are in
    /// the cart, and the ticket has not left the card.
    func testTheCardKeepsItsSeatsWhileItSaysThatTheyAreAdded() async throws {
        let picker = try await Picker(Row())
        await picker.ask(for: 2)
        _ = await picker.presentation.addPending(tierId: nil, keepsReceipt: true)
        XCTAssertEqual(picker.presentation.receipt?.seats.map(\.label), ["D-3", "D-4"])
        XCTAssertEqual(picker.presentation.receipt?.most, 4)
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 2)
        XCTAssertNil(picker.presentation.selectionFlight)

        picker.presentation.endReceipt(label: "2 tickets")
        XCTAssertNil(picker.presentation.receipt)
        XCTAssertEqual(picker.presentation.selectionFlight?.seatId, "s3")
        XCTAssertEqual(picker.presentation.selectionFlight?.label, "2 tickets")
    }

    /// One ticket type counts for all of them.
    func testTheTicketTypeIsForAllOfThem() async throws {
        let picker = try await Picker(Row(types: true))
        await picker.ask(for: 2)
        picker.presentation.choosePendingTier("child")
        XCTAssertEqual(
            picker.price, SeatLayerPickerSeatCardPrice(total: 60, each: 30, currency: "EUR")
        )
        let taken = await picker.presentation.addPending(tierId: picker.presentation.pendingTierId)
        let set = await picker.row.calls.filter { $0.name == "picker.setSeatTier" }
        XCTAssertEqual(set.map(\.payload), [["seatId": "s3", "tierId": "child"]])
        XCTAssertEqual(taken?.map(\.tierId), ["child", "child"])
        XCTAssertEqual(taken?.map(\.price), [30, 30])
    }

    func testATypeThePageRefusesLeavesTheCardOpen() async throws {
        let picker = try await Picker(Row(types: true, refusesTypes: true))
        await picker.ask(for: 2)
        picker.presentation.choosePendingTier("child")
        let taken = await picker.presentation.addPending(tierId: "child", keepsReceipt: true)
        XCTAssertNil(taken)
        XCTAssertNil(picker.presentation.receipt)
        XCTAssertEqual(picker.told, [])
        XCTAssertEqual(picker.presentation.pendingSeat?.id, "s3")
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 0)
    }

    // MARK: - Leaving the card

    func testClosingGivesThePressedSeatBackAndThePageTheOthers() async throws {
        let picker = try await Picker(Row())
        await picker.ask(for: 3)
        let left = await picker.presentation.cancelPending()
        XCTAssertTrue(left)
        let given = await picker.row.calls.filter { $0.name == "picker.deselectObjects" }
        XCTAssertEqual(given.map(\.payload), [["objects": ["D-3"]]])
        // The page's next snapshot has not come yet: the others are no new
        // questions.
        XCTAssertNil(picker.presentation.pendingSeat)
        XCTAssertEqual(picker.told, [])
        picker.controller.accept(snapshot: Row.chosen([], revision: 40))
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 0)

        // The next card starts with one seat again.
        picker.controller.accept(snapshot: Row.chosen([3], revision: 41, most: 4))
        XCTAssertEqual(picker.presentation.pendingSeat?.id, "s3")
        XCTAssertEqual(picker.together?.count, 1)
    }

    // MARK: - No such line

    func testASeatAloneInItsRowHasNoSuchLine() async throws {
        let picker = try await Picker(Row(most: 1))
        XCTAssertNotNil(picker.presentation.pendingSeat)
        XCTAssertNil(picker.together)
    }

    func testAPageThatCannotSeatThemTogetherIsNotAskedTo() async throws {
        let picker = try await Picker(Row(), capable: false)
        XCTAssertFalse(picker.controller.supportsSeatsTogether)
        XCTAssertNil(picker.together)
        let calls = await picker.row.calls
        XCTAssertEqual(calls.map(\.payload), [["seatId": "s3"]])
    }

    /// An app that leaves the line out names the seat without a number, and the
    /// page chooses none beside it.
    func testWithoutANumberThePageOnlyPaintsTheSeat() async throws {
        let picker = try await Picker(Row(), asks: false)
        XCTAssertTrue(picker.controller.supportsSeatsTogether)
        XCTAssertNil(picker.together)
        let calls = await picker.row.calls
        XCTAssertEqual(calls.map(\.payload), [["seatId": "s3"]])
        await picker.controller.setSelectionFocus(nil, count: 2)
        let last = await picker.row.calls.last
        XCTAssertEqual(last?.payload, ["seatId": .null])
    }

    // MARK: - Harness

    /// The picker with the card of seat 3 up, on a page that seats the buyer.
    @MainActor
    private final class Picker {
        let row: Row
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        private(set) var told: [String] = []
        private var cancellable: AnyCancellable?

        init(_ row: Row, capable: Bool = true, asks: Bool = true) async throws {
            self.row = row
            var options = SeatLayerPickerOptions()
            options.confirmSelection = true
            controller = PickerPage.controller(
                transport: row,
                capabilities: capable ? ["seats-together-v1"] : [],
                commands: ["picker.setSelectionFocus", "picker.setSeatTier", "picker.deselectObjects"]
            )
            presentation = SeatLayerPickerPresentationModel(controller: controller, options: options)
            cancellable = presentation.seatSelections.sink { [weak self] in
                self?.told.append($0.label)
            }
            controller.accept(snapshot: Row.chosen([3], revision: 1, types: row.types))
            XCTAssertEqual(presentation.pendingSeat?.id, "s3")
            // What the card does when it comes.
            await controller.setSelectionFocus("s3", count: asks ? 1 : nil)
        }

        var seat: SelectedSeat {
            get throws { try XCTUnwrap(presentation.pendingSeat) }
        }

        private var seats: [SelectedSeat] {
            presentation.pendingSeat.map(presentation.seatsAskedAbout) ?? []
        }

        /// What the card's row says, as the card reads it.
        var together: SeatLayerPickerTogetherCount? {
            guard let seat = presentation.pendingSeat,
                  let together = presentation.together(on: seat), together.most > 1 else { return nil }
            return .init(count: presentation.askedSeats ?? seats.count, most: together.most)
        }

        var names: SeatLayerPickerSeatCardNames {
            seatLayerPickerSeatCardNames(seats, strings: SeatLayerPickerStrings())
        }

        var price: SeatLayerPickerSeatCardPrice? {
            seatLayerPickerSeatCardPrice(
                seats, suite: nil, tierId: presentation.pendingTierId, fallbackCurrency: nil
            )
        }

        func ask(for count: Int) async {
            guard let seat = presentation.pendingSeat else { return }
            presentation.askSeatsTogether(seat, count: count)
            await presentation.askingForSeats?.value
        }

        func until(_ done: () -> Bool) async {
            for _ in 0..<10_000 where !done() { await Task.yield() }
            XCTAssertTrue(done())
        }
    }
}

/// A page that seats the buyer beside seat 3: 4, 5 and then 2.
private actor Row: SeatLayerPickerCommandTransport {
    private(set) var calls: [PickerPageTransport.Call] = []
    nonisolated let types: Bool
    private let most: Int
    private let refusesTypes: Bool
    private var revision = 1
    private var seated = [3]
    /// How many answers may go; nil for as many as there are.
    private var free: Int?
    private var held: [CheckedContinuation<Void, Never>] = []

    init(most: Int = 4, types: Bool = false, refusesTypes: Bool = false) {
        self.most = most
        self.types = types
        self.refusesTypes = refusesTypes
    }

    /// The counts the card has asked for, in order.
    var asked: [Int] {
        calls.filter { $0.name == "picker.setSelectionFocus" }.compactMap { $0.payload?["count"]?.intValue }
    }

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        calls.append(.init(name: name, payload: payload))
        if name == "picker.setSeatTier", refusesTypes {
            throw SeatLayerError.bridge(.init(code: "boom", message: "No."))
        }
        if name == "picker.setSeatTier", let type = payload?["tierId"]?.stringValue {
            revision += 1
            return [
                "revision": .int(revision),
                "snapshot": Self.chosen(seated, revision: revision, most: most, types: types, type: type),
            ]
        }
        guard name == "picker.setSelectionFocus", payload?["seatId"]?.stringValue == "s3",
              let count = payload?["count"]?.intValue else { return [:] }
        if free == 0 {
            await withCheckedContinuation { held.append($0) }
        } else if let left = free {
            free = left - 1
        }
        revision += 1
        seated = Array([3, 4, 5, 2].prefix(min(max(1, count), most)))
        return [
            "revision": .int(revision),
            "snapshot": Self.chosen(seated, revision: revision, most: most, types: types),
        ]
    }

    /// Answers nothing more until `release`.
    func hold() { free = 0 }

    /// Lets the next `count` answers go, or all of them.
    func release(_ count: Int? = nil) {
        guard let count else {
            free = nil
            held.forEach { $0.resume() }
            held = []
            return
        }
        for _ in 0..<count {
            if held.isEmpty { free = (free ?? 0) + 1 } else { held.removeFirst().resume() }
        }
    }

    /// The event with `seats` of row D chosen, asked about together where `most`
    /// is given; the first of them is the pressed one.
    static func chosen(
        _ seats: [Int],
        revision: Int,
        most: Int? = nil,
        types: Bool = false,
        type: String = "adult"
    ) -> JSONValue {
        func fields(_ number: Int) -> [String: JSONValue] {
            [
                "label": .string("D-\(number)"),
                "objectType": "seat",
                "sectionLabel": "Stalls",
                "rowLabel": "D",
                "seatNumber": .string("\(number)"),
                "categoryKey": "standard",
                "currency": "EUR",
            ]
        }
        var selection: [String: JSONValue] = [
            "seats": .array(seats.map { number in
                var seat = fields(number)
                seat["id"] = .string("s\(number)")
                seat["price"] = type == "child" ? 30 : 60
                if types {
                    seat["tierId"] = .string(type)
                    seat["tiers"] = [
                        ["id": "adult", "name": "Adult", "price": 60],
                        ["id": "child", "name": "Child", "price": 30],
                    ]
                }
                return .object(seat)
            }),
            "maxSelection": 10,
        ]
        if let most, let pressed = seats.first {
            selection["together"] = [
                "seatId": .string("s\(pressed)"),
                "seatIds": .array(seats.sorted().map { .string("s\($0)") }),
                "most": .int(most),
            ]
        }
        return PickerPage.snapshot(revision: revision, additions: [
            "catalog": ["categories": [["key": "standard", "label": "Standard", "price": 60]]],
            "selection": .object(selection),
            "cart": [
                "currency": "EUR",
                "quantity": .int(seats.count),
                "total": .int(seats.count * 60),
                "items": .array(seats.map { number in
                    var line = fields(number)
                    line["seatId"] = .string("s\(number)")
                    line["unitPrice"] = 60
                    line["quantity"] = 1
                    return .object(line)
                }),
            ],
        ])
    }
}
