import XCTest
@testable import SeatLayer

final class PickerProjectionTests: XCTestCase {
    func testConfirmedCartUsesPerLineAddressing() throws {
        let lines = [
            line(key: "one", label: "same", price: 25, seatId: "seat-1"),
            line(key: "two", label: "same", price: 30, seatId: "seat-2"),
            line(key: "three", label: "same", price: 20, seatId: nil),
            line(key: "four", label: "other", price: 15, seatId: nil),
        ]
        let pending = try selectedSeat(id: "seat-2", label: "same", objectId: "row")

        let projection = SeatLayerPickerProjections.confirmedCart(lines, pending: pending)

        XCTAssertEqual(projection.items.map { $0.lineKey }, ["one", "four"])
        XCTAssertEqual(projection.totals.quantity, 2)
        XCTAssertEqual(projection.totals.total, 40)
    }

    func testMixedCurrenciesNeverProduceOneDisplayCurrency() {
        let projection = SeatLayerPickerProjections.totals([
            line(key: "ga", objectType: "ga", price: 12, currency: "EUR", quantity: 3),
            line(key: "table", objectType: "table", price: 20, currency: "USD", quantity: 4),
        ])

        XCTAssertEqual(projection.quantity, 7)
        XCTAssertEqual(projection.total, 116)
        XCTAssertNil(projection.currency)
        XCTAssertTrue(projection.hasMixedCurrencies)
    }

    func testSeatRunLabelsNeverInventGaps() {
        XCTAssertEqual(
            SeatLayerPickerProjections.seatRunLabel(["1", "2", "4", "5", "6"]),
            "1, 2, 4 +2"
        )
        XCTAssertEqual(SeatLayerPickerProjections.seatRunLabel(["1", "1", "2"]), "1, 1, 2")
        XCTAssertEqual(SeatLayerPickerProjections.seatRunLabel(["A", "C", "E", "G"]), "A, C, E +1")
    }

    func testUndoRequiresSuccessfulSameSessionAbsentInventory() {
        let item = line(key: "one", label: "A-1")
        XCTAssertTrue(SeatLayerPickerProjections.canUndoRemoval(
            line: item,
            phase: .undoWindow,
            sameSession: true,
            stillAbsent: true
        ))
        XCTAssertFalse(SeatLayerPickerProjections.canUndoRemoval(
            line: item,
            phase: .awaitingRemove,
            sameSession: true,
            stillAbsent: true
        ))
        XCTAssertFalse(SeatLayerPickerProjections.canUndoRemoval(
            line: item,
            phase: .undoWindow,
            sameSession: false,
            stillAbsent: true
        ))
    }

    func testStructuralSelectionIdentityMatchesNeutralJSONForm() throws {
        let seat = try selectedSeat(id: "seat-1", label: "A-1", objectId: "row-a")
        XCTAssertEqual(
            SeatLayerPickerProjections.seatIdentity(seat),
            #"["seat-1","A-1","row-a"]"#
        )
    }

    func testGeneratedLocaleCatalogAndFallback() {
        XCTAssertEqual(SeatLayerPickerStrings.supportedLocales.count, 43)
        XCTAssertEqual(
            SeatLayerPickerStrings(localeIdentifier: "de-DE").text(.continueWord),
            "Weiter"
        )
        XCTAssertEqual(
            SeatLayerPickerStrings(localeIdentifier: "zh-TW").text(.continueWord),
            "繼續"
        )
        XCTAssertEqual(
            SeatLayerPickerStrings(localeIdentifier: "xx").text(.continueWord),
            "Continue"
        )
        XCTAssertTrue(SeatLayerPickerStrings(localeIdentifier: "ar-SA").usesRightToLeftLayout)
        XCTAssertTrue(SeatLayerPickerStrings(localeIdentifier: "he").usesRightToLeftLayout)
        XCTAssertFalse(SeatLayerPickerStrings(localeIdentifier: "de-DE").usesRightToLeftLayout)
        XCTAssertTrue(SeatLayerPickerStrings(localeIdentifier: "fa").usesRightToLeftLayout)
        XCTAssertFalse(SeatLayerPickerStrings(localeIdentifier: "ku").usesRightToLeftLayout)
        XCTAssertFalse(SeatLayerPickerStrings(localeIdentifier: "ku-TR").usesRightToLeftLayout)
        XCTAssertEqual(
            SeatLayerPickerStrings(localeIdentifier: "es-MX").resolvedLocale.identifier
                .replacingOccurrences(of: "_", with: "-"),
            "es-MX"
        )
        XCTAssertEqual(
            SeatLayerPickerStrings(localeIdentifier: "de-DE").text(.undo),
            "Rückgängig"
        )
        XCTAssertEqual(
            SeatLayerPickerStrings(localeIdentifier: "de-DE").findBestSeats(2),
            "2 beste Plätze finden"
        )
    }

