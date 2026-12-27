import Combine
import XCTest
@testable import SeatLayer

/// The card for places without a seat number: tickets of a standing area, and
/// an area that is sold to one party.
@MainActor
final class PickerPlacesCardTests: XCTestCase {
    private let strings = SeatLayerPickerStrings()

    // MARK: - What it says

    func testItCountsTheTicketsAndSaysWhatTheyCostTogether() throws {
        let one = try card(lawn)
        XCTAssertEqual(one.kind, "Standing")
        XCTAssertEqual(one.title, "Lawn")
        XCTAssertEqual(one.price, "€25")
        XCTAssertNil(one.priceWords)
        XCTAssertEqual(one.row.title, "How many tickets?")
        XCTAssertEqual(one.row.detail, "40 left")
        XCTAssertEqual(one.row.count, 1)
        XCTAssertEqual(one.answer, "Add 1 ticket · €25")
        XCTAssertFalse(one.row.canTakeFewer)

        let three = try card(lawn, wanted: 3)
        XCTAssertEqual(three.price, "€25")
        XCTAssertEqual(three.row.count, 3)
        XCTAssertEqual(three.answer, "Add 3 tickets · €75")
        XCTAssertEqual([three.row.fewer, three.row.more], ["Fewer tickets", "More tickets"])
    }

    func testAnAreaWithoutWordsOfItsOwnIsGeneralAdmission() throws {
        let named = try card(GAArea(id: "ga", label: "Pit", available: 5))
        XCTAssertEqual([named.kind, named.title], ["General admission", "Pit"])
        // Said once where there is nothing else to say.
        let bare = try card(GAArea(id: "ga", available: 5))
        XCTAssertEqual([bare.kind, bare.title], ["", "General admission"])
        XCTAssertNil(bare.price)
        XCTAssertEqual(bare.answer, "Add tickets")
    }

    /// The buyer is told why the number stops: the order's limit, not the area.
    func testItSaysWhyItStopsAtTheMostTicketsOfOneOrder() throws {
        XCTAssertEqual(try card(lawn, wanted: 9, limit: 2).row.count, 2)
        XCTAssertEqual(
            try card(lawn, wanted: 2, limit: 2).row.detail,
            "You can select up to 2 tickets for this order."
        )
        XCTAssertEqual(try card(lawn, limit: 2).row.detail, "40 left")
        XCTAssertEqual(try card(lawn, limit: 1).row.detail, strings.text(.maxOneTicketForOrder))
        // With seats in the cart the order still takes as many in all.
        let beside = try card(lawn, wanted: 5, limit: 4, inCart: 3)
        XCTAssertEqual(beside.row.count, 1)
        XCTAssertEqual(beside.row.detail, "You can select up to 4 tickets for this order.")
        // The last places of an area are no limit of the order.
        var few = lawn
        few.available = 2
        XCTAssertEqual(try card(few, wanted: 2).row.detail, "2 left")
    }

    func testAnAreaWithNothingToOfferSaysWhy() throws {
        var full = lawn
        full.available = 0
        let soldOut = try card(full)
        XCTAssertFalse(soldOut.possible)
        XCTAssertEqual(soldOut.row.detail, "0 left")
        XCTAssertFalse(soldOut.row.chooses)
        let fullOrder = try card(lawn, limit: 2, inCart: 2)
        XCTAssertFalse(fullOrder.possible)
        XCTAssertEqual(fullOrder.row.detail, "You can select up to 2 tickets for this order.")
    }

    func testItTakesThePriceOfTheTicketTypeThatIsChosen() throws {
        var area = lawn
        area.tiers = [
            CategoryTier(id: "adult", name: "Adult", price: 25),
            CategoryTier(id: "student", name: "Student", price: 18),
        ]
        XCTAssertEqual(try card(area, wanted: 2).answer, "Add 2 tickets · €50")
        let student = try card(area, wanted: 2, tierId: "student")
        XCTAssertEqual(student.price, "€18")
        XCTAssertEqual(student.answer, "Add 2 tickets · €36")
        XCTAssertEqual(seatLayerPickerAreaTier(area, chosen: "gone")?.id, "adult")
    }

