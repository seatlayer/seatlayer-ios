import CoreGraphics
import XCTest
@testable import SeatLayer

/// An event with a ticket offer: the banner in the page's words, and the mark
/// and the price before the offer beside each price it sets.
final class PickerOfferTests: XCTestCase {
    // MARK: - The page

    /// The offer as a page writes it.
    private let early: JSONValue = [
        "running": true,
        "earlyBird": true,
        "name": "Early bird",
        "kicker": "Current ticket offer",
        "line": "€60 · 12 available · 2d 5h left",
        "detail": "Seats at this price are limited.",
        "detailLabel": "How the Early bird offer works",
    ]

    /// An offer on some ticket types only.
    private let types: JSONValue = [
        "running": true,
        "earlyBird": false,
        "name": "Members week",
        "kicker": nil,
        "line": "2d 5h left",
        "detail": nil,
        "detailLabel": nil,
    ]

    private let setsPrice: JSONValue = [
        "name": "Early bird", "earlyBird": true, "previousPrice": 75,
    ]

    /// A venue with two prices. The offer sets the first of them, and with it
    /// the price of its adult ticket.
    private func snapshot(
        offer: JSONValue? = nil,
        category: JSONValue? = nil,
        adult: JSONValue? = nil,
        free: Int = 40,
        additions: [String: JSONValue] = [:]
    ) throws -> SeatLayerPickerSnapshot {
        var adultType: [String: JSONValue] = ["id": "adult", "name": "Adult", "price": 60]
        adultType["onOffer"] = adult
        var standard: [String: JSONValue] = [
            "key": "standard",
            "label": "Standard",
            "price": 60,
            "priceMin": 60,
            "priceMax": 60,
            "free": .int(free),
            "tiers": .array([
                .object(adultType),
                ["id": "child", "name": "Child", "price": 30],
            ]),
        ]
        standard["onOffer"] = category
        var fields: [String: JSONValue] = [
            "catalog": ["categories": .array([
                .object(standard),
                ["key": "balcony", "label": "Balcony", "price": 40],
            ])],
        ]
        fields["offer"] = offer
        fields.merge(additions) { _, added in added }
        return try XCTUnwrap(decodeSeatLayerPickerSnapshot(
            PickerPage.snapshot(revision: 1, additions: fields)
        ))
    }

    // MARK: - What the page says

    func testReadsTheOffersWordsItsMarksAndItsPrices() throws {
        let page = try snapshot(offer: early, category: setsPrice, adult: setsPrice)

        XCTAssertEqual(page.offer, SeatLayerTicketOffer(
            earlyBird: true,
            name: "Early bird",
            kicker: "Current ticket offer",
            line: "€60 · 12 available · 2d 5h left",
            detail: "Seats at this price are limited.",
            detailLabel: "How the Early bird offer works"
        ))
        let sets = SeatLayerPriceOffer(name: "Early bird", earlyBird: true, previousPrice: 75)
        XCTAssertEqual(page.categories[0].onOffer, sets)
        XCTAssertEqual(page.categories[0].tiers.map(\.onOffer), [sets, nil])
        XCTAssertNil(page.categories[1].onOffer)
    }

    func testAnOlderPageHasNoOffer() throws {
        let page = try snapshot()
        XCTAssertNil(page.offer)
        XCTAssertNil(page.categories[0].onOffer)
        XCTAssertNil(try snapshot(offer: .null).offer)
    }

    func testWhatCannotBeReadIsLeftOut() throws {
        XCTAssertNil(decodeSeatLayerTicketOffer("soon"))
        XCTAssertNil(decodeSeatLayerTicketOffer(["line": "2d 5h left"]))
        XCTAssertNil(decodeSeatLayerPriceOffer("Early bird"))

        let odd = try XCTUnwrap(decodeSeatLayerTicketOffer([
            "name": "Spring", "running": "yes", "kicker": " ", "line": 4,
        ]))
        XCTAssertEqual(odd, SeatLayerTicketOffer(name: "Spring"))

        // An offer the organizer gave no name still has the price before it.
        XCTAssertEqual(
            decodeSeatLayerPriceOffer(["name": nil, "previousPrice": 75]),
            SeatLayerPriceOffer(previousPrice: 75)
        )
    }

    func testAnOfferThatCannotBeReadDoesNotCostItsTicketType() throws {
        let tiers = try snapshot(offer: early, adult: "Early bird").categories[0].tiers
        XCTAssertEqual(tiers.map(\.id), ["adult", "child"])
        XCTAssertNil(tiers[0].onOffer)
    }

