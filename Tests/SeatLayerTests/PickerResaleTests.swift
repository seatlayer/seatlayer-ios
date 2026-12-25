import Combine
import XCTest
@testable import SeatLayer

/// Seats that their holders sell on: what one of them put up together is one
/// question on the card, and leaves the cart together.
@MainActor
final class PickerResaleTests: XCTestCase {
    // MARK: - What the page says

    func testASeatSaysWhatItIsSoldWith() throws {
        let snapshot = try XCTUnwrap(decodeSeatLayerPickerSnapshot(
            Resale.chosen([7, 3, 4], pair: [3, 4], revision: 1, asked: true)
        ))
        let (alone, first, second) = (snapshot.selection[0], snapshot.selection[1], snapshot.selection[2])
        XCTAssertNil(alone.resale)
        XCTAssertEqual(first.resale, SeatResale(seatIds: ["s3", "s4"]))
        XCTAssertEqual(snapshot.seatsSold(with: alone).map(\.id), ["s7"])
        XCTAssertEqual(snapshot.seatsSold(with: second).map(\.id), ["s4", "s3"])
        XCTAssertEqual(snapshot.together?.whole, true)
        XCTAssertEqual(SeatLayerSeatsTogether(["seatId": "s3", "seatIds": ["s3"]])?.whole, false)
    }

