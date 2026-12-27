import Combine
import XCTest
@testable import SeatLayer

/// A table that is sold as one: how many may come, what its card, its prompt and
/// its line in the cart say, who asks, and what the page and the app are told.
@MainActor
final class PickerTableCardTests: XCTestCase {
    private let strings = SeatLayerPickerStrings()

    // MARK: - How many

    func testAPartyIsBetweenTheTablesLeastAndItsChairs() throws {
        let party = seatLayerPickerTableParty(try table(), snapshot: try decoded(cart(2)))
        XCTAssertEqual(party, .init(label: "V6", guests: 2, least: 2, most: 6, chairs: 6))
        XCTAssertTrue(party.chooses)
        XCTAssertEqual([party.stepped(by: 1), party.stepped(by: -1), party.stepped(by: 9)], [3, 2, 6])
    }

    func testWithoutARangeOneGuestIsTheLeastAndTheChairsAreTheMost() throws {
        let party = seatLayerPickerTableParty(
            try table(["minOccupancy": .null, "maxOccupancy": .null, "quantity": .null]), snapshot: nil
        )
        XCTAssertEqual([party.guests, party.least, party.most, party.chairs], [1, 1, 6, 6])
        let bare = seatLayerPickerTableParty(try table([
            "minOccupancy": .int(0), "maxOccupancy": .null, "capacity": .null, "quantity": .null,
        ]), snapshot: nil)
        XCTAssertEqual([bare.least, bare.chairs], [1, 1])
        XCTAssertFalse(bare.chooses)
    }

    /// The guests the cart counts the table for make room for themselves, and
    /// every other ticket takes room.
    func testTheOrdersLimitLeavesWhatFitsBesideTheRestOfTheCart() throws {
        func most(_ limit: Int, others: Int) throws -> Int {
            seatLayerPickerTableParty(
                try table(), snapshot: try decoded(cart(4, others: others, limit: limit))
            ).most
        }
        XCTAssertEqual(try most(10, others: 0), 6)
        XCTAssertEqual(try most(10, others: 5), 5)
        XCTAssertEqual(try most(4, others: 3), 2, "never less than the table takes")
    }

    /// With no room for another guest the table still asks for them: both keys are
    /// off, and the limit of the order says why.
    func testAFullOrderLeavesTheRowWithItsReason() throws {
        let full = try decoded(cart(2, others: 8))
        let party = seatLayerPickerTableParty(try table(), snapshot: full, had: 2)
        XCTAssertEqual([party.guests, party.most], [2, 2])
        guard case .guests(let row) = seatLayerPickerTablePart(
            try table(), party: party, snapshot: full, strings: strings
        ) else { return XCTFail("it is not sold whole") }
        XCTAssertTrue(row.chooses)
        XCTAssertEqual([row.canTakeFewer, row.canTakeMore], [false, false])
        XCTAssertEqual(row.detail, "You can select up to 10 tickets for this order.")
        XCTAssertEqual(
            seatLayerPickerTableAnswer(party, inCart: true, strings: strings), "Keep 2 guests"
        )
        XCTAssertTrue(seatLayerPickerGuestsCanChange(try table(), snapshot: full))
    }

    func testOnlyATableThatIsSoldWholeSaysSo() throws {
        func part(_ more: [String: JSONValue]) throws -> SeatLayerPickerTablePart {
            seatLayerPickerTablePart(
                try table(more), party: nil, snapshot: nil, strings: strings
            )
        }
        XCTAssertEqual(try part(["bookingMode": "whole", "quantity": 6]), .whole(guests: 6))
        XCTAssertEqual(try part(["minOccupancy": 6, "quantity": 6]), .whole(guests: 6))
        // After the sale nobody asks for another number, and it is no whole table.
        guard case .guests(let row) = try part(["quantity": 3]) else {
            return XCTFail("it is not sold whole")
        }
        XCTAssertFalse(row.chooses)
        XCTAssertEqual(row.count, 3)
        XCTAssertNil(row.detail)
    }

    func testAChosenNumberIsKeptInsideWhatTheOrderTakes() throws {
        let party = seatLayerPickerTableParty(
            try table(), snapshot: try decoded(cart(2, limit: 3)), chosen: 5
        )
        XCTAssertEqual(party.guests, 3)
    }

    // MARK: - The words

