import XCTest
@testable import SeatLayer

/// The one list of what a seat's own attributes say, and the colours it says
/// them in.
final class PickerSeatNoteTests: XCTestCase {
    private let strings = SeatLayerPickerStrings()

    private func rows(
        accessibility: [String]? = nil,
        wheelchairSpaceType: String? = nil,
        commercial: SeatCommercialAttributes? = nil,
        aisle: Bool = false,
        boothType: String? = nil,
        entrance: String? = nil
    ) -> [SeatLayerSeatNote] {
        seatLayerSeatNoteRows(
            strings: strings,
            accessibility: accessibility,
            wheelchairSpaceType: wheelchairSpaceType,
            commercial: commercial,
            aisle: aisle,
            boothType: boothType,
            entrance: entrance
        )
    }

    func testEveryAttributeInOneFixedReadingOrder() {
        let list = rows(
            accessibility: ["hearing", "companion"],
            wheelchairSpaceType: "no-seat",
            commercial: .init(
                restrictedView: true,
                obstructedView: true,
                premium: true,
                note: nil
            ),
            aisle: true,
            boothType: "corner",
            entrance: "Gate B"
        )
        XCTAssertEqual(list.map(\.key), [
            "booth:corner",
            "access:hearing",
            "access:companion",
            "wheelchair:no-seat",
            "place:aisle",
            "mark:restrictedView",
            "mark:obstructedView",
            "mark:premium",
            "place:entrance",
        ])
        XCTAssertEqual(rows(), [], "a seat with nothing to say says nothing")
    }

    /// Where a seat is, in the page's own fields: at an aisle, in which kind of
    /// booth, and by which way in.
    func testWhereASeatIsIsReadFromThePage() throws {
        let seat = try JSONDecoder().decode(SelectedSeat.self, from: Data(
            #"{"id":"s1","label":"A-1","aisle":true,"boothType":"island","entrance":" Gate B "}"#.utf8
        ))
        let list = seatLayerSeatNotes(for: seat, strings: strings)
        XCTAssertEqual(list.map(\.title), ["Island booth · 4 open sides", "Aisle seat", "Entrance"])
        XCTAssertEqual(list.last?.note, "Gate B")
        XCTAssertTrue(list.allSatisfy { $0.tone == .place })
        // An app can leave the way in out, and nothing else with it.
        XCTAssertEqual(
            seatLayerSeatNotes(for: seat, strings: strings, showEntrance: false).map(\.key),
            ["booth:island", "place:aisle"]
        )
    }

    /// A kind of booth this build has no words for is not spelled out in the
    /// page's own code, and an entrance without a name is none.
    func testAKindWithoutWordsAndAnEmptyEntranceSayNothing() {
        XCTAssertEqual(rows(boothType: "hexagonal", entrance: "  "), [])
        for type in ["inline", "corner", "peninsula", "island"] {
            XCTAssertEqual(rows(boothType: type).count, 1, type)
        }
    }

    /// A seat behind both a rail and a pillar used to be told about the rail
    /// and never about the pillar.
    func testRestrictedAndObstructedEachGetARow() {
        let list = rows(commercial: .init(
            restrictedView: true,
            obstructedView: true,
            premium: nil,
            note: nil
        ))
        XCTAssertEqual(list.count, 2)
        XCTAssertTrue(list.allSatisfy { $0.tone == .warn })
        XCTAssertNotEqual(list[0].title, list[1].title)
    }

    /// "Empty wheelchair space" already says everything "wheelchair" would,
    /// and more precisely; listing both is one seat explained twice.
    func testTheProvisionReplacesTheAccommodationRatherThanJoiningIt() {
        let list = rows(accessibility: ["wheelchair"], wheelchairSpaceType: "no-seat")
        XCTAssertEqual(list.map(\.key), ["wheelchair:no-seat"])
        XCTAssertEqual(list[0].iconKey, "wheelchair")

        let seated = rows(accessibility: ["wheelchair"], wheelchairSpaceType: "seat-present")
        XCTAssertEqual(seated.map(\.key), ["wheelchair:seat-present"])

        // With no provision the accommodation stands on its own.
        XCTAssertEqual(rows(accessibility: ["wheelchair"]).map(\.key), ["access:wheelchair"])
    }

    /// An organizer writing "pillar at the aisle end" is explaining the
    /// restriction, not adding a second unrelated fact.
    func testTheOrganizersSentenceHangsOnTheMarkItExplains() {
        let explained = rows(commercial: .init(
            restrictedView: true,
            obstructedView: nil,
            premium: nil,
            note: "  Pillar at the aisle end  "
        ))
        XCTAssertEqual(explained.count, 1)
        XCTAssertEqual(explained[0].key, "mark:restrictedView")
        XCTAssertEqual(explained[0].note, "Pillar at the aisle end")

        let alone = rows(commercial: .init(
            restrictedView: nil,
            obstructedView: nil,
            premium: nil,
            note: "Bring a coat"
        ))
        XCTAssertEqual(alone.map(\.key), ["note"])
        XCTAssertEqual(alone[0].tone, .note)
        XCTAssertNil(rows(commercial: .init(
            restrictedView: nil, obstructedView: nil, premium: nil, note: "   "
        )).first)
    }