    func testCanonicalBuilderMatrixHasExactlyTwentyNineUniqueParts() {
#if canImport(SwiftUI) && canImport(UIKit)
        XCTAssertEqual(SeatLayerPickerPart.allCases.count, 29)
        XCTAssertEqual(Set(SeatLayerPickerPart.allCases.map { $0.rawValue }).count, 29)
#endif
    }

    func testAdaptiveMapControlDefaultsMatchPhoneAndWideOwnership() {
        let chrome = SeatLayerPickerChromeOptions()
        XCTAssertFalse(chrome.showsOverview(wide: false))
        XCTAssertFalse(chrome.showsColorblind(wide: false))
        XCTAssertTrue(chrome.showsOverview(wide: true))
        for wide in [false, true] {
            XCTAssertTrue(chrome.showsZoom(wide: wide))
            XCTAssertTrue(chrome.showsFit(wide: wide))
        }
        XCTAssertTrue(chrome.showsColorblind(wide: true))

        let explicit = SeatLayerPickerChromeOptions(
            overview: true,
            zoom: false,
            colorblind: true,
            phoneOverview: true,
            phoneColorblind: true
        )
        XCTAssertTrue(explicit.showsOverview(wide: false))
        XCTAssertFalse(explicit.showsZoom(wide: true))
        XCTAssertTrue(explicit.showsColorblind(wide: false))
    }

    func testBridgeOptionsDropInvalidDurationsLimitsHoldsAndOversizedLanguageLists() {
        let options = SeatLayerPickerOptions(
            holdTtlMs: 0,
            initialHoldId: "  \n ",
            max3DSeats: -2,
            languages: (0..<65).map { "x-\($0)" }
        )

        XCTAssertNil(options.bridgeConfig["holdTtlMs"])
        XCTAssertNil(options.bridgeConfig["initialHoldId"])
        XCTAssertNil(options.bridgeConfig["max3DSeats"])
        XCTAssertNil(options.bridgeConfig["languages"])
        XCTAssertNil(options.normalizedHoldTtlMs)
    }

    func testBridgeOptionsSendTheTwo3DOptOutsOnlyWhenAsked() {
        let defaults = SeatLayerPickerOptions()
        XCTAssertNil(defaults.bridgeConfig["enable3DCrowd"])
        XCTAssertNil(defaults.bridgeConfig["touchNavigation3D"])

        let classic = SeatLayerPickerOptions(enable3DCrowd: false, touchNavigation3D: .classic)
        XCTAssertEqual(classic.bridgeConfig["enable3DCrowd"], .bool(false))
        XCTAssertEqual(classic.bridgeConfig["touchNavigation3D"]?.stringValue, "classic")
        XCTAssertEqual(
            SeatLayerPickerOptions(touchNavigation3D: .map).bridgeConfig["touchNavigation3D"]?.stringValue,
            "map"
        )
    }

