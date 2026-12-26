import XCTest
@testable import SeatLayer

/// What the seat card says, line by line: where the seat is, what it is called
/// and what it costs, and what an app may change of it.
final class PickerSeatCardWordsTests: XCTestCase {
    private let strings = SeatLayerPickerStrings()

    private func seat(_ json: String) throws -> SelectedSeat {
        try JSONDecoder().decode(SelectedSeat.self, from: Data(json.utf8))
    }

    private func stalls(_ number: String, price: Double? = 60, more: String = "") throws -> SelectedSeat {
        let price = price.map { #","price":\#($0),"currency":"EUR""# } ?? ""
        return try seat(#"""
        {"id":"s\#(number)","label":"D-\#(number)","objectType":"seat","sectionLabel":"Stalls D",
         "rowLabel":"D","seatNumber":"\#(number)","categoryKey":"standard"\#(price)\#(more)}
        """#)
    }

    private func names(
        _ seats: [SelectedSeat],
        category: String? = "Standard",
        language: String = "en",
        inCart: Bool = false
    ) -> SeatLayerPickerSeatCardNames {
        seatLayerPickerSeatCardNames(
            seats,
            category: category,
            strings: SeatLayerPickerStrings(localeIdentifier: language),
            inCart: inCart
        )
    }

    // MARK: - Where it is, and what it is called

    func testTheSeatIsTheHeadlineAndItsPlaceALineOverIt() throws {
        let said = names([try stalls("3")])
        XCTAssertEqual(said.place, "Stalls D · Standard")
        XCTAssertEqual(said.title, "Row D, seat 3")
        XCTAssertEqual(
            seatLayerPickerCardSentence(said, price: "€60", strings: strings),
            "Row D, seat 3, Stalls D · Standard, €60"
        )
        // Without a price there is no comma left over.
        XCTAssertEqual(
            seatLayerPickerCardSentence(said, price: nil, strings: strings),
            "Row D, seat 3, Stalls D · Standard"
        )
    }

    func testACategoryNamedLikeItsSectionIsSaidOnce() throws {
        XCTAssertEqual(names([try stalls("3")], category: " stalls d ").place, "Stalls D")
        XCTAssertEqual(names([try stalls("3")], category: nil).place, "Stalls D")
        let bare = try seat(#"{"id":"s1","label":"A-1","rowLabel":"A","seatNumber":"1"}"#)
        XCTAssertEqual(names([bare]).place, "Standard")
        XCTAssertEqual(names([bare], category: nil).place, "")
    }

    func testATicketInTheCartSaysItsTypeWhereThereWasOneToChoose() throws {
        let types = #","tierId":"child","tiers":[{"id":"adult","name":"Adult","price":60},{"id":"child","name":"Child","price":30}]"#
        let ticket = try stalls("3", more: types)
        XCTAssertEqual(names([ticket], inCart: true).place, "Stalls D · Standard · Child")
        XCTAssertEqual(names([ticket]).place, "Stalls D · Standard")
        let alone = try stalls("3", more: #","tierId":"adult","tiers":[{"id":"adult","name":"Adult","price":60}]"#)
        XCTAssertEqual(names([alone], inCart: true).place, "Stalls D · Standard")
    }

    /// The sentence is the translator's, in the order of their language.
    func testTheNameIsASentenceOfTheBuyersLanguage() throws {
        let one = [try stalls("3")]
        let three = [try stalls("3"), try stalls("4"), try stalls("5")]
        for language in ["de", "fr", "es", "ar", "he", "ja", "tr", "zh"] {
            let single = names(one, language: language).title
            let several = names(three, language: language).title
            for said in [single, several] {
                XCTAssertTrue(said.contains("D"), "\(language): \(said)")
                XCTAssertTrue(said.contains("3"), "\(language): \(said)")
                XCTAssertFalse(said.contains("{"), "\(language): \(said)")
            }
            XCTAssertTrue(several.contains("5"), "\(language): \(several)")
            XCTAssertNotEqual(single, names(one).title, "\(language) has words of its own")
        }
    }

    func testARowIsNamedWithoutItsSection() throws {
        let gallery = try seat(
            #"{"id":"s1","label":"GALL-H-7","sectionLabel":"Gallery","rowLabel":"GALL-H","seatNumber":"7"}"#
        )
        XCTAssertEqual(
            seatLayerPickerSeatCardNames(gallery.only, strings: strings, sectionCode: "GALL").title,
            "Row H, seat 7"
        )
    }

    /// The chart's own word for a row stands in its place.
    func testABoxIsNotCalledARow() throws {
        let box = try seat(
            #"{"id":"s1","label":"B-2","rowType":"Box","rowLabel":"B","seatNumber":"2"}"#
        )
        XCTAssertEqual(names(box.only).title, "Box B, seat 2")
        var other = box
        other.seatNumber = "3"
        XCTAssertEqual(names([box, other]).title, "Box B, seats 2 and 3")
    }

    /// A chair that is sold on its own stands at a table, not in a row.
    func testAChairIsNamedByItsTable() throws {
        for table in ["5", "Table 5"] {
            let chair = try seat("""
            {"id":"s1","label":"T5-2","objectType":"table","rowLabel":"\(table)","seatNumber":"2"}
            """)
            XCTAssertEqual(names(chair.only).title, "Table 5, seat 2")
            var other = chair
            other.seatNumber = "3"
            XCTAssertEqual(names([chair, other]).title, "Table 5, seats 2 and 3")
        }
    }

    func testASeatWithoutARowAndABoothAreCalledWhatTheyAre() throws {
        let alone = try seat(#"{"id":"s1","label":"7","seatNumber":"7"}"#)
        XCTAssertEqual(names(alone.only).title, "Seat 7")
        let booth = try seat(
            #"{"id":"b1","label":"B-12","displayLabel":"Booth 12","objectType":"booth","sectionLabel":"Hall 1"}"#
        )
        let said = names(booth.only, category: "Corner stands")
        XCTAssertEqual(said.place, "Hall 1 · Corner stands")
        XCTAssertEqual(said.title, "Booth 12")
        let general = try seat(#"{"id":"g1","label":"GA-1"}"#)
        XCTAssertEqual(names(general.only).title, "GA-1")
    }

    /// Its name is the headline. How many come is a question of the card's own,
    /// further down, and is not said beside its place too.
    func testATableBookedAsOneIsNamedAsATable() throws {
        let party = try seat(#"""
        {"id":"c1","label":"T3","objectType":"table","bookingMode":"variable","minOccupancy":2,
         "maxOccupancy":6,"quantity":3,"sectionLabel":"Gallery","rowLabel":"T3"}
        """#)
        XCTAssertEqual(
            names(party.only, category: nil),
            SeatLayerPickerSeatCardNames(place: "Gallery", title: "Table T3")
        )
        XCTAssertEqual(names(party.only, category: "Dinner", inCart: true).place, "Gallery · Dinner")
        var named = party
        named.rowLabel = "Table 5"
        XCTAssertEqual(names(named.only).title, "Table 5", "the word is not said twice")
    }

    func testASuiteIsNamedAsTheSuiteAndNeverAsItsSeat() throws {
        let suite = SeatLayerPickerSuite(
            id: "u1", name: "Suite 4", guests: 12, guestsText: "12 guests", kindText: "Whole suite",
            price: 2400, currency: "EUR"
        )
        let said = seatLayerPickerSeatCardNames(
            [try stalls("3")], suite: suite, category: suite.kindText, strings: strings
        )
        XCTAssertEqual(
            said, SeatLayerPickerSeatCardNames(place: "Whole suite · 12 guests", title: "Suite 4")
        )
        // One price for all of it: what its seats carry are parts.
        XCTAssertEqual(
            seatLayerPickerSeatCardPrice(
                [try stalls("3")], suite: suite, tierId: nil, fallbackCurrency: nil
            ),
            SeatLayerPickerSeatCardPrice(total: 2400, each: nil, currency: "EUR")
        )
    }

    // MARK: - The numbers of several seats

    private func said(_ numbers: [String]) -> String {
        seatLayerPickerSeatNumbers(numbers, strings: strings)
    }

    func testNumbersAreARangeWhereTheRowCountsInOnes() {
        XCTAssertEqual(said(["3"]), "3")
        XCTAssertEqual(said(["4", "3"]), "3 and 4")
        XCTAssertEqual(said(["9", "10", "11"]), "9 to 11")
        XCTAssertEqual(said(["C", "A", "B"]), "A to C")
        XCTAssertEqual(said([]), "")
    }

    func testNumbersAreAListWhereItDoesNot() {
        XCTAssertEqual(said(["1", "3", "5"]), "1, 3, and 5")
        XCTAssertEqual(said(["2", "4", "6", "8"]), "2, 4, 6, and 8")
        // Numbers that count nothing keep the order the page gave them.
        XCTAssertEqual(said(["12A", "12B", "14"]), "12A, 12B, and 14")
    }

    // MARK: - The price

    private func price(_ seats: [SelectedSeat], type: String? = nil) -> SeatLayerPickerSeatCardPrice? {
        seatLayerPickerSeatCardPrice(seats, suite: nil, tierId: type, fallbackCurrency: "GBP")
    }

    func testATableBookedAsOneCostsItsPriceForEachGuest() throws {
        func table(_ fields: String) throws -> SeatLayerPickerSeatCardPrice? {
            price([try seat(#"{"id":"c1","label":"V7","objectType":"table","price":400,"currency":"EUR","# + fields + "}")])
        }
        let whole = SeatLayerPickerSeatCardPrice(total: 2400, each: 400, currency: "EUR")
        XCTAssertEqual(try table(#""bookingMode":"whole","capacity":6,"quantity":6"#), whole)
        XCTAssertEqual(try table(#""bookingMode":"whole","capacity":6"#), whole)
        XCTAssertEqual(try table(#""bookingMode":"variable","minOccupancy":2,"maxOccupancy":6,"quantity":3"#)?.total, 1200)
        // A chair at a table that is sold by the seat is one ticket.
        XCTAssertEqual(try table(#""capacity":6,"quantity":6"#)?.total, 400)
    }

    func testThePriceIsWhatTheSeatsCostTogether() throws {
        XCTAssertEqual(
            price([try stalls("3")]),
            SeatLayerPickerSeatCardPrice(total: 60, each: nil, currency: "EUR")
        )
        XCTAssertEqual(
            price([try stalls("3"), try stalls("4")]),
            SeatLayerPickerSeatCardPrice(total: 120, each: 60, currency: "EUR")
        )
        // Seats that cost different amounts have no price for one.
        XCTAssertEqual(
            price([try stalls("3"), try stalls("4", price: 45)]),
            SeatLayerPickerSeatCardPrice(total: 105, each: nil, currency: "EUR")
        )
    }

    /// A part of a sum is no price.
    func testNoPriceWhereOneOfThemHasNone() throws {
        XCTAssertNil(price([try stalls("3", price: nil)]))
        XCTAssertNil(price([try stalls("3"), try stalls("4", price: nil)]))
        XCTAssertEqual(price([try stalls("3", price: 0)])?.total, 0)
    }

    func testThePriceIsThatOfTheChosenType() throws {
        let types = #","tierId":"adult","tiers":[{"id":"adult","name":"Adult","price":60},{"id":"child","name":"Child","price":30}]"#
        let seats = [try stalls("3", more: types), try stalls("4", more: types)]
        XCTAssertEqual(price(seats)?.total, 120)
        XCTAssertEqual(price(seats, type: "child"), .init(total: 60, each: 30, currency: "EUR"))
    }

    // MARK: - The answer

    func testTheAnswerSaysHowMany() {
        XCTAssertEqual(strings.text(SeatLayerPickerPluralKeys.addSeats, count: 3), "Add 3 seats")
        XCTAssertEqual(strings.text(.addSeat), "Add seat")
        XCTAssertEqual(strings.text(.removeSeat), "Remove seat")
    }

    // MARK: - What an app changes

    func testEverythingIsOnTheCardUnlessAnAppLeavesItOut() {
        let options = SeatLayerPickerOptions()
        XCTAssertEqual(options.seatCard, SeatLayerSeatCardOptions())
        XCTAssertTrue(options.seatCard.showPrice)
        XCTAssertTrue(options.seatCard.showCategory)
        XCTAssertTrue(options.seatCard.showView)
        XCTAssertTrue(options.seatCard.showSeatsTogether)
        XCTAssertTrue(options.seatCard.showEntrance)
        XCTAssertNil(options.seatCard.text)
        for leaveOut: (inout SeatLayerSeatCardOptions) -> Void in [
            { $0.showPrice = false }, { $0.showCategory = false }, { $0.showView = false },
            { $0.showSeatsTogether = false }, { $0.showEntrance = false }, { $0.text = { _, _ in nil } },
        ] {
            var changed = SeatLayerSeatCardOptions()
            leaveOut(&changed)
            XCTAssertNotEqual(changed, SeatLayerSeatCardOptions())
            XCTAssertEqual(changed, changed)
        }
    }

    func testAnAppsOwnWordsAreTwoLinesAtMost() throws {
        let options = SeatLayerSeatCardOptions(text: { seat, question in
            [
                "Free drink with \(seat.buyerFacingLabel)", "  ",
                question == .add ? "Show your ticket at the bar.\n" : "You lose the drink.",
                "A third line has no room.",
            ]
        })
        let seat = try stalls("3")
        XCTAssertEqual(
            options.words(for: seat, question: .add),
            ["Free drink with \(seat.buyerFacingLabel)", "Show your ticket at the bar."]
        )
        XCTAssertEqual(options.words(for: seat, question: .remove).last, "You lose the drink.")
    }

    func testWordsThatFailLeaveTheCardAsItIs() throws {
        struct NoWords: Error {}
        let failing = SeatLayerSeatCardOptions(text: { _, _ in throw NoWords() })
        XCTAssertEqual(failing.words(for: try stalls("3"), question: .add), [])
        let none = SeatLayerSeatCardOptions(text: { _, _ in nil })
        XCTAssertEqual(none.words(for: try stalls("3"), question: .add), [])
        XCTAssertEqual(SeatLayerSeatCardOptions().words(for: try stalls("3"), question: .add), [])
    }

    func testALineLongerThanTheCardHasRoomForIsCut() {
        let cut = seatLayerPickerOwnWords([String(repeating: "a", count: 300), "b"])
        XCTAssertEqual(cut.first?.count, 160)
        XCTAssertEqual(cut.first?.last, "…")
        XCTAssertEqual(cut.last, "b")
        let whole = String(repeating: "a", count: 160)
        XCTAssertEqual(seatLayerPickerOwnWords([whole]), [whole])
        // Never a gap before the dots.
        let gap = seatLayerPickerOwnWords([String(repeating: "a", count: 158) + " bcd"])
        XCTAssertEqual(gap, [String(repeating: "a", count: 158) + "…"])
    }
}

private extension SelectedSeat {
    var only: [SelectedSeat] { [self] }
}