    /// A row whose drawing is missing prints its words alone, so every key the
    /// model can emit has to name a drawing this build actually has.
    func testEveryRowNamesADrawingThisBuildHas() {
        let list = rows(
            accessibility: [
                "wheelchair", "companion", "semi-ambulatory", "designated-aisle",
                "step-free", "hearing", "cart", "sign-language", "low-vision",
                "sensory-friendly", "plus-size", "lift-armrest",
            ],
            commercial: .init(
                restrictedView: true,
                obstructedView: true,
                premium: true,
                note: nil
            ),
            aisle: true,
            boothType: "island",
            entrance: "Gate B"
        )
        XCTAssertEqual(list.count, 18)
        for row in list {
            XCTAssertNotNil(seatLayerSeatIconPath(row.iconKey), row.key)
        }
        XCTAssertNotNil(seatLayerSeatIconPath("note"))
    }

    /// The contrast gate. Measured against the box the words ACTUALLY stand on,
    /// not against the surface under it.
    func testEveryNoteClears45To1OnItsOwnBoxInBothThemes() {
        for dark in [false, true] {
            let palette = SeatLayerSeatNoteInkPalette.tokens(dark: dark)
            for tone in SeatLayerSeatNoteTone.allCases {
                let resolved = seatLayerSeatNoteInk(palette, tone)
                let title = SeatLayerPickerInk.contrastRatio(resolved.ink, resolved.ground)
                XCTAssertGreaterThanOrEqual(
                    title, 4.5,
                    "title \(tone.rawValue) \(dark ? "dark" : "light")"
                )
                let body = SeatLayerPickerInk.contrastRatio(resolved.bodyInk, resolved.ground)
                XCTAssertGreaterThanOrEqual(
                    body, 4.5,
                    "body \(tone.rawValue) \(dark ? "dark" : "light")"
                )
                // A drawing needs less than a word does.
                XCTAssertGreaterThanOrEqual(
                    SeatLayerPickerInk.contrastRatio(resolved.iconInk, resolved.ground), 3,
                    "icon \(tone.rawValue) \(dark ? "dark" : "light")"
                )
            }
        }
    }

    /// An accent is kept where it can be read, and walked toward the text's own
    /// ink where it can not.
    func testAnAccentThatCannotBeReadIsWalkedTowardTheInk() throws {
        let white = SeatLayerPickerInkColor.white
        let dark = try XCTUnwrap(SeatLayerPickerInkColor(hex: "#0F172A"))
        let night = try XCTUnwrap(SeatLayerPickerInkColor(hex: "#111827"))
        let yellow = try XCTUnwrap(SeatLayerPickerInkColor(hex: "#FFD400"))
        let navy = try XCTUnwrap(SeatLayerPickerInkColor(hex: "#1F2E6B"))

        XCTAssertEqual(SeatLayerPickerInk.readable(navy, on: [white], toward: dark), navy)
        for (accent, ground, ink) in [(yellow, white, dark), (navy, night, white)] {
            for floor in [3.0, 4.5] {
                let read = SeatLayerPickerInk.readable(accent, on: [ground], toward: ink, floor: floor)
                XCTAssertNotEqual(read, accent)
                XCTAssertGreaterThanOrEqual(SeatLayerPickerInk.contrastRatio(read, ground), floor)
            }
        }
    }

    /// Words need more than a band does: white where white reaches 4.5, else
    /// whichever of the two reads better.
    func testTheWordsOfAnAnswerAreReadOnItsOwnColour() throws {
        let deep = try XCTUnwrap(SeatLayerPickerInkColor(hex: "#B91C1C"))
        let pale = try XCTUnwrap(SeatLayerPickerInkColor(hex: "#F87171"))
        XCTAssertEqual(SeatLayerPickerInk.wordInk(on: deep), .white)
        XCTAssertEqual(SeatLayerPickerInk.wordInk(on: pale), .bandDarkInk)
        XCTAssertGreaterThanOrEqual(
            SeatLayerPickerInk.contrastRatio(SeatLayerPickerInk.wordInk(on: pale), pale), 4.5
        )
    }

    /// A category band is the organizer's own hex, so its ink is measured
    /// rather than picked by theme.
    func testTheCategoryBandChoosesItsInkByMeasurement() {
        let paleYellow = try? XCTUnwrap(SeatLayerPickerInkColor(hex: "#F4E08A"))
        let deepBlue = try? XCTUnwrap(SeatLayerPickerInkColor(hex: "#1F2E6B"))
        XCTAssertEqual(SeatLayerPickerInk.bandInk(paleYellow!), .bandDarkInk)
        XCTAssertEqual(SeatLayerPickerInk.bandInk(deepBlue!), .white)
        // Never pure black: one true black on an otherwise navy-inked card
        // reads as a printing error.
        XCTAssertGreaterThan(SeatLayerPickerInkColor.bandDarkInk.blue, 0)
    }

    /// The box is the text's own colour, barely there, and it is the box that
    /// ink is measured against.
    func testTheQuietBoxIsMeasuredAfterItIsComposited() {
        for dark in [false, true] {
            let palette = SeatLayerSeatNoteInkPalette.tokens(dark: dark)
            let ground = SeatLayerPickerInk.quietGround(text: palette.text, surface: palette.surface)
            XCTAssertNotEqual(ground, palette.surface)
            XCTAssertLessThan(SeatLayerPickerInk.contrastRatio(ground, palette.surface), 1.3)
            XCTAssertEqual(seatLayerSeatNoteInk(palette, .warn).ground, ground)
        }
    }
}
