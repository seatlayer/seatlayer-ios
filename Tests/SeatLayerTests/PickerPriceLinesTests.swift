import XCTest
@testable import SeatLayer

/// What the prices say on the phone's chips and in the wide list: the prices of
/// the places on sale, whole suites as one, and "Free".
final class PickerPriceLinesTests: XCTestCase {
    // MARK: - The page

    private func category(
        _ key: String,
        _ label: String,
        price: Double = 0,
        from: Double? = nil,
        to: Double? = nil,
        suites: JSONValue? = nil,
        onOffer: JSONValue? = nil,
        free: Int? = nil,
        tiers: [JSONValue] = []
    ) -> JSONValue {
        var fields: [String: JSONValue] = [
            "key": .string(key),
            "label": .string(label),
            "color": "#635BFF",
            "price": .double(price),
            "available": 40,
            "notForSale": false,
            "tiers": .array(tiers),
        ]
        if let from { fields["priceMin"] = .double(from) }
        if let to { fields["priceMax"] = .double(to) }
        if let suites { fields["wholeSuites"] = suites }
        if let onOffer { fields["onOffer"] = onOffer }
        if let free { fields["free"] = .int(free) }
        return .object(fields)
    }

    private func suites(
        beside: Bool = false,
        from: Double? = nil,
        to: Double? = nil,
        text: String? = nil
    ) -> JSONValue {
        var fields: [String: JSONValue] = [
            "label": "Whole suite",
            "beside": .bool(beside),
            "priceMin": .null,
            "priceMax": .null,
            "priceText": .null,
        ]
        if let from { fields["priceMin"] = .double(from) }
        if let to { fields["priceMax"] = .double(to) }
        if let text { fields["priceText"] = .string(text) }
        return .object(fields)
    }

    /// A category of each kind.
    private var hall: [JSONValue] {
        [
            category("stalls", "Stalls", price: 30, from: 30, to: 40),
            category("balcony", "Balcony", price: 0, from: 0, to: 0),
            category(
                "suites", "Suites", price: 600, from: 600, to: 600,
                suites: suites(beside: true, from: 9_000, to: 12_000)
            ),
            category("loge", "Loges", price: 600, suites: suites(text: "On request")),
            category("press", "Terrace"),
        ]
    }

    private let earlyBird: JSONValue = [
        "name": "Early bird", "earlyBird": true, "previousPrice": 750,
    ]

    private func snapshot(
        _ categories: [JSONValue],
        filter: [String] = []
    ) throws -> SeatLayerPickerSnapshot {
        let page = PickerPage.snapshot(revision: 1, additions: [
            "catalog": ["categories": .array(categories)],
            "map": [
                "rung": "zones",
                "buyerView": "map",
                "categoryFilter": .array(filter.map(JSONValue.string)),
            ],
        ])
        return try XCTUnwrap(decodeSeatLayerPickerSnapshot(page))
    }

    private func read(_ raw: JSONValue) throws -> SeatLayerPickerCategory {
        let page = try snapshot([raw])
        return try XCTUnwrap(page.categories.first)
    }

    // MARK: - What the picker draws from it

    /// An amount as the picker's own function writes it, in English.
    private func money(
        _ amount: Double,
        pricing: SeatLayerPickerPricing? = nil
    ) -> String {
        formatSeatLayerPickerMoney(
            amount,
            currency: "EUR",
            locale: Locale(identifier: "en_US"),
            pricing: pricing,
            free: SeatLayerPickerStrings().text(.free)
        )
    }

    private func rows(
        _ page: SeatLayerPickerSnapshot,
        pricing: SeatLayerPickerPricing? = nil,
        countsSeats: Bool = false
    ) -> [SeatLayerPickerPriceRow] {
        SeatLayerPickerPanelModel.priceRows(
            snapshot: page,
            amount: { money($0, pricing: pricing) },
            soldOutSuffix: "Sold out",
            countsSeats: countsSeats
        )
    }

    private func chips(
        _ page: SeatLayerPickerSnapshot,
        compact: Bool = true,
        countsSeats: Bool = false
    ) -> [SeatLayerPickerLegendChip] {
        SeatLayerPickerLegendModel.chips(
            snapshot: page,
            compact: compact,
            currency: "EUR",
            allPricesLabel: "All prices",
            amount: { money($0) },
            soldOutSuffix: "Sold out",
            countsSeats: countsSeats
        )
    }

    // MARK: - A category

    func testACategoryHasThePricesThePageCountedBeforeItsOwn() throws {
        let one = try read(category("a", "A", price: 30, from: 12, to: 90))
        XCTAssertEqual(one.priceMin, 12)
        XCTAssertEqual(one.priceMax, 90)
        XCTAssertTrue(one.hasPrice)
        XCTAssertNil(one.wholeSuites)
    }