    /// A page may say no more than that a seat is on resale.
    func testAResaleWithoutSeatsIsOneOfItsOwn() throws {
        let seat = try JSONDecoder().decode(
            SelectedSeat.self, from: Data(#"{"id":"s1","label":"A-1","resale":{}}"#.utf8)
        )
        XCTAssertEqual(seat.resale, SeatResale(seatIds: []))
        XCTAssertEqual(seat.soldTogetherCount, 1)
    }

    // MARK: - One question

    func testSeatsSoldTogetherAreOneQuestionInNoOtherNumber() async throws {
        let picker = Picker()
        picker.show([3, 4], pair: [3, 4], asked: true)
        let subject = try XCTUnwrap(picker.subject)
        XCTAssertEqual(subject.question, .add)
        XCTAssertEqual(subject.seats.map(\.label), ["D-3", "D-4"])
        XCTAssertNil(subject.together)
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 0)
        let note = seatLayerResaleNote(for: subject.seat, count: 2, strings: picker.strings)
        XCTAssertEqual(note?.title, "Resale")
        XCTAssertEqual(note?.note, "These 2 seats are sold together.")

        let taken = await picker.presentation.addPending(tierId: nil, keepsReceipt: true)
        XCTAssertEqual(taken?.map(\.label), ["D-3", "D-4"])
        XCTAssertEqual(picker.told, ["D-3", "D-4"])
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 2)
        XCTAssertNil(picker.subject?.together, "the card keeps its shape while it says Added")
    }

    func testASeatSoldOnItsOwnSaysWhoSellsIt() throws {
        let picker = Picker()
        picker.show([3], pair: [3])
        let seat = try XCTUnwrap(picker.subject?.seat)
        XCTAssertEqual(
            seatLayerResaleNote(for: seat, count: 1, strings: picker.strings)?.note,
            "The holder of this seat is selling it."
        )
        // In the cart it is enough to say what it is.
        let row = seatLayerCartNotes(for: seat, strings: picker.strings).first
        XCTAssertEqual(row?.title, "Resale")
        XCTAssertNil(row?.note)
        XCTAssertNil(seatLayerResaleNote(
            for: SelectedSeat(id: "s1", label: "A-1"), count: 1, strings: picker.strings
        ))
    }

    /// A seat that comes up for sale is named alone at first, and with the
    /// others after that.
    func testASeatThatJoinsAfterTheAnswerIsNotAskedAbout() {
        let picker = Picker()
        picker.show([3], pair: [3])
        picker.presentation.confirmPending()
        picker.show([3, 4], pair: [3, 4])
        XCTAssertNil(picker.subject)
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 2)

        // Any other seat is a question of its own.
        picker.show([3, 4, 7], pair: [3, 4])
        XCTAssertEqual(picker.subject?.seats.map(\.label), ["D-7"])
    }

    // MARK: - Out of the cart

    func testASecondPressOnOneOfThemAsksAboutAll() throws {
        let picker = Picker()
        picker.show([3, 4], pair: [3, 4], asked: true)
        picker.presentation.confirmPending()
        picker.presentation.acceptRetap(try XCTUnwrap(picker.controller.snapshot?.selection.last))
        XCTAssertEqual(picker.subject?.question, .remove)
        XCTAssertEqual(picker.subject?.seats.map(\.label), ["D-4", "D-3"])
    }

    func testTheyLeaveTheCartWithOneRequest() async throws {
        let picker = Picker()
        picker.show([3, 4, 7], pair: [3, 4])
        for _ in 0..<2 { picker.presentation.confirmPending() }
        XCTAssertNil(picker.presentation.pendingSeat)
        XCTAssertEqual(picker.presentation.confirmedTicketCount, 3)

        try await picker.presentation.removeCartLine("D-4")
        XCTAssertEqual(picker.removed, ["D-4", "D-3"])
        let calls = await picker.page.calls.filter { $0.name == "picker.removeCartLine" }
        XCTAssertEqual(calls.count, 1)
    }

    func testSeveralLinesAskOnceForThoseThatGoTogether() async throws {
        let picker = Picker()
        picker.show([3, 4, 7], pair: [3, 4])
        for _ in 0..<2 { picker.presentation.confirmPending() }
        XCTAssertNil(picker.presentation.pendingSeat)

        try await picker.presentation.removeCartLines(["D-3", "D-4", "D-7"])
        XCTAssertEqual(picker.removed, ["D-3", "D-4", "D-7"])
        let calls = await picker.page.calls.filter { $0.name == "picker.removeCartLine" }
        XCTAssertEqual(calls.compactMap { $0.payload?["label"]?.stringValue }, ["D-3", "D-7"])
    }

    // MARK: - Harness

    @MainActor
    private final class Picker {
        let page = PickerPageTransport()
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        let options: SeatLayerPickerOptions
        let strings = SeatLayerPickerStrings()
        private(set) var told: [String] = []
        private(set) var removed: [String] = []
        private var cancellables: Set<AnyCancellable> = []
        private var revision = 0

        init() {
            var options = SeatLayerPickerOptions()
            options.confirmSelection = true
            self.options = options
            controller = PickerPage.controller(
                transport: page,
                capabilities: ["seats-together-v1", "resale-together-v1"],
                commands: ["picker.setSelectionFocus", "picker.removeCartLine", "picker.deselectObjects"]
            )
            presentation = SeatLayerPickerPresentationModel(controller: controller, options: options)
            presentation.seatSelections.sink { [weak self] in
                self?.told.append($0.label)
            }.store(in: &cancellables)
            presentation.seatRemovals.sink { [weak self] in
                self?.removed.append($0)
            }.store(in: &cancellables)
        }

        /// What the card is about.
        var subject: SeatLayerPickerCardSubject? {
            seatLayerPickerCardQuestion(
                presentation: presentation, controller: controller, options: options
            )
        }

        func show(_ seats: [Int], pair: [Int], asked: Bool = false) {
            revision += 1
            controller.accept(
                snapshot: Resale.chosen(seats, pair: pair, revision: revision, asked: asked)
            )
        }
    }
}

private enum Resale {
    /// The event with `seats` of row D chosen, of which those in `pair` are sold
    /// together. The page asks about them where `asked` is set.
    static func chosen(
        _ seats: [Int],
        pair: [Int],
        revision: Int,
        asked: Bool = false
    ) -> JSONValue {
        let ids = JSONValue.array(pair.map { .string("s\($0)") })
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
                seat["price"] = 60
                if pair.contains(number) { seat["resale"] = ["seatIds": ids] }
                return .object(seat)
            }),
            "maxSelection": 10,
        ]
        if asked, let pressed = pair.first {
            selection["together"] = [
                "seatId": .string("s\(pressed)"),
                "seatIds": ids,
                "most": .int(pair.count),
                "whole": true,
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