    func testBridgeOptionsMake3DReadyAheadUnlessTheAppSaysNo() {
        XCTAssertEqual(SeatLayerPickerOptions().bridgeConfig["prepare3D"], .bool(true))
        XCTAssertNil(SeatLayerPickerOptions(prepare3D: false).bridgeConfig["prepare3D"])
        XCTAssertNil(SeatLayerPickerOptions(enable3D: false).bridgeConfig["prepare3D"])
    }

    func testBridgeOptionsNameTheSizeAHallOpensIn3DFrom() {
        XCTAssertEqual(SeatLayerPickerOptions(open3DFromSeats: 500).bridgeConfig["open3DFromSeats"], .int(500))
        XCTAssertNil(SeatLayerPickerOptions().bridgeConfig["open3DFromSeats"])
        XCTAssertNil(SeatLayerPickerOptions(enable3D: false, open3DFromSeats: 500).bridgeConfig["open3DFromSeats"])
    }

    func testBridgeOptionsLeaveSlow3DOnlyWhereTheAppAsksForIt() {
        XCTAssertEqual(SeatLayerPickerOptions(leaveSlow3D: true).bridgeConfig["leaveSlow3D"], .bool(true))
        XCTAssertNil(SeatLayerPickerOptions().bridgeConfig["leaveSlow3D"])
        XCTAssertNil(SeatLayerPickerOptions(enable3D: false, leaveSlow3D: true).bridgeConfig["leaveSlow3D"])
    }

    func testBridgeOptionsSayWhatThePickerOpensOnUnless3DIsOff() {
        XCTAssertEqual(SeatLayerPickerOptions().bridgeConfig["initialBuyerView"], "chart")
        XCTAssertEqual(
            SeatLayerPickerOptions(initialBuyerView: .map).bridgeConfig["initialBuyerView"],
            "map"
        )
        XCTAssertEqual(
            SeatLayerPickerOptions(initialBuyerView: .venue3D).bridgeConfig["initialBuyerView"],
            "venue3d"
        )
        XCTAssertNil(
            SeatLayerPickerOptions(enable3D: false, initialBuyerView: .venue3D)
                .bridgeConfig["initialBuyerView"]
        )
    }

    func testBridgeOptionsNormalizeHoldAndLanguagesWithoutChangingPublicIntent() {
        let options = SeatLayerPickerOptions(
            holdTtlMs: 60_000,
            initialHoldId: "  restored-hold  ",
            max3DSeats: 4,
            languages: [" en_GB ", "EN-gb", "fr", "", String(repeating: "x", count: 129)]
        )

        XCTAssertEqual(options.bridgeConfig["holdTtlMs"]?.intValue, 60_000)
        XCTAssertEqual(options.bridgeConfig["initialHoldId"]?.stringValue, "restored-hold")
        XCTAssertEqual(options.bridgeConfig["max3DSeats"]?.intValue, 4)
        XCTAssertEqual(
            options.bridgeConfig["languages"]?.arrayValue?.compactMap(\.stringValue),
            ["en-GB", "fr"]
        )
        XCTAssertEqual(options.normalizedHoldTtlMs, 60_000)
    }

    private func line(
        key: String,
        label: String = "A-1",
        objectType: String = "seat",
        price: Double = 25,
        currency: String = "EUR",
        quantity: Int = 1,
        seatNumber: String = "1",
        seatId: String? = nil
    ) -> SeatLayerPickerCartLine {
        SeatLayerPickerCartLine(
            lineKey: key,
            label: label,
            displayLabel: nil,
            displayType: nil,
            objectId: "object-\(key)",
            objectType: objectType,
            categoryKey: "standard",
            tierId: nil,
            tierName: nil,
            unitPrice: price,
            currency: currency,
            quantity: quantity,
            seatId: seatId,
            sectionLabel: "Gallery",
            rowLabel: "A",
            seatNumber: seatNumber
        )
    }

