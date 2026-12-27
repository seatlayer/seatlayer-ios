import XCTest
@testable import SeatLayer

/// The seats as a list instead of a map. The page draws the list; the picker
/// has the way in and out of it, and puts away what belongs to the map.
@MainActor
final class PickerListViewTests: XCTestCase {
    private let withList = ["native-chrome-contract-v1", "venue-3d-v1", "seat-list-v1"]
    private let commands = ["picker.setBuyerView", "picker.overview", "picker.zoomOut"]

    // MARK: - What the page says

    func testTheListItsOpenSectionAndTheWayBackToItAreRead() throws {
        let list = try snapshot(["buyerView": "list", "listSectionId": "s1"]).map
        XCTAssertTrue(list.isList)
        XCTAssertFalse(list.isVenue3D)
        XCTAssertEqual(list.listSectionId, "s1")
        XCTAssertNil(list.view3DReturnsTo)

        let scene = try snapshot(["buyerView": "venue3d", "view3dReturnsTo": "list"]).map
        XCTAssertFalse(scene.isList)
        XCTAssertEqual(scene.view3DReturnsTo, "list")
    }

    // MARK: - The control

    func testTheControlOffersWhatTheEventAndThePageHave() throws {
        let map = try snapshot(["buyerView": "map"])
        XCTAssertEqual(views(map, venue3D: true, list: true), [true, true])
        XCTAssertEqual(views(map, venue3D: true, list: false), [true, false])
        // A page that cannot draw 3D, and an event without it.
        XCTAssertEqual(views(map, venue3D: false, list: true), [false, true])
        let flat = try snapshot(["buyerView": "map"], venue3D: false)
        XCTAssertEqual(views(flat, venue3D: true, list: true), [false, true])
        XCTAssertEqual(
            views(map, venue3D: true, list: true, options: .init(enable3D: false)),
            [false, true]
        )
        // The control stays while the list is up, and not on a view it has no
        // part for, nor where the app has put it away.
        XCTAssertEqual(views(try snapshot(["buyerView": "list"]), venue3D: true, list: true), [true, true])
        XCTAssertEqual(views(try snapshot(["buyerView": "later"]), venue3D: true, list: true), [false, false])
        XCTAssertEqual(
            views(map, venue3D: true, list: true, options: .init(chrome: .init(map3D: false))),
            [false, false]
        )
    }

    func testAnAppCanTakeTheListOut() throws {
        let noList = SeatLayerPickerOptions(enableList: false)
        let map = try snapshot(["buyerView": "map"])
        XCTAssertEqual(views(map, venue3D: true, list: true, options: noList), [true, false])
        let flat = try snapshot(["buyerView": "map"], venue3D: false)
        XCTAssertEqual(views(flat, venue3D: true, list: true, options: noList), [false, false])
        // A list the app has opened all the same can be left.
        let list = try snapshot(["buyerView": "list"], venue3D: false)
        XCTAssertEqual(views(list, venue3D: true, list: true, options: noList), [false, true])

        XCTAssertEqual(noList.bridgeConfig["enableList"], .bool(false))
        XCTAssertEqual(noList.bridgeConfig["initialBuyerView"], "chart")
        XCTAssertNil(SeatLayerPickerOptions().bridgeConfig["enableList"])
        for enable3D in [true, false] {
            XCTAssertEqual(
                SeatLayerPickerOptions(enable3D: enable3D, enableList: false, initialBuyerView: .list)
                    .bridgeConfig["initialBuyerView"],
                "map"
            )
        }
    }

    func testOverTheListTheMapsButtonsAreAwayAndTheFiltersStay() throws {
        for wide in [false, true] {
            let onMap = plan(try snapshot(["buyerView": "map"]).map, wide: wide)
            XCTAssertTrue(onMap.controls.contains(.zoomIn))
            let onList = plan(try snapshot(["buyerView": "list"]).map, wide: wide)
            XCTAssertEqual(onList.controls, wide ? [.accessibility, .viewMode] : [.accessibility])
            XCTAssertFalse(onList.showsBackToVenue)
        }
        XCTAssertTrue(seatLayerPickerMapButtonsWork(try snapshot(["buyerView": "list"]).map))
    }

    func testTheListStandsUnderTheControlAndHasNoLevels() throws {
        let floors: JSONValue = [
            ["id": "ground", "name": "Ground", "level": 0],
            ["id": "upper", "name": "Upper", "level": 1],
        ]
        let onMap = decide(try snapshot(["buyerView": "map", "floors": floors]))
        XCTAssertTrue(onMap.levelButtonVisible || onMap.floorRailVisible)
        let onList = decide(try snapshot(["buyerView": "list", "floors": floors]))
        XCTAssertTrue(onList.showsBuyerViewControl)
        XCTAssertFalse(onList.levelButtonVisible)
        XCTAssertFalse(onList.floorRailVisible)
        XCTAssertEqual(
            onList.viewportInsets.top,
            SeatLayerPickerReadyMetrics.topRailHeight(railScale: 1)
        )
    }

    // MARK: - The commands