    func testTheRowSaysHowManySitThereUntilTheOrderIsWhatStopsTheBuyer() throws {
        let snapshot = try decoded(cart(2, limit: 3))
        func row(_ guests: Int) throws -> SeatLayerPickerCountRow {
            seatLayerPickerGuestRow(
                seatLayerPickerTableParty(try table(), snapshot: snapshot, chosen: guests),
                snapshot: snapshot,
                strings: strings
            )
        }
        let two = try row(2)
        XCTAssertEqual(two.title, "Guests")
        XCTAssertEqual(two.detail, "2 to 6 at this table")
        XCTAssertEqual([two.canTakeFewer, two.canTakeMore], [false, true])
        XCTAssertEqual([two.fewer, two.more], ["Fewer guests", "More guests"])
        XCTAssertEqual(try row(3).detail, "You can select up to 3 tickets for this order.")
    }

    func testTheButtonSaysWhatItDoes() throws {
        func said(_ guests: Int?, had: Int? = nil) throws -> String {
            let party = try guests.map {
                seatLayerPickerTableParty(try table(), snapshot: nil, chosen: $0, had: had)
            }
            return seatLayerPickerTableAnswer(party, inCart: had != nil, strings: strings)
        }
        XCTAssertEqual(try said(4), "Add table for 4")
        XCTAssertEqual(try said(4, had: 4), "Keep 4 guests")
        XCTAssertEqual(try said(5, had: 4), "Change to 5 guests")
        XCTAssertEqual(try said(nil), "Add table")
        XCTAssertEqual(try said(nil, had: 6), "Remove table")
    }

    /// A card lays its buttons out for each of these, so that counting moves
    /// nothing on it.
    func testEveryWordOfTheButtonIsKnownFromTheStart() throws {
        let adding = seatLayerPickerTableParty(try table(), snapshot: nil)
        XCTAssertEqual(
            seatLayerPickerTableAnswers(adding, inCart: false, strings: strings).prefix(2),
            ["Add table for 2", "Add table for 6"]
        )
        let had = seatLayerPickerTableParty(try table(), snapshot: nil, had: 6)
        let words = seatLayerPickerTableAnswers(had, inCart: true, strings: strings)
        XCTAssertEqual(words.first, "Keep 6 guests")
        XCTAssertTrue(words.contains("Change to 5 guests"))
        XCTAssertEqual(
            seatLayerPickerTableAnswers(nil, inCart: false, strings: strings), ["Add table"]
        )
    }

    func testThePageIsToldOfTheGuestsAtATableAndOfTheSeatsElsewhere() throws {
        let party = seatLayerPickerTableParty(try table(), snapshot: try decoded(cart(2)), chosen: 4)
        XCTAssertEqual(seatLayerPickerNumberNamed(party: party, seats: 1, offersMore: false), 4)
        XCTAssertEqual(seatLayerPickerNumberNamed(party: party, seats: 1, offersMore: true), 4)
        XCTAssertEqual(seatLayerPickerNumberNamed(party: nil, seats: 3, offersMore: true), 3)
        XCTAssertNil(seatLayerPickerNumberNamed(party: nil, seats: 1, offersMore: false))
    }

    func testATableIsNamedOnce() {
        XCTAssertEqual(seatLayerPickerTableTitle("V6", strings: strings), "Table V6")
        XCTAssertEqual(seatLayerPickerTableTitle("table 5", strings: strings), "table 5")
        XCTAssertEqual(seatLayerPickerTableTitle("Tables", strings: strings), "Table Tables")
    }

    func testTheCardCostsWhatAllOfTheGuestsDo() throws {
        let price = seatLayerPickerSeatCardPrice(
            [try table()], suite: nil, tierId: nil, guests: 4, fallbackCurrency: nil
        )
        XCTAssertEqual(price, .init(total: 100, each: 25, currency: "EUR"))
        let whole = seatLayerPickerSeatCardPrice(
            [try table(["bookingMode": "whole", "quantity": .null])],
            suite: nil, tierId: nil, fallbackCurrency: nil
        )
        XCTAssertEqual(whole, .init(total: 150, each: 25, currency: "EUR"))
    }

