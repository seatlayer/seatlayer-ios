import XCTest
@testable import SeatLayer

/// Which way a venue's levels are offered, and what the list of them holds.
final class PickerLevelTests: XCTestCase {
    // MARK: - The list

    func testEveryLevelAtOnceComesFirstAndTheFloorsKeepTheirOrder() throws {
        let map = try building(floors: ["Grand Circle", "Stalls"], mode: "single", active: "floor-1")
        XCTAssertEqual(
            seatLayerPickerLevels(map, supportsFloorStack: true, allLevels: "All levels"),
            [
                SeatLayerPickerLevel(id: seatLayerAllFloors, name: "All levels"),
                SeatLayerPickerLevel(id: "floor-0", name: "Grand Circle"),
                SeatLayerPickerLevel(id: "floor-1", name: "Stalls"),
            ]
        )
        XCTAssertEqual(seatLayerPickerChosenLevel(map), "floor-1")
        XCTAssertEqual(name(of: map), "Stalls")
    }

    func testWhileEveryLevelIsDrawnTheButtonSaysSo() throws {
        let map = try building(floors: ["Grand Circle", "Stalls"], mode: "all", active: "floor-1")
        XCTAssertEqual(seatLayerPickerChosenLevel(map), seatLayerAllFloors)
        XCTAssertEqual(name(of: map), "All levels")
    }

    /// Both halves of the page's word are needed: that it can stack the
    /// levels, and which way it draws them now.
    func testAPageThatCannotStackLevelsOffersTheFloorsAlone() throws {
        let silent = try building(floors: ["Grand Circle", "Stalls"], mode: nil, active: "floor-0")
        let named = try building(floors: ["Grand Circle", "Stalls"], mode: "single", active: "floor-0")
        for (map, stacks) in [(silent, true), (named, false)] {
            XCTAssertEqual(
                seatLayerPickerLevels(map, supportsFloorStack: stacks, allLevels: "All levels").map(\.name),
                ["Grand Circle", "Stalls"]
            )
        }
    }

    func testOneFloorOrTheSceneIsNoChoice() throws {
        let one = try building(floors: ["Stalls"], mode: "single", active: "floor-0")
        XCTAssertTrue(seatLayerPickerLevels(one, supportsFloorStack: true, allLevels: "All").isEmpty)
        let scene = try building(
            floors: ["Grand Circle", "Stalls"], mode: "single", active: "floor-0", view: "venue3d"
        )
        XCTAssertTrue(seatLayerPickerLevels(scene, supportsFloorStack: true, allLevels: "All").isEmpty)
        XCTAssertTrue(seatLayerPickerLevels(nil, supportsFloorStack: true, allLevels: "All").isEmpty)
    }

    func testAPageThatNamesNoLevelLeavesTheWordForOne() throws {
        let map = try building(floors: ["Grand Circle", "Stalls"], mode: nil, active: nil)
        XCTAssertEqual(name(of: map), "Floor")
    }

    func testTheListScrollsWhereTheMapIsShort() {
        let row = SeatLayerPickerSizeTokens.minimumHitTarget
        let whole = seatLayerPickerLevelListHeight(levels: 3, room: 400)
        XCTAssertEqual(whole.height, row * 3 + 16)
        XCTAssertFalse(whole.scrolls)
        let short = seatLayerPickerLevelListHeight(levels: 9, room: 200)
        XCTAssertEqual(short.height, 200)
        XCTAssertTrue(short.scrolls)
        // A name on two lines makes its row, and the list, taller.
        XCTAssertEqual(seatLayerPickerLevelListHeight(levels: 3, rows: 160, room: 400).height, 176)
        XCTAssertTrue(seatLayerPickerLevelListHeight(levels: 3, rows: 460, room: 400).scrolls)
        XCTAssertEqual(
            seatLayerPickerLevelListHeight(levels: 3, rows: 20, room: 400).height, whole.height
        )
        // Never less than one level.
        XCTAssertEqual(seatLayerPickerLevelListHeight(levels: 9, room: -20).height, row + 16)
    }

    // MARK: - Where they are offered

    func testAPhoneHasTheButtonAndATabletTheStripInItsPanel() {
        XCTAssertEqual(place(SeatLayerPickerChromeOptions(), wide: false), [.button])
        XCTAssertEqual(place(SeatLayerPickerChromeOptions(), wide: true), [.panel])
    }