    func testATicketTypeKeepsItsOfferWhenItIsStored() throws {
        let type = CategoryTier(
            id: "adult",
            name: "Adult",
            price: 60,
            onOffer: SeatLayerPriceOffer(name: "Early bird", earlyBird: true, previousPrice: 75)
        )
        let stored = try JSONEncoder().encode(type)
        XCTAssertEqual(try JSONDecoder().decode(CategoryTier.self, from: stored), type)
    }

    // MARK: - The offer of one price

    func testNamesTheOfferOfAPriceByCategoryAndByTicketType() throws {
        // On ticket types only, the category itself has no price before.
        let page = try snapshot(
            offer: types,
            category: ["name": "Members week", "earlyBird": false, "previousPrice": nil],
            adult: ["name": "Members week", "earlyBird": false, "previousPrice": 75]
        )
        XCTAssertEqual(page.priceOffer(of: "standard")?.name, "Members week")
        XCTAssertNil(page.priceOffer(of: "standard")?.previousPrice)
        XCTAssertEqual(page.priceOffer(of: "standard", tierId: "adult")?.previousPrice, 75)
        XCTAssertNil(page.priceOffer(of: "standard", tierId: "child"))
        XCTAssertNil(page.priceOffer(of: "balcony"))
        XCTAssertNil(page.priceOffer(of: "gone", tierId: "adult"))
        XCTAssertNil(page.priceOffer(of: nil))
    }

    func testACartLineHasTheOfferOfItsTicketTypeAndASuiteHasNone() throws {
        func item(_ label: String, _ more: [String: JSONValue]) -> JSONValue {
            var line: [String: JSONValue] = [
                "label": .string(label),
                "seatId": .string("id-" + label),
                "objectId": .string("id-" + label),
                "objectType": "seat",
                "categoryKey": "standard",
                "unitPrice": 60,
                "currency": "EUR",
                "quantity": 1,
            ]
            line.merge(more) { _, added in added }
            return .object(line)
        }
        let page = try snapshot(
            offer: early,
            category: setsPrice,
            adult: setsPrice,
            additions: ["cart": [
                "currency": "EUR",
                "quantity": 3,
                "total": 180,
                "items": .array([
                    item("A-1", ["tierId": "adult"]),
                    item("A-2", ["tierId": "child"]),
                    item("A-3", ["suiteId": "s", "suite": ["id": "s", "name": "Box", "seats": 1]]),
                ]),
            ]]
        )
        XCTAssertEqual(page.cartLines.map(\.label), ["A-1", "A-2", "A-3"])
        XCTAssertEqual(
            page.cartLines.map { page.priceOffer(of: $0)?.name },
            ["Early bird", nil, nil]
        )
    }

    // MARK: - The price chips and the price list

    private func chips(_ page: SeatLayerPickerSnapshot) -> [SeatLayerPickerLegendChip] {
        SeatLayerPickerLegendModel.chips(
            snapshot: page,
            compact: true,
            currency: "EUR",
            allPricesLabel: "All prices",
            amount: { "€\(Int($0))" },
            soldOutSuffix: "Sold out",
            countsSeats: true
        )
    }

    private func rows(_ page: SeatLayerPickerSnapshot) -> [SeatLayerPickerPriceRow] {
        SeatLayerPickerPanelModel.priceRows(
            snapshot: page,
            amount: { "€\(Int($0))" },
            soldOutSuffix: "Sold out",
            countsSeats: true
        )
    }

    func testAPriceOnOfferHasThePriceBeforeItAndSaysTheOffer() throws {
        let page = try snapshot(offer: early, category: setsPrice)

        XCTAssertEqual(chips(page).map(\.label), ["All prices", "€60", "€40"])
        XCTAssertEqual(chips(page).map(\.previousPrice), [nil, "€75", nil])
        XCTAssertEqual(
            chips(page).map(\.accessibilityLabel),
            ["All prices", "Standard — €60, Early bird", "Balcony — €40"]
        )
        XCTAssertEqual(rows(page).map(\.previousAmount), ["€75", nil])
        XCTAssertEqual(rows(page).map { $0.offer?.name }, ["Early bird", nil])
        XCTAssertEqual(rows(page)[0].accessibilityLabel, "Standard — €60, Early bird")
    }

    func testASoldOutPriceHasNeitherTheMarkNorThePriceBefore() throws {
        let page = try snapshot(offer: early, category: setsPrice, free: 0)

        XCTAssertNil(chips(page)[1].previousPrice)
        XCTAssertNil(rows(page)[0].previousAmount)
        XCTAssertNil(rows(page)[0].offer)
        XCTAssertEqual(rows(page)[0].accessibilityLabel, "Standard — €60, Early bird, Sold out")
    }