    func testThePromptSaysWhatTheSeatCardSays() throws {
        func card(_ guests: Int, had: Int? = nil) throws -> SeatLayerPickerPlacesQuestion {
            seatLayerPickerTableQuestion(
                try table(),
                party: seatLayerPickerTableParty(try table(), snapshot: nil, chosen: guests, had: had),
                category: "Dinner",
                snapshot: nil,
                strings: strings,
                money: { amount, currency in "\(currency) \(Int(amount))" }
            )
        }
        let four = try card(4)
        XCTAssertEqual([four.title, four.kind], ["Table V6", "Dinner"])
        XCTAssertEqual([four.price, four.each], ["EUR 100", "EUR 25 each"])
        XCTAssertNil(four.priceWords)
        XCTAssertEqual(four.row.detail, "2 to 6 at this table")
        XCTAssertEqual(four.answer, "Add table for 4")
        XCTAssertEqual(try card(4, had: 4).answer, "Keep 4 guests")
        XCTAssertEqual(try card(5, had: 4).answer, "Change to 5 guests")
    }

    // MARK: - Who asks

    func testTheReadyMadeSeatCardAsksUnlessTheAppHasAPartOfItsOwn() {
        func asker(_ card: Bool, _ confirms: Bool, _ prompt: Bool) -> SeatLayerPickerTableAsker {
            seatLayerPickerTableAsker(
                readyMadeSeatCard: card, confirmSelection: confirms, ownTablePrompt: prompt
            )
        }
        XCTAssertEqual(asker(true, true, false), .card)
        XCTAssertEqual(asker(false, true, false), .prompt)
        XCTAssertEqual(asker(true, false, false), .prompt)
        XCTAssertEqual(asker(true, true, true), .app)
        XCTAssertEqual(asker(false, false, true), .app)
    }

    func testTheOpenQuestionGoesToTheCardThatAsks() {
        let picker = self.picker()
        picker.controller.accept(snapshot: cart(2))
        XCTAssertEqual(picker.presentation.pendingTable?.label, "V6")
        XCTAssertNil(picker.presentation.pendingSeat)

        picker.presentation.letTablesBeAsked(by: .card)
        XCTAssertEqual(picker.presentation.pendingSeat?.label, "V6")
        XCTAssertNil(picker.presentation.pendingTable)
        XCTAssertNil(picker.presentation.activePrompt)
        XCTAssertTrue(picker.presentation.confirmedCartLines.isEmpty)

        // Without the seat card's question the table still needs its guests.
        picker.presentation.update(options: .init(confirmSelection: false))
        XCTAssertNil(picker.presentation.pendingSeat)
        XCTAssertEqual(picker.presentation.pendingTable?.label, "V6")
    }

    /// In a layout of the app's own nobody says who asks: the seat card does, and
    /// leaves the table to a prompt that stands there too.
    func testInALayoutOfItsOwnThePromptGoesFirst() async {
        let picker = self.picker()
        let presentation = picker.presentation
        picker.controller.accept(snapshot: cart(2))
        XCTAssertEqual(presentation.tableForSeatCard?.label, "V6")
        presentation.seatCardStands()
        XCTAssertEqual(presentation.pendingSeat?.label, "V6")
        XCTAssertNil(presentation.tableForSeatCard)

        var prompt: Mark? = Mark()
        presentation.tablePromptStands(prompt!)
        for _ in 0..<20 where presentation.pendingTable == nil { await Task.yield() }
        XCTAssertEqual(presentation.pendingTable?.label, "V6")
        XCTAssertNil(presentation.pendingSeat)
        XCTAssertNil(presentation.tableForSeatCard)
        presentation.seatCardStands()
        XCTAssertNil(presentation.pendingSeat, "one of the two asks, never both")

        prompt = nil
        XCTAssertEqual(presentation.tableForSeatCard?.label, "V6")
    }

    /// An app that asks for the guests in a part of its own is the only one that
    /// does, also once the cart has the table.
    func testWhereTheAppAsksThePickerNeverDoes() async throws {
        let picker = self.picker(answers: ["picker.setTableQuantity": ["snapshot": cart(4, revision: 2)]])
        let presentation = picker.presentation
        picker.controller.accept(snapshot: cart(2))
        // The app's part is up already when the seat card is drawn first.
        presentation.startTables(askedBy: .app)
        presentation.seatCardStands()
        XCTAssertNil(presentation.tableForSeatCard)
        XCTAssertNil(presentation.pendingSeat)
        let pending = try XCTUnwrap(presentation.pendingTable)
        XCTAssertEqual(presentation.activePrompt, .table(pending))

        try await presentation.setTableQuantity(label: "V6", quantity: 4)
        presentation.confirmTable(pending)
        XCTAssertNil(presentation.pendingTable)
        XCTAssertEqual(presentation.confirmedCartLines.map(\.quantity), [4])
        XCTAssertTrue(presentation.canCheckout)

        presentation.acceptRetap(try table(["quantity": 4]))
        XCTAssertEqual(presentation.cardIntent, .remove)
        XCTAssertNil(presentation.tableParty(of: try table(), inCart: true))
        XCTAssertFalse(presentation.mayChangeGuests(held: false))
    }