    private func selectedSeat(id: String, label: String, objectId: String) throws -> SelectedSeat {
        try JSONDecoder().decode(
            SelectedSeat.self,
            from: Data(#"{"id":"\#(id)","label":"\#(label)","objectId":"\#(objectId)"}"#.utf8)
        )
    }
}

final class PickerHostPricingTests: XCTestCase {
    func testThePricesGoToThePageAtLoadInItsOwnShape() {
        let options = SeatLayerPickerOptions(pricing: SeatLayerPickerPricing(
            categories: [
                "stalls": SeatLayerCategoryPricing(base: 45),
                "circle": SeatLayerCategoryPricing(base: 30, tiers: ["adult": 30, "child": 15]),
                "box": SeatLayerCategoryPricing(tiers: ["adult": 90]),
            ],
            objects: [
                "Stalls-A-1": SeatLayerSeatPricing(55),
                "Box-1": .tiers(["adult": 120]),
            ]
        ))

        XCTAssertEqual(options.bridgeConfig["pricing"], .object([
            "prices": .object([
                "stalls": .double(45),
                "circle": .object([
                    "base": .double(30),
                    "tiers": .object(["adult": .double(30), "child": .double(15)]),
                ]),
                "box": .object(["tiers": .object(["adult": .double(90)])]),
            ]),
            "objects": .object([
                "Stalls-A-1": .double(55),
                "Box-1": .object(["tiers": .object(["adult": .double(120)])]),
            ]),
        ]))
    }

    func testWhatIsNotAPriceStaysOffTheWire() {
        let pricing = SeatLayerPickerPricing(
            categories: [
                "stalls": SeatLayerCategoryPricing(base: -1),
                "circle": SeatLayerCategoryPricing(base: .nan, tiers: ["adult": .infinity, "child": 15]),
                "": SeatLayerCategoryPricing(base: 10),
            ],
            objects: ["Stalls-A-1": .tiers(["": 5])]
        )

        XCTAssertEqual(pricing.bridgeValue, .object([
            "prices": .object(["circle": .object(["tiers": .object(["child": .double(15)])])]),
        ]))
        // Nothing usable sends no pricing at all, and the chart keeps its own.
        let nothing = SeatLayerPickerOptions(pricing: SeatLayerPickerPricing(
            categories: ["stalls": SeatLayerCategoryPricing(base: -1)]
        ))
        XCTAssertNil(nothing.bridgeConfig["pricing"])
        XCTAssertNil(SeatLayerPickerOptions().bridgeConfig["pricing"])
        XCTAssertNil(SeatLayerPickerOptions(pricing: SeatLayerPickerPricing(
            formatter: { amount, _ in "\(amount)" }
        )).bridgeConfig["pricing"])
    }

    func testPricingIsEqualWhenItsPricesAndFormatterAre() {
        let stalls = SeatLayerPickerPricing(categories: ["stalls": SeatLayerCategoryPricing(base: 45)])
        XCTAssertEqual(stalls, SeatLayerPickerPricing(categories: ["stalls": SeatLayerCategoryPricing(base: 45)]))
        XCTAssertNotEqual(stalls, SeatLayerPickerPricing(categories: ["stalls": SeatLayerCategoryPricing(base: 50)]))
        XCTAssertNotEqual(stalls, SeatLayerPickerPricing(objects: ["Stalls-A-1": SeatLayerSeatPricing(45)]))
    }

    func testASelectedSeatNamesItsLevelOnAChartWithSeveral() throws {
        let seat = try JSONDecoder().decode(SelectedSeat.self, from: Data("""
        {"id": "s1", "label": "Circle-A-1", "floorId": "fl_circle", "levelName": "Circle"}
        """.utf8))
        XCTAssertEqual(seat.floorId, "fl_circle")
        XCTAssertEqual(seat.levelName, "Circle")

        // A level the chart does not name is not guessed from its id.
        let unnamed = try JSONDecoder().decode(SelectedSeat.self, from: Data("""
        {"id": "s2", "label": "A-1", "floorId": "fl_1"}
        """.utf8))
        XCTAssertEqual(unnamed.floorId, "fl_1")
        XCTAssertNil(unnamed.levelName)
    }
}