    func testWithoutAnOfferThePricesAreAsBefore() throws {
        let page = try snapshot()
        XCTAssertEqual(chips(page).map(\.previousPrice), [nil, nil, nil])
        XCTAssertEqual(rows(page).map(\.previousAmount), [nil, nil])
        XCTAssertEqual(rows(page)[0].accessibilityLabel, "Standard — €60")
    }

    // MARK: - The banner

    func testTheBannerIsReadAsOne() throws {
        XCTAssertEqual(
            try snapshot(offer: early).offer?.spoken,
            "Current ticket offer, Early bird, €60 · 12 available · 2d 5h left"
        )
        XCTAssertEqual(try snapshot(offer: types).offer?.spoken, "Members week, 2d 5h left")
        XCTAssertEqual(SeatLayerTicketOffer(name: "Spring").spoken, "Spring")
    }

    func testTheWordsOverTheNameReadOnTheirGroundInBothAppearances() throws {
        for (mode, tokens) in [
            ("light", SeatLayerPickerLightColorTokens.all),
            ("dark", SeatLayerPickerDarkColorTokens.all),
        ] {
            func color(_ role: String) throws -> SeatLayerPickerInkColor {
                try XCTUnwrap(SeatLayerPickerInkColor(hex: try XCTUnwrap(tokens[role])), role)
            }
            for earlyBird in [true, false] {
                let paint = seatLayerPickerOfferInk(
                    earlyBird: earlyBird,
                    gold: try color("offerGold"),
                    accent: try color("accent"),
                    page: try color(mode == "dark" ? "surface" : "background"),
                    surface: try color("surface"),
                    divider: try color("divider"),
                    text: try color("text")
                )
                for ground in [paint.ground, paint.groundEnd] {
                    XCTAssertGreaterThanOrEqual(
                        SeatLayerPickerInk.contrastRatio(paint.ink, ground),
                        4.5,
                        "\(mode), early bird: \(earlyBird)"
                    )
                }
                // Only the early bird's ground fades.
                XCTAssertEqual(paint.ground != paint.groundEnd, earlyBird)
                XCTAssertNotEqual(paint.border, paint.ground)
            }
        }
    }

    func testTheOpenSheetHasRoomForTheBannerOverTheCards() {
        let most = SeatLayerPickerCartBar.listMaxHeight
        func height(_ offer: Double, _ cart: Double, tickets: Bool) -> Double {
            seatLayerPickerOpenRegionHeight(offer: offer, cart: cart, hasTickets: tickets)
        }
        // The cards keep their own bound, and the banner comes on top of it.
        XCTAssertEqual(height(90, 600, tickets: true), 90 + most)
        XCTAssertEqual(height(90, 70, tickets: true), 160)
        XCTAssertEqual(height(0, 600, tickets: true), most)
        // The empty cart's tray has no bound of its own.
        XCTAssertEqual(height(90, 300, tickets: false), 390)
    }

    // MARK: - The marks

    func testTheMarksFillTheirOwnBoxes() {
        let tag = SeatLayerPickerOfferArt.tag.boundingBoxOfPath
        XCTAssertEqual(tag.minX, 3, accuracy: 0.05)
        XCTAssertEqual(tag.minY, 4, accuracy: 0.05)
        XCTAssertLessThan(max(tag.maxX, tag.maxY), CGFloat(SeatLayerPickerOfferArt.tagBox))

        let bird = SeatLayerPickerOfferArt.earlyBird
        let box = bird.boundingBoxOfPath
        let side = CGFloat(SeatLayerPickerOfferArt.earlyBirdBox)
        XCTAssertEqual(box.minX, 0, accuracy: 0.05)
        XCTAssertEqual(box.minY, 0, accuracy: 0.05)
        XCTAssertEqual(box.maxX, side, accuracy: 0.05)
        XCTAssertEqual(box.maxY, side, accuracy: 0.05)
        // The per cent sign is cut out of the tag: a ring around each dot, and
        // the bar between them.
        XCTAssertTrue(bird.contains(CGPoint(x: 16, y: 10.3)))
        XCTAssertFalse(bird.contains(CGPoint(x: 16, y: 8.3)))
        XCTAssertFalse(bird.contains(CGPoint(x: 16, y: 16)))
        XCTAssertTrue(bird.contains(CGPoint(x: 16, y: 14.2)))
    }
}