    func testItSpeaksOfGuestsWhereOnePartyBooksTheWholeArea() throws {
        var box = lawn
        (box.available, box.bookingMode, box.minOccupancy, box.maxOccupancy) = (8, "whole", 8, 8)
        let card = try card(box)
        XCTAssertNil(card.price)
        XCTAssertEqual(card.priceWords, "€25 per guest")
        XCTAssertEqual(card.row.title, strings.text(.numberOfGuests))
        XCTAssertNil(card.row.detail)
        XCTAssertEqual(card.row.count, 8)
        XCTAssertFalse(card.row.chooses, "all of its places are sold together")
        XCTAssertEqual(card.answer, "Book the whole area · €200")
    }

    func testAPartySaysHowManyCome() throws {
        var box = lawn
        (box.available, box.bookingMode, box.minOccupancy, box.maxOccupancy) = (8, "variable", 2, 8)
        XCTAssertEqual(try card(box).row.count, 2)
        let three = try card(box, wanted: 3)
        XCTAssertEqual(three.row.detail, "Choose between 2 and 8 guests.")
        XCTAssertEqual(three.answer, "Book · €75")
        XCTAssertEqual([three.row.fewer, three.row.more], ["Fewer guests", "More guests"])
    }

    func testItNamesTheWheelchairPlacesAndTheWayIn() throws {
        var area = lawn
        (area.wheelchairPlaces, area.wheelchairAvailable, area.entrance) = (4, 3, " Gate B ")
        let notes = try card(area).notes
        XCTAssertEqual(notes.map(\.title), [strings.accessNeed("wheelchair"), "Entrance"])
        XCTAssertEqual(notes.map(\.note), ["3 left", "Gate B"])
        XCTAssertEqual(notes.map(\.tone), [.access, .place])
        XCTAssertEqual(try card(lawn).notes, [])
    }

    func testReadsTheWordsThePageSends() throws {
        let data = Data("""
        {"id":"lawn","label":"lawn-1","displayLabel":"Lawn","displayType":"Standing","entrance":"Gate B"}
        """.utf8)
        let area = try JSONDecoder().decode(GAArea.self, from: data)
        XCTAssertEqual(area.displayLabel, "Lawn")
        XCTAssertEqual(area.displayType, "Standing")
        XCTAssertEqual(area.entrance, "Gate B")
    }

    // MARK: - Its answers

    func testItsAnswerHoldsThePlacesAndClosesIt() async throws {
        let transport = PickerPageTransport(delayNanoseconds: 30_000_000)
        let (controller, presentation) = asking(transport)
        let hold = Task { try await presentation.takePlaces(in: lawn, quantity: 2, tierId: "student") }
        while !presentation.answeringPrompt { await Task.yield() }
        // It stays while the page has not answered, and takes no other press.
        XCTAssertEqual(presentation.activePrompt?.id, "area:lawn")
        let left = await presentation.leavePrompt()
        XCTAssertFalse(left)
        try await hold.value
        XCTAssertNil(presentation.activePrompt)
        XCTAssertNil(controller.generalAdmissionCandidate)
        let calls = await transport.calls
        XCTAssertEqual(calls.map(\.name), ["picker.holdGA"])
        XCTAssertEqual(calls.first?.payload?["areaId"], "lawn")
        XCTAssertEqual(calls.first?.payload?["qty"], 2)
        XCTAssertEqual(calls.first?.payload?["tierId"], "student")
    }