    func testAViewThePageDoesNotHaveIsNotAskedFor() async throws {
        let older = PickerPageTransport()
        let withoutList = PickerPage.controller(
            transport: older, capabilities: ["venue-3d-v1"], commands: commands
        )
        XCTAssertFalse(withoutList.supportsSeatList)
        _ = try await withoutList.setBuyerView("list")
        let none = await older.calls
        XCTAssertEqual(none, [])

        // A page with the list and no 3D has a way back to the map.
        let flat = PickerPageTransport()
        let without3D = PickerPage.controller(
            transport: flat, capabilities: ["seat-list-v1"], commands: commands
        )
        XCTAssertTrue(without3D.supportsSeatList)
        _ = try? await without3D.setBuyerView("venue3d")
        _ = try? await without3D.setBuyerView("list")
        _ = try? await without3D.setBuyerView("map")
        let sent = await flat.calls
        XCTAssertEqual(sent.map(\.payload), [["view": "list"], ["view": "map"]])
    }

    func testBackGoesFromTheRowsToTheSectionsToTheMapAndOut() async throws {
        let transport = PickerPageTransport()
        let controller = PickerPage.controller(
            transport: transport, capabilities: withList, commands: commands
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(panelInitiallyCollapsed: true)
        )
        func show(_ revision: Int, _ map: [String: JSONValue]) {
            controller.accept(snapshot: page(map, revision: revision))
        }

        show(1, ["buyerView": "list", "rung": "sections", "listSectionId": "s1"])
        var steps = [await presentation.back()]
        show(2, ["buyerView": "list", "rung": "sections"])
        steps.append(await presentation.back())
        show(3, ["buyerView": "venue3d", "rung": "zones", "view3dReturnsTo": "list"])
        steps.append(await presentation.back())
        show(4, ["buyerView": "map", "rung": "zones"])
        XCTAssertEqual(presentation.nextBackStep, .close)

        XCTAssertEqual(steps, [.section, .venue, .venue])
        let calls = await transport.calls
        XCTAssertEqual(
            calls.map(\.name),
            ["picker.overview", "picker.setBuyerView", "picker.setBuyerView"]
        )
        XCTAssertEqual(calls.suffix(2).map(\.payload), [["view": "map"], ["view": "list"]])
    }

    func testVoiceOverGoesIntoTheList() {
        let controller = PickerPage.controller(capabilities: withList, commands: commands)
        controller.accept(snapshot: page(["buyerView": "map"], revision: 1))
        XCTAssertFalse(controller.mapIsReadable)
        controller.accept(snapshot: page(["buyerView": "list"], revision: 2))
        XCTAssertTrue(controller.mapIsReadable)
        XCTAssertFalse(controller.mapIsOneElement(voiceOver: true))
    }

    // MARK: - Fixtures

    private func page(
        _ map: [String: JSONValue],
        revision: Int = 1,
        venue3D: Bool = true
    ) -> JSONValue {
        PickerPage.snapshot(revision: revision, additions: [
            "map": .object(map.merging([
                "accessNeeds": [["key": "wheelchair", "count": 2]],
            ]) { given, _ in given }),
            "features": ["venue3d": .bool(venue3D), "accessibilityFilter": true],
        ])
    }

    private func snapshot(
        _ map: [String: JSONValue],
        venue3D: Bool = true
    ) throws -> SeatLayerPickerSnapshot {
        try XCTUnwrap(decodeSeatLayerPickerSnapshot(page(map, venue3D: venue3D)))
    }

    /// Whether the control has a part for 3D, and one for the list.
    private func views(
        _ snapshot: SeatLayerPickerSnapshot,
        venue3D: Bool,
        list: Bool,
        options: SeatLayerPickerOptions = SeatLayerPickerOptions()
    ) -> [Bool] {
        let views = SeatLayerPickerBuyerViews(
            snapshot: snapshot,
            options: options,
            supportsVenue3D: venue3D,
            supportsSeatList: list
        )
        XCTAssertEqual(views.any, views.venue3D || views.list)
        return [views.venue3D, views.list]
    }

    private func plan(
        _ map: SeatLayerPickerMapState,
        wide: Bool
    ) -> SeatLayerPickerControlColumnPlan {
        SeatLayerPickerMapControlModel.plan(
            map: map,
            chrome: SeatLayerPickerChromeOptions(),
            wide: wide,
            onMap: true,
            offersVenue3D: false,
            offersList: true,
            offersColorblind: false,
            offersAccessibility: true
        )
    }

    private func decide(_ snapshot: SeatLayerPickerSnapshot) -> SeatLayerPickerLayoutDecision {
        SeatLayerPickerLayoutDecision(SeatLayerPickerLayoutContext(
            snapshot: snapshot,
            bundle: BundleInfo([
                "bundle": "test",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(withList.map(JSONValue.string)),
                "commands": .array(commands.map(JSONValue.string)),
                "events": ["picker.snapshot"],
            ]),
            seatView: nil,
            phase: .ready(ReadyInfo(nil)),
            supportsVenue3D: true,
            options: SeatLayerPickerOptions(),
            pendingSeatId: nil,
            hasActivePrompt: false,
            isRegularWidth: false,
            isAccessibilityTypeSize: false,
            phoneCartHeight: SeatLayerPickerSizeTokens.peekHeight
        ))
    }
}