    func testOnAnOlderPageItHasItsOwnAndThoseOfItsTicketTypes() throws {
        let own = try read(category("a", "A", price: 30))
        XCTAssertEqual(own.priceMin, 30)
        XCTAssertEqual(own.priceMax, 30)
        XCTAssertTrue(own.hasPrice)

        let types = try read(category("a", "A", price: 30, tiers: [
            ["id": "x", "name": "X", "price": 30],
            ["id": "y", "name": "Y", "price": 20],
        ]))
        XCTAssertEqual(types.priceMin, 20)
        XCTAssertEqual(types.priceMax, 30)
    }

    func testACategoryAtZeroIsFreeOnlyWhereThePageCountedIt() throws {
        XCTAssertTrue(try read(category("a", "A", from: 0, to: 0)).hasPrice)
        XCTAssertFalse(try read(category("a", "A")).hasPrice)
    }

    func testACategorySaysWhatItsWholeSuitesCostOrThatBuyersAsk() throws {
        XCTAssertEqual(
            try read(hall[2]).wholeSuites,
            SeatLayerCategorySuites(
                label: "Whole suite", beside: true, priceMin: 9_000, priceMax: 12_000
            )
        )
        XCTAssertEqual(
            try read(hall[3]).wholeSuites,
            SeatLayerCategorySuites(label: "Whole suite", priceText: "On request")
        )
        // One price alone is both ends.
        XCTAssertEqual(
            decodeSeatLayerCategorySuites(["label": "Suite", "priceMin": 900])?.priceMax, 900
        )
    }

    func testWholeSuitesThatCannotBeReadAreLeftOut() {
        XCTAssertNil(decodeSeatLayerCategorySuites(nil))
        XCTAssertNil(decodeSeatLayerCategorySuites("yes"))
        XCTAssertNil(decodeSeatLayerCategorySuites(["label": "Suite"]))
        XCTAssertNil(decodeSeatLayerCategorySuites(["label": "", "priceMin": 900]))
        XCTAssertNil(decodeSeatLayerCategorySuites(["priceMin": 900]))
    }

    // MARK: - The wide list

    func testTheWideListPrintsBothEndsAndALineForWholeSuites() throws {
        let page = try snapshot(hall)
        XCTAssertEqual(rows(page).map(\.name), [
            "Stalls", "Balcony", "Suites", "Whole suite", "Loges", "Terrace",
        ])
        XCTAssertEqual(rows(page).map(\.amount), [
            "€30–€40", "Free", "€600", "€9,000–€12,000", "On request", nil,
        ])
        XCTAssertEqual(rows(page).map(\.accessibilityLabel), [
            "Stalls — €30–€40",
            "Balcony — Free",
            "Suites — €600",
            "Whole suite — €9,000–€12,000",
            "Loges — On request",
            "Terrace",
        ])
        XCTAssertEqual(SeatLayerPickerPanelModel.pricesHeading(page), .ticketPrices)
    }

    func testEitherLineOfACategoryIsTheSameFilter() throws {
        let page = try snapshot(hall, filter: ["suites"])
        XCTAssertEqual(rows(page).map(\.categoryKey), [
            "stalls", "balcony", "suites", "suites", "loge", "press",
        ])
        XCTAssertEqual(rows(page).map(\.selected), [false, false, true, true, false, false])
        XCTAssertEqual(chips(page).map(\.selected), [
            false, false, false, true, true, false, false,
        ])
        XCTAssertEqual(rows(page)[2].colorHex, rows(page)[3].colorHex)
        // Each is a view of its own.
        XCTAssertEqual(Set(rows(page).map(\.id)).count, 6)
        XCTAssertEqual(Set(chips(page).map(\.id)).count, 7)
    }

    // MARK: - The chips

    func testAChipPrintsTheFloor() throws {
        let page = try snapshot(hall)
        XCTAssertEqual(chips(page).map(\.label), [
            "All prices", "€30+", "Free", "€600", "€9,000+", "On request", "Terrace",
        ])
        XCTAssertEqual(chips(page).map(\.accessibilityLabel), [
            "All prices",
            "Stalls — €30+",
            "Balcony — Free",
            "Suites — €600",
            "Whole suite — €9,000+",
            "Loges — On request",
            "Terrace",
        ])
    }

    func testAChipWithRoomNamesTheWholeSuites() throws {
        let labels = chips(try snapshot(hall), compact: false).map(\.label)
        XCTAssertEqual(labels[3], "Suites · €600")
        XCTAssertEqual(labels[4], "Whole suite · €9,000+")
        XCTAssertEqual(labels[5], "Loges · On request")
        XCTAssertEqual(labels[6], "Terrace")
    }

    func testTheAmountOfACategoryIsTheFloorOfItsFirstLine() throws {
        let amounts = try hall.map { raw in
            SeatLayerPickerLegendModel.amountText(try read(raw), amount: { money($0) })
        }
        XCTAssertEqual(amounts, ["€30+", "Free", "€600", "On request", nil])
    }