    func testASecondPressOnATableThePromptAsksAboutRaisesNoCard() throws {
        let picker = self.picker()
        picker.controller.accept(snapshot: cart(2))
        picker.presentation.acceptRetap(try table())
        XCTAssertNil(picker.presentation.candidateSeat)
    }

    /// A page that cannot be told sells the table with the number it has.
    func testAPageThatTakesNoNumberIsNotAskedForOne() async throws {
        let picker = self.picker(capabilities: [])
        picker.presentation.letTablesBeAsked(by: .card)
        picker.controller.accept(snapshot: cart(2))
        let pending = try XCTUnwrap(picker.presentation.pendingSeat)
        XCTAssertNil(picker.presentation.tableParty(of: pending))
        let taken = await picker.presentation.addPending(tierId: nil)
        XCTAssertEqual(taken?.map(\.label), ["V6"])
        let calls = await picker.transport.calls
        XCTAssertTrue(calls.isEmpty)
    }

    // MARK: - Adding it

    func testThePageHearsTheNumberWithTheAnswerAndTheAppGetsTheTableItMakesOfIt() async throws {
        let picker = self.picker(answers: ["picker.setTableQuantity": ["snapshot": cart(4, revision: 2)]])
        let presentation = picker.presentation
        var selected: [Int?] = []
        let watch = presentation.seatSelections.sink { selected.append($0.quantity) }
        defer { watch.cancel() }
        presentation.letTablesBeAsked(by: .card)
        picker.controller.accept(snapshot: cart(2))
        let pending = try XCTUnwrap(presentation.pendingSeat)

        presentation.stepGuests(of: pending, by: 1, inCart: false)
        presentation.stepGuests(of: pending, by: 1, inCart: false)
        XCTAssertEqual(presentation.tableParty(of: pending)?.guests, 4)
        var calls = await picker.transport.calls
        XCTAssertTrue(calls.isEmpty, "nothing is sent while the buyer counts")

        let taken = await presentation.addPending(tierId: nil, keepsReceipt: true)
        XCTAssertEqual(taken?.map(\.quantity), [4])
        XCTAssertEqual(selected, [4])
        calls = await picker.transport.calls
        XCTAssertEqual(calls.map(\.name), ["picker.setTableQuantity"])
        XCTAssertEqual(calls.first?.payload?["label"], "V6")
        XCTAssertEqual(calls.first?.payload?["quantity"], 4)
        // The card that says "Added" keeps its row, and the next one starts anew.
        XCTAssertEqual(presentation.receipt?.party?.guests, 4)
        XCTAssertNil(presentation.chosenGuests)
        XCTAssertNil(presentation.sentParty)
        XCTAssertEqual(presentation.confirmedCartLines.map(\.quantity), [4])
    }

    /// A second table is pressed while the page takes the ticket type of the first:
    /// the first one is added for its own guests all the same.
    func testAPressOnAnotherTableMeanwhileTakesNothingFromTheAnswer() async throws {
        let picker = self.picker(answers: [
            "picker.setSeatTier": ["snapshot": cart(2, revision: 2, type: "menu", then: "V7")],
            "picker.setTableQuantity": ["snapshot": cart(4, revision: 3, type: "menu", then: "V7")],
        ])
        let presentation = picker.presentation
        presentation.letTablesBeAsked(by: .card)
        picker.controller.accept(snapshot: cart(2, type: "drinks"))
        let pending = try XCTUnwrap(presentation.pendingSeat)
        presentation.stepGuests(of: pending, by: 2, inCart: false)
        let taken = await presentation.addPending(tierId: "menu")
        XCTAssertEqual(taken?.map(\.label), ["V6"])
        let calls = await picker.transport.calls
        XCTAssertEqual(calls.map(\.name), ["picker.setSeatTier", "picker.setTableQuantity"])
        XCTAssertEqual(calls.last?.payload?["label"], "V6")
        XCTAssertEqual(calls.last?.payload?["quantity"], 4)
        XCTAssertEqual(presentation.pendingSeat?.label, "V7")
        XCTAssertNil(presentation.chosenGuests, "the other table starts with its own number")
    }