    func testAHostThatAsksForTheStripGetsItOnThePhonesMap() {
        let asked = SeatLayerPickerChromeOptions(floorStrip: true)
        XCTAssertEqual(place(asked, wide: false), [.strip])
        XCTAssertEqual(place(asked, wide: true), [.panel])
        var later = SeatLayerPickerChromeOptions()
        later.floorStrip = true
        XCTAssertEqual(place(later, wide: false), [.strip])
    }

    func testAHostThatTurnsTheStripOffGetsTheButtonEverywhere() {
        let off = SeatLayerPickerChromeOptions(floorStrip: false)
        XCTAssertEqual(place(off, wide: false), [.button])
        XCTAssertEqual(place(off, wide: true), [.button])
    }

    func testAHostThatTurnsTheButtonOffGetsTheStrip() {
        let off = SeatLayerPickerChromeOptions(floorSelector: false)
        XCTAssertEqual(place(off, wide: false), [.strip])
        XCTAssertEqual(place(off, wide: true), [.panel])
        let neither = SeatLayerPickerChromeOptions(floorSelector: false, floorStrip: false)
        XCTAssertEqual(place(neither, wide: false), [])
        XCTAssertEqual(place(neither, wide: true), [])
    }

    func testAHostsOwnStripIsDrawnOnEveryWidthBesideTheButton() {
        let chrome = SeatLayerPickerChromeOptions()
        XCTAssertEqual(place(chrome, wide: false, hostStrip: true), [.strip, .button])
        XCTAssertEqual(place(chrome, wide: true, hostStrip: true), [.panel, .button])
        XCTAssertEqual(place(chrome, wide: true, hostButton: true), [.panel, .button])
        let off = SeatLayerPickerChromeOptions(floorStrip: false)
        XCTAssertEqual(place(off, wide: false, hostStrip: true), [.button])
    }

    /// The strip sends a choice an older page does not take, so that page has
    /// the button, which offers only its floors.
    func testAPageThatCannotTakeTheStripsChoiceHasTheButton() {
        for wide in [false, true] {
            XCTAssertEqual(
                place(SeatLayerPickerChromeOptions(floorStrip: true), wide: wide, stacks: false),
                [.button]
            )
        }
    }

    func testAVenueWithNoLevelsDrawsNeither() {
        for wide in [false, true] {
            XCTAssertEqual(
                place(SeatLayerPickerChromeOptions(floorStrip: true), wide: wide, offered: false),
                []
            )
        }
    }

    /// The option still reads as it always did where nobody set it.
    func testTheStripOptionStillReadsAsOn() {
        XCTAssertTrue(SeatLayerPickerChromeOptions().floorStrip)
        XCTAssertFalse(SeatLayerPickerChromeOptions(floorStrip: false).floorStrip)
        XCTAssertFalse(SeatLayerPickerChromeOptions().showsFloorStrip(wide: false))
        XCTAssertTrue(SeatLayerPickerChromeOptions().showsFloorStrip(wide: true))
    }

    // MARK: - Helpers

    private enum Place { case strip, panel, button }

    private func place(
        _ chrome: SeatLayerPickerChromeOptions,
        wide: Bool,
        offered: Bool = true,
        stacks: Bool = true,
        hostStrip: Bool = false,
        hostButton: Bool = false
    ) -> [Place] {
        let levels = SeatLayerPickerLevelPlacement(
            chrome: chrome,
            wide: wide,
            offered: offered,
            supportsFloorStack: stacks,
            hostStrip: hostStrip,
            hostButton: hostButton
        )
        var places: [Place] = []
        if levels.stripOnMap { places.append(.strip) }
        if levels.stripInPanel { places.append(.panel) }
        if levels.button { places.append(.button) }
        return places
    }

    private func name(of map: SeatLayerPickerMapState) -> String {
        seatLayerPickerLevelName(map, allLevels: "All levels", levelWord: "Floor")
    }

    private func building(
        floors: [String],
        mode: String?,
        active: String?,
        view: String = "map"
    ) throws -> SeatLayerPickerMapState {
        var fields: [String: JSONValue] = [
            "rung": "venue",
            "buyerView": .string(view),
            "floors": .array(floors.enumerated().map { index, label in
                .object(["id": .string("floor-\(index)"), "name": .string(label)])
            }),
        ]
        if let mode { fields["floorMode"] = .string(mode) }
        if let active { fields["activeFloorId"] = .string(active) }
        return try XCTUnwrap(decodeSeatLayerPickerSnapshot([
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "levels",
            "revision": 1,
            "event": ["key": "event", "currency": "EUR", "mode": "live"],
            "map": .object(fields),
        ])).map
    }
}