    // MARK: - Offers and sold-out prices

    func testAnOfferBelongsToTheCategorysOwnLine() throws {
        let page = try snapshot([
            category(
                "suites", "Suites", price: 600, from: 600, to: 600,
                suites: suites(beside: true, from: 9_000, to: 12_000),
                onOffer: earlyBird
            ),
            category(
                "loge", "Loges", price: 600,
                suites: suites(text: "On request"),
                onOffer: earlyBird
            ),
        ])
        XCTAssertEqual(rows(page).map { $0.offer?.name }, ["Early bird", nil, nil])
        XCTAssertEqual(rows(page).map(\.previousAmount), ["€750", nil, nil])
        XCTAssertEqual(chips(page).map(\.previousPrice), [nil, "€750", nil, nil])
        XCTAssertEqual(rows(page).map(\.accessibilityLabel), [
            "Suites — €600, Early bird",
            "Whole suite — €9,000–€12,000",
            "Loges — On request",
        ])
    }

    func testBothLinesOfASoldOutCategoryAreSoldOut() throws {
        let page = try snapshot([
            category(
                "suites", "Suites", price: 600, from: 600, to: 600,
                suites: suites(beside: true, from: 9_000, to: 12_000),
                free: 0
            ),
            category("stalls", "Stalls", price: 30, from: 30, to: 40, free: 12),
        ])
        XCTAssertEqual(rows(page, countsSeats: true).map(\.soldOut), [true, true, false])
        XCTAssertEqual(chips(page, countsSeats: true).map(\.soldOut), [false, true, true, false])
        XCTAssertEqual(
            rows(page, countsSeats: true)[1].accessibilityLabel,
            "Whole suite — €9,000–€12,000, Sold out"
        )
        XCTAssertEqual(rows(page).map(\.soldOut), [false, false, false])
    }

    // MARK: - Free

    func testWhereEverythingIsFreeTheListNamesCategoriesOnly() throws {
        let page = try snapshot([
            category("a", "Stalls", from: 0, to: 0, onOffer: earlyBird),
            category("b", "Balcony", from: 0, to: 0),
        ])
        XCTAssertEqual(SeatLayerPickerPanelModel.pricesHeading(page), .seatCategories)
        XCTAssertEqual(rows(page).map(\.name), ["Stalls", "Balcony"])
        XCTAssertEqual(rows(page).map(\.amount), [nil, nil])
        XCTAssertEqual(rows(page).map(\.offer), [nil, nil])
        XCTAssertEqual(rows(page).map(\.previousAmount), [nil, nil])
        XCTAssertEqual(rows(page).map(\.accessibilityLabel), ["Stalls", "Balcony"])
        XCTAssertEqual(chips(page).map(\.label), ["All prices", "Stalls", "Balcony"])
    }

    func testASuiteOnSaleIsNotFree() throws {
        let page = try snapshot([
            category("a", "Stalls", from: 0, to: 0),
            category("b", "Loges", suites: suites(text: "On request")),
        ])
        XCTAssertEqual(SeatLayerPickerPanelModel.pricesHeading(page), .ticketPrices)
        XCTAssertEqual(rows(page).map(\.amount), ["Free", "On request"])
    }

    func testAnAppThatFormatsAmountsWritesZeroItself() throws {
        let points = SeatLayerPickerPricing(formatter: { amount, _ in "\(Int(amount)) pts" })
        let labels = rows(try snapshot(hall), pricing: points).map(\.accessibilityLabel)
        XCTAssertEqual(labels[0], "Stalls — 30 pts–40 pts")
        XCTAssertEqual(labels[1], "Balcony — 0 pts")
    }

    func testOnlyAnAmountOfExactlyZeroIsFree() {
        XCTAssertEqual(money(0), "Free")
        XCTAssertEqual(money(0.5), "€0.50")
        // No number is no price, and no gift.
        XCTAssertEqual(money(.nan), "€0")
        // What the app does not write, the picker does.
        XCTAssertEqual(money(0, pricing: SeatLayerPickerPricing(formatter: { _, _ in " " })), "Free")
        // The plain formatter has no words.
        XCTAssertEqual(
            formatSeatLayerPickerMoney(
                0, currency: "EUR", locale: Locale(identifier: "en_US"), pricing: nil
            ),
            "€0"
        )
    }

    func testTheWordsAreInThePickersLanguage() {
        let german = SeatLayerPickerStrings(localeIdentifier: "de")
        XCTAssertEqual(german.text(.free), "Kostenlos")
        XCTAssertEqual(german.text(.seatCategories), "Platzkategorien")
        XCTAssertEqual(SeatLayerPickerStrings().text(.seatCategories), "Seat categories")
        XCTAssertEqual(SeatLayerPickerStrings(overrides: [.free: "On us"]).text(.free), "On us")
    }
}