    func testARefusalLeavesTheCardWithItsNumber() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "conflict", message: "taken"))
        let picker = self.picker(refusals: ["picker.setTableQuantity": refusal])
        picker.presentation.letTablesBeAsked(by: .card)
        picker.controller.accept(snapshot: cart(2))
        let pending = try XCTUnwrap(picker.presentation.pendingSeat)
        picker.presentation.stepGuests(of: pending, by: 1, inCart: false)
        let taken = await picker.presentation.addPending(tierId: nil)
        XCTAssertNil(taken)
        XCTAssertEqual(picker.presentation.pendingSeat?.label, "V6")
        XCTAssertEqual(picker.presentation.tableParty(of: pending)?.guests, 3)
        XCTAssertFalse(picker.presentation.actionInFlight)
    }

    func testAnotherTableStartsWithItsOwnNumber() throws {
        let picker = self.picker()
        picker.presentation.letTablesBeAsked(by: .card)
        picker.controller.accept(snapshot: cart(2))
        picker.presentation.stepGuests(
            of: try XCTUnwrap(picker.presentation.pendingSeat), by: 3, inCart: false
        )
        XCTAssertEqual(picker.presentation.chosenGuests, 5)
        picker.controller.accept(snapshot: cart(2, revision: 2, label: "V7"))
        XCTAssertNil(picker.presentation.chosenGuests)
    }

    // MARK: - In the cart

    func testASecondPressAsksForOtherGuestsAndTellsTheAppNothing() async throws {
        let picker = self.picker(answers: ["picker.setTableQuantity": ["snapshot": cart(4, revision: 3)]])
        let presentation = picker.presentation
        var told: [String] = []
        let watches = [
            presentation.seatSelections.sink { told.append("selected \($0.label)") },
            presentation.seatRemovals.sink { told.append("removed \($0)") },
        ]
        defer { watches.forEach { $0.cancel() } }
        try buy(picker, guests: 3)
        told = []

        presentation.acceptRetap(try table(["quantity": 3]))
        let asked = try XCTUnwrap(presentation.candidateSeat)
        XCTAssertEqual(presentation.cardIntent, .remove)
        XCTAssertEqual(presentation.tableParty(of: asked, inCart: true)?.had, 3)
        XCTAssertEqual(presentation.tableParty(of: asked, inCart: true)?.guests, 3)
        presentation.stepGuests(of: asked, by: 1, inCart: true)
        let changed = await presentation.keepGuests(of: asked)
        XCTAssertTrue(changed)
        XCTAssertNil(presentation.candidateSeat)
        XCTAssertNil(presentation.chosenGuests)
        XCTAssertNil(presentation.sentParty)
        XCTAssertEqual(presentation.confirmedCartLines.map(\.quantity), [4])
        let calls = await picker.transport.calls
        XCTAssertEqual(calls.map(\.name), ["picker.setTableQuantity"])
        XCTAssertEqual(told, [], "it neither came nor went")
    }

    func testKeepingTheNumberSendsNothing() async throws {
        let picker = self.picker()
        try buy(picker, guests: 3)
        picker.presentation.askAboutRemoving(try table(["quantity": 3]))
        let kept = await picker.presentation.keepGuests(of: try table())
        XCTAssertTrue(kept)
        XCTAssertNil(picker.presentation.candidateSeat)
        let calls = await picker.transport.calls
        XCTAssertTrue(calls.isEmpty)
    }

    /// From the cart, the sheet makes room for the card.
    func testChangeRaisesTheCardOverAnOpenCart() throws {
        let picker = self.picker()
        try buy(picker, guests: 3)
        picker.presentation.sheetDetent = .open
        picker.presentation.askAboutRemoving(try table(["quantity": 3]))
        XCTAssertEqual(picker.presentation.sheetDetent, .mini)
        picker.presentation.dismissCandidate()
        XCTAssertEqual(picker.presentation.sheetDetent, .peek)
    }

    /// "Change" stands on tables that take another number, and nowhere else.
    func testOnlyATableWithAnotherNumberCanChange() throws {
        XCTAssertTrue(seatLayerPickerGuestsCanChange(try table(), snapshot: nil))
        XCTAssertFalse(seatLayerPickerGuestsCanChange(
            try table(["bookingMode": "whole"]), snapshot: nil
        ))
        XCTAssertFalse(seatLayerPickerGuestsCanChange(
            try table(["minOccupancy": 6]), snapshot: nil
        ))
        let full = try decoded(cart(2, others: 1, limit: 3))
        XCTAssertTrue(seatLayerPickerGuestsCanChange(try table(), snapshot: full))
    }

    func testTheCartOffersNoChangeWhereThereIsNone() throws {
        let picker = self.picker()
        try buy(picker, guests: 3)
        XCTAssertTrue(picker.presentation.mayChangeGuests(held: false))
        XCTAssertFalse(picker.presentation.mayChangeGuests(held: true))
        picker.presentation.update(options: .init(readOnly: true))
        XCTAssertFalse(picker.presentation.mayChangeGuests(held: false))

        let mute = self.picker(capabilities: [])
        try buy(mute, guests: 3)
        XCTAssertFalse(mute.presentation.mayChangeGuests(held: false))
    }

    /// After the sale the table can still go, and only that.
    func testAfterTheSaleTheNumberStays() throws {
        let picker = self.picker()
        try buy(picker, guests: 3)
        picker.controller.accept(snapshot: cart(3, revision: 5, salesClosed: true))
        XCTAssertFalse(picker.presentation.mayChangeGuests(held: false))
        XCTAssertNil(picker.presentation.tableParty(of: try table(), inCart: true))
    }

    /// Once the app has the hold, a table on it keeps its number, and one chosen
    /// since then can take another.
    func testAfterTheHandOffOnlyATableChosenSinceThenCanChange() async throws {
        func after(_ held: Bool) throws -> Picker {
            let picker = self.picker(answers: [
                "picker.setTableQuantity": ["snapshot": cart(4, revision: 3)],
            ])
            try buy(picker, guests: 3)
            picker.controller.accept(snapshot: cart(3, revision: 2, held: held))
            picker.presentation.resumeAfterCheckout()
            return picker
        }
        let since = try after(false)
        XCTAssertNotNil(since.presentation.tableParty(of: try table(), inCart: true))
        try await since.presentation.setTableQuantity(label: "V6", quantity: 4)
        var calls = await since.transport.calls
        XCTAssertEqual(calls.first?.payload?["quantity"], 4)

        let held = try after(true)
        XCTAssertFalse(held.presentation.mayChangeGuests(held: true))
        XCTAssertNil(held.presentation.tableParty(of: try table(), inCart: true))
        do {
            try await held.presentation.setTableQuantity(label: "V6", quantity: 4)
            XCTFail("the app has it")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "hold_owned_by_host")
        }
        calls = await held.transport.calls
        XCTAssertTrue(calls.isEmpty)
    }

    // MARK: - The prompt

    func testThePromptTellsThePageAndTakesTheTable() async throws {
        let picker = self.picker(answers: ["picker.setTableQuantity": ["snapshot": cart(5, revision: 2)]])
        let presentation = picker.presentation
        var selected: [Int?] = []
        let watch = presentation.seatSelections.sink { selected.append($0.quantity) }
        defer { watch.cancel() }
        presentation.letTablesBeAsked(by: .prompt)
        picker.controller.accept(snapshot: cart(2))
        let pending = try XCTUnwrap(presentation.pendingTable)
        try await presentation.takeTable(pending, guests: 5)
        XCTAssertEqual(selected, [5])
        XCTAssertNil(presentation.activePrompt)
        XCTAssertFalse(presentation.answeringPrompt)

        // One that the cart has is neither new nor gone, and the same number is no
        // word to the page.
        try await presentation.takeTable(try table(["quantity": 5]), guests: 5)
        XCTAssertEqual(selected, [5])
        let calls = await picker.transport.calls
        XCTAssertEqual(calls.map(\.name), ["picker.setTableQuantity"])
    }

    func testThePromptStaysWhereThePageRefuses() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "conflict", message: "taken"))
        let picker = self.picker(refusals: [
            "picker.setTableQuantity": refusal, "picker.deselectObjects": refusal,
        ])
        picker.controller.accept(snapshot: cart(2))
        let pending = try XCTUnwrap(picker.presentation.pendingTable)
        do {
            try await picker.presentation.takeTable(pending, guests: 4)
            XCTFail("the page refused")
        } catch {}
        XCTAssertEqual(picker.presentation.activePrompt, .table(pending))
        let gone = await picker.presentation.giveBackTable()
        XCTAssertFalse(gone)
        XCTAssertEqual(picker.presentation.activePrompt, .table(pending))
    }

    // MARK: - Fixtures

    private final class Mark {}

    private struct Picker {
        let transport: PickerPageTransport
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
    }

    private func picker(
        capabilities: [String] = ["table-quantity-v1"],
        answers: [String: JSONValue] = [:],
        refusals: [String: SeatLayerError] = [:]
    ) -> Picker {
        let transport = PickerPageTransport(answers: answers, refusals: refusals)
        let controller = PickerPage.controller(
            transport: transport,
            capabilities: capabilities,
            commands: [
                "picker.setTableQuantity", "picker.setSeatTier", "picker.deselectObjects",
                "picker.removeCartLine",
            ]
        )
        return Picker(
            transport: transport,
            controller: controller,
            presentation: SeatLayerPickerPresentationModel(controller: controller)
        )
    }

    /// Puts the table in the cart for `guests`, without a word to the page.
    private func buy(_ picker: Picker, guests: Int) throws {
        picker.controller.accept(snapshot: cart(guests))
        picker.presentation.confirmTable(try XCTUnwrap(picker.presentation.pendingTable))
    }

    private func fields(_ label: String, _ more: [String: JSONValue]) -> JSONValue {
        let table: [String: JSONValue] = [
            "id": .string("id-" + label), "label": .string(label), "rowLabel": .string(label),
            "objectType": "table", "bookingMode": "variable", "categoryKey": "standard",
            "minOccupancy": 2, "maxOccupancy": 6, "capacity": 6, "quantity": 2,
            "price": 25, "currency": "EUR", "sectionLabel": "Gallery",
        ]
        return .object(table.merging(more) { _, added in added }.filter { $0.value != .null })
    }

    private func table(_ more: [String: JSONValue] = [:]) throws -> SelectedSeat {
        try JSONDecoder().decode(SelectedSeat.self, from: JSONEncoder().encode(fields("V6", more)))
    }

    private func decoded(_ value: JSONValue) throws -> SeatLayerPickerSnapshot {
        try XCTUnwrap(decodeSeatLayerPickerSnapshot(value))
    }

    /// The page with the table for `guests`, and `others` seats beside it. With a
    /// ticket `type` it has two to choose from, and `then` is a table that was
    /// pressed after it.
    private func cart(
        _ guests: Int,
        others: Int = 0,
        limit: Int = 10,
        revision: Int = 1,
        label: String = "V6",
        salesClosed: Bool = false,
        held: Bool? = nil,
        type: String? = nil,
        then: String? = nil
    ) -> JSONValue {
        var asked: [String: JSONValue] = ["quantity": .int(guests)]
        if let type {
            asked["tierId"] = .string(type)
            asked["tiers"] = [
                ["id": "drinks", "name": "Drinks", "price": 25],
                ["id": "menu", "name": "Menu", "price": 60],
            ]
        }
        let line: JSONValue = [
            "lineKey": .string(label), "label": .string(label), "objectId": .string(label),
            "seatId": .string("id-" + label), "rowLabel": .string(label), "objectType": "table",
            "categoryKey": "standard", "unitPrice": 25, "currency": "EUR", "quantity": .int(guests),
            "held": held.map(JSONValue.bool) ?? .null,
        ]
        let seats: [JSONValue] = (0..<others).map { number in
            [
                "lineKey": .string("A-\(number)"), "label": .string("A-\(number)"),
                "objectId": .string("A-\(number)"), "seatId": .string("id-A-\(number)"),
                "objectType": "seat", "categoryKey": "standard", "unitPrice": 40, "currency": "EUR",
                "quantity": 1,
            ]
        }
        let hold: JSONValue = held == nil ? ["active": false] : ["active": true, "ownership": "host"]
        return PickerPage.snapshot(revision: revision, salesClosed: salesClosed, hold: hold, additions: [
            "selection": [
                "maxSelection": .int(limit),
                "seats": .array([fields(label, asked)] + (then.map { [fields($0, [:])] } ?? [])),
            ],
            "cart": [
                "currency": "EUR", "quantity": .int(guests + others),
                "total": .int(guests * 25 + others * 40), "items": .array([line] + seats),
            ],
        ])
    }
}