    func testItStaysWhenThePageRefuses() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "conflict", message: "taken"))
        let (_, presentation) = asking(PickerPageTransport(refusals: ["picker.holdGA": refusal]))
        do {
            try await presentation.takePlaces(in: lawn, quantity: 2, tierId: nil)
            XCTFail("the page refused")
        } catch {}
        XCTAssertEqual(presentation.activePrompt?.id, "area:lawn")
        XCTAssertFalse(presentation.answeringPrompt)
    }

    func testPuttingItAwayOrdersNothing() async throws {
        let transport = PickerPageTransport()
        let (_, presentation) = asking(transport)
        let left = await presentation.leavePrompt()
        XCTAssertTrue(left)
        XCTAssertNil(presentation.activePrompt)
        let calls = await transport.calls
        XCTAssertEqual(calls, [])
    }

    /// The page says something new all the time, also while the picker has a hold.
    func testANewSnapshotLeavesItOpenUntilNothingCanBeHeld() {
        func stays(_ snapshot: JSONValue, readOnly: Bool = false) -> Bool {
            let (controller, presentation) = asking(PickerPageTransport())
            if readOnly { presentation.update(options: .init(readOnly: true)) }
            controller.accept(snapshot: snapshot)
            return controller.generalAdmissionCandidate != nil
        }
        let picker: JSONValue = ["active": true, "ownership": "picker"]
        let host: JSONValue = ["active": true, "ownership": "host"]
        XCTAssertTrue(stays(PickerPage.snapshot(revision: 2)))
        XCTAssertTrue(stays(PickerPage.snapshot(revision: 2, hold: picker)))
        XCTAssertFalse(stays(PickerPage.snapshot(revision: 2, hold: host)))
        XCTAssertFalse(stays(PickerPage.snapshot(revision: 2, salesClosed: true)))
        XCTAssertFalse(stays(PickerPage.snapshot(revision: 2), readOnly: true))
    }

    /// Sales close while the places are asked for: the card waits for its answer,
    /// and a refusal then closes it.
    func testAnAnswerOnItsWayOutlivesTheEndOfTheSale() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "sales_closed", message: "ended"))
        let transport = PickerPageTransport(
            refusals: ["picker.holdGA": refusal], delayNanoseconds: 50_000_000
        )
        let (controller, presentation) = asking(transport)
        let hold = Task { try await presentation.takePlaces(in: lawn, quantity: 2, tierId: nil) }
        while !presentation.answeringPrompt { await Task.yield() }
        controller.accept(snapshot: PickerPage.snapshot(revision: 2, salesClosed: true))
        XCTAssertEqual(presentation.activePrompt?.id, "area:lawn")
        _ = try? await hold.value
        XCTAssertNil(controller.generalAdmissionCandidate)
    }

    /// A part of the app's own holds with the controller, and is answered by it. A
    /// press on another area meanwhile has a card of its own.
    func testAHoldAnswersOnlyTheAreaItIsFor() async throws {
        let (controller, _) = asking(PickerPageTransport())
        _ = try await controller.setGeneralAdmissionQuantity(areaId: "pit", quantity: 1)
        XCTAssertEqual(controller.generalAdmissionCandidate?.id, "lawn")
        _ = try await controller.setGeneralAdmissionQuantity(areaId: "lawn", quantity: 1)
        XCTAssertNil(controller.generalAdmissionCandidate)
    }

    /// The card is drawn anew where the layout changes, with what the buyer had
    /// set on it. The next question starts anew.
    func testWhatIsSetOnTheCardLastsAsLongAsItsQuestion() {
        let (controller, _) = asking(PickerPageTransport())
        let set = SeatLayerPickerChosenPlaces(count: 4, tierId: "student")
        controller.chosenPlaces = set
        controller.accept(snapshot: PickerPage.snapshot(revision: 2))
        controller.accept(generalAdmissionCandidate: lawn)
        XCTAssertEqual(controller.chosenPlaces, set)
        controller.accept(generalAdmissionCandidate: GAArea(id: "pit"))
        XCTAssertNil(controller.chosenPlaces)
        controller.chosenPlaces = set
        controller.dismissGeneralAdmissionCandidate()
        XCTAssertNil(controller.chosenPlaces)
    }

    // MARK: - Fixtures

    private let lawn = GAArea(
        id: "lawn", label: "lawn-1", available: 40, categoryKey: "standard",
        price: 25, currency: "EUR", displayLabel: "Lawn", displayType: "Standing"
    )

    private func card(
        _ area: GAArea,
        wanted: Int = 1,
        tierId: String? = nil,
        limit: Int = 10,
        inCart: Int = 0
    ) throws -> SeatLayerPickerPlacesQuestion {
        let snapshot = try XCTUnwrap(decodeSeatLayerPickerSnapshot(PickerPage.snapshot(
            revision: 1,
            additions: [
                "selection": ["maxSelection": .int(limit)],
                "cart": ["currency": "EUR", "quantity": .int(inCart), "total": 0],
            ]
        )))
        return seatLayerPickerAreaQuestion(
            area, wanted: wanted, tierId: tierId, snapshot: snapshot, strings: strings,
            money: { amount, _ in "€\(Int(amount))" }
        )
    }

    /// A picker whose card asks about the lawn.
    private func asking(
        _ transport: PickerPageTransport
    ) -> (SeatLayerPickerController, SeatLayerPickerPresentationModel) {
        let controller = PickerPage.controller(
            transport: transport, capabilities: [], commands: ["picker.holdGA"]
        )
        controller.accept(snapshot: PickerPage.snapshot(revision: 1))
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(generalAdmissionCandidate: lawn)
        return (controller, presentation)
    }
}
