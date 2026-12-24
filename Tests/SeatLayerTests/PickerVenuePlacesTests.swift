import XCTest
@testable import SeatLayer

/// The levels and areas of the 3D scene: what the page says of them, what the
/// level button lists, and which of the map's buttons stand over the scene.
final class PickerVenuePlacesTests: XCTestCase {
    // MARK: - What the page says

    func testTheLevelsAndTheAreasAreReadAndWhereTheBuyerIs() throws {
        let places = try XCTUnwrap(scene([
            "floors": floors,
            "floorId": "upper",
            "areas": areas,
            "areaId": "north",
            "later": 1,
        ]).view3DPlaces)

        XCTAssertEqual(places.floors.map(\.id), ["ground", "upper"])
        XCTAssertEqual(places.floors.map(\.name), ["Ground", "Upper"])
        XCTAssertEqual(places.floorId, "upper")
        XCTAssertEqual(places.areas, [
            SeatLayerPickerVenueArea(
                id: "north", kind: "zone", label: "North stand", floorId: nil, note: "From €60"
            ),
            SeatLayerPickerVenueArea(
                id: "box-a", kind: "section", label: "Box A", floorId: "upper", note: nil
            ),
        ])
        XCTAssertEqual(places.areaId, "north")
    }

    func testAPlaceWithNoIdOrNoNameIsLeftOut() throws {
        let places = try XCTUnwrap(scene([
            "floors": [.null, ["id": "x"], ["id": "ground", "name": "Ground"]],
            "floorId": .null,
            "areas": [["label": "No id"], "north", ["id": "east"], ["id": "north", "label": "North"]],
        ]).view3DPlaces)

        XCTAssertEqual(places.floors.map(\.id), ["ground"])
        XCTAssertNil(places.floorId)
        XCTAssertEqual(places.areas.map(\.id), ["north"])
        XCTAssertNil(places.areaId)
    }

    func testAPageThatNamesNoPlacesSaysNothing() throws {
        XCTAssertNil(try scene(nil).view3DPlaces)
        XCTAssertNil(try scene(.null).view3DPlaces)
        XCTAssertNil(try scene("none").view3DPlaces)
    }

    func testThePlacesCountInTheSceneAloneAndNotWithASeatAsTheTarget() throws {
        XCTAssertNotNil(seatLayerPickerScenePlaces(try scene(both)))
        XCTAssertNil(seatLayerPickerScenePlaces(try scene(both, view: "map")))
        XCTAssertNil(seatLayerPickerScenePlaces(try scene(both, target: "seat-1")))
        XCTAssertNil(seatLayerPickerScenePlaces(try scene(nil)))
        XCTAssertNil(seatLayerPickerScenePlaces(nil))

        XCTAssertTrue(seatLayerPickerMapButtonsWork(try scene(both)))
        XCTAssertTrue(seatLayerPickerMapButtonsWork(try scene(nil, view: "map")))
        XCTAssertFalse(seatLayerPickerMapButtonsWork(try scene(both, target: "seat-1")))
        XCTAssertFalse(seatLayerPickerMapButtonsWork(try scene(nil)))
        XCTAssertFalse(seatLayerPickerMapButtonsWork(nil))
    }

    // MARK: - The level button and its list

    func testTheListHasTheLevelsAndTheAreasEachWithItsTitle() throws {
        let menu = try XCTUnwrap(makeMenu(try scene(both)))

        XCTAssertEqual(menu.name, "Levels & zones")
        XCTAssertEqual(menu.spoken, "Levels & zones")
        XCTAssertTrue(menu.titled)
        XCTAssertEqual(menu.groups, [
            SeatLayerPickerLevelGroup(
                id: .floors,
                title: "Levels",
                levels: [
                    SeatLayerPickerLevel(id: seatLayerAllFloors, name: "All levels"),
                    SeatLayerPickerLevel(id: "ground", name: "Ground"),
                    SeatLayerPickerLevel(id: "upper", name: "Upper"),
                ],
                chosen: seatLayerAllFloors
            ),
            SeatLayerPickerLevelGroup(
                id: .areas,
                title: "Zones",
                levels: [
                    SeatLayerPickerLevel(id: "north", name: "North stand", note: "From €60"),
                    SeatLayerPickerLevel(id: "box-a", name: "Box A"),
                ],
                chosen: nil
            ),
        ])
        XCTAssertEqual(menu.groups[1].levels.map(\.spoken), ["North stand, From €60", "Box A"])
    }

    func testAListTheVenueHasNotIsLeftOutWithItsTitle() throws {
        let levels = try XCTUnwrap(makeMenu(try scene(["floors": floors, "areas": []])))
        XCTAssertEqual(levels.name, "Levels")
        XCTAssertEqual(levels.groups.map(\.id), [.floors])
        XCTAssertFalse(levels.titled)

        let zones = try XCTUnwrap(makeMenu(try scene(["floors": [], "areas": areas])))
        XCTAssertEqual(zones.name, "Zones")
        XCTAssertEqual(zones.groups.map(\.id), [.areas])
        XCTAssertFalse(zones.titled)
    }

    func testWithNothingToChooseThereIsNoButton() throws {
        XCTAssertNil(makeMenu(try scene(["floors": [], "areas": []])))
        XCTAssertNil(makeMenu(try scene(nil)))
        XCTAssertNil(makeMenu(try scene(both, target: "seat-1")))
    }

    /// The area last gone to, else the level on show.
    func testTheButtonSaysWhereTheBuyerIs() throws {
        let level = try XCTUnwrap(makeMenu(try scene(both(floorId: "ground"))))
        XCTAssertEqual(level.name, "Ground")
        XCTAssertEqual(level.spoken, "Levels & zones, Ground")
        XCTAssertEqual(level.groups.map(\.chosen), ["ground", nil])

        let area = try XCTUnwrap(makeMenu(try scene(both(floorId: "ground", areaId: "north"))))
        XCTAssertEqual(area.name, "North stand")
        XCTAssertEqual(area.groups.map(\.chosen), ["ground", "north"])
    }

    func testASectionOfAnotherLevelIsListedOnlyWhileAllLevelsAreOnShow() throws {
        func listed(_ floorId: String?) throws -> [String]? {
            try makeMenu(scene(both(floorId: floorId)))?.groups
                .first { $0.id == .areas }?.levels.map(\.id)
        }
        XCTAssertEqual(try listed(nil), ["north", "box-a"])
        XCTAssertEqual(try listed("upper"), ["north", "box-a"])
        XCTAssertEqual(try listed("ground"), ["north"])
    }

    /// The buyer may have turned the scene since, so the chosen line sends
    /// again there. On the map it has nothing to ask for.
    func testTheChosenLineSendsAgainInTheSceneAlone() throws {
        let there = try XCTUnwrap(makeMenu(try scene(both)))
        XCTAssertTrue(there.sends(there.groups[0].levels[0], in: there.groups[0]))

        let map = try XCTUnwrap(makeMenu(try scene(nil, view: "map")))
        let group = try XCTUnwrap(map.groups.first)
        XCTAssertEqual(map.word, "Floor")
        XCTAssertEqual(map.spoken, "Floor, Ground")
        XCTAssertEqual(map.groups.count, 1)
        XCTAssertEqual(group.levels.map(\.id), ["ground", "upper"])
        XCTAssertFalse(map.sends(group.levels[0], in: group))
        XCTAssertTrue(map.sends(group.levels[1], in: group))
    }

    // MARK: - The column over the scene

    func testTheMapsColumnStandsOverTheSceneAndIsAlwaysLive() throws {
        // A camera on the map at its ceiling and at its fit pose.
        let map = try scene(both, extra: [
            "rung": "seats", "canZoomIn": false, "canZoomOut": false, "atVenueFit": true,
        ])
        for (wide, controls) in [
            (false, [SeatLayerPickerMapControl.accessibility, .zoomIn, .wholeVenue]),
            (true, [.wholeVenue, .accessibility, .zoomIn, .zoomOut, .viewMode, .colorblind]),
        ] {
            let plan = SeatLayerPickerMapControlModel.plan(
                map: map,
                chrome: SeatLayerPickerChromeOptions(),
                wide: wide,
                onMap: false,
                inScene: true,
                offersVenue3D: true,
                offersColorblind: true,
                offersAccessibility: true
            )
            XCTAssertEqual(plan.controls, controls)
            XCTAssertTrue(plan.retired.isEmpty)
            XCTAssertFalse(plan.showsBackToVenue)
        }
    }

    // MARK: - The ready layout

    func testTheSceneHasTheMapsButtonsWithTheirRoom() throws {
        for wide in [false, true] {
            let onMap = decide(try snapshot(both, view: "map"), wide: wide)
            let inScene = decide(try snapshot(both), wide: wide)

            XCTAssertFalse(onMap.sceneControls)
            XCTAssertTrue(inScene.sceneControls)
            XCTAssertTrue(inScene.levelButtonVisible)
            XCTAssertFalse(inScene.floorRailVisible)
            XCTAssertFalse(inScene.panelFloorStripVisible)
            XCTAssertEqual(inScene.viewportInsets, onMap.viewportInsets)
            XCTAssertEqual(
                inScene.viewportInsets.left, SeatLayerPickerReadyMetrics.accessibilityColumnInset
            )
        }
    }

    /// A seat as the target has the controls of its own, and a page that names
    /// no places has the scene's.
    func testASeatAsTheTargetAndAnOlderPageKeepTheScenesOwnControls() throws {
        for scene in [try snapshot(both, target: "seat-1"), try snapshot(nil)] {
            let decision = decide(scene)
            XCTAssertTrue(decision.chromeVisibility.venue3D)
            XCTAssertFalse(decision.sceneControls)
            XCTAssertFalse(decision.levelButtonVisible)
            XCTAssertEqual(decision.viewportInsets.right, 0)
            XCTAssertEqual(decision.viewportInsets.left, 0)
            XCTAssertEqual(
                decision.topChromeHeight,
                decision.primaryChromeHeight
                    + SeatLayerPickerReadyMetrics.immersiveControlBandHeight
            )
        }
    }

    /// The scene's top line is still in use without the Map | 3D control, where
    /// the way to the map stands on it, and with the earlier gestures.
    func testTheScenesTopLineKeepsItsBandWhereSomethingStandsOnIt() throws {
        let band = SeatLayerPickerReadyMetrics.immersiveControlBandHeight
        for options in [
            SeatLayerPickerOptions(touchNavigation3D: .classic),
            SeatLayerPickerOptions(chrome: SeatLayerPickerChromeOptions(map3D: false)),
        ] {
            let decision = decide(try snapshot(both), options: options)
            XCTAssertTrue(decision.sceneControls)
            XCTAssertEqual(decision.topChromeHeight, decision.primaryChromeHeight + band)
        }
    }

    func testAHostsChoicesHoldInTheSceneToo() throws {
        let noButton = decide(
            try snapshot(both),
            options: SeatLayerPickerOptions(chrome: SeatLayerPickerChromeOptions(floorSelector: false))
        )
        XCTAssertFalse(noButton.levelButtonVisible)
        XCTAssertTrue(noButton.sceneControls)

        let noColumn = decide(
            try snapshot(both),
            options: SeatLayerPickerOptions(chrome: SeatLayerPickerChromeOptions(mapControls: false))
        )
        XCTAssertFalse(noColumn.sceneControls)
        XCTAssertTrue(noColumn.levelButtonVisible)
        XCTAssertEqual(noColumn.viewportInsets.right, 0)

        // A host's own controls stay on the map, and the scene keeps its row.
        let ownColumn = decide(try snapshot(both), hostMapControls: true)
        XCTAssertFalse(ownColumn.sceneControls)
        XCTAssertTrue(ownColumn.levelButtonVisible)
    }

    // MARK: - Fixtures

    private let floors: JSONValue = [
        ["id": "ground", "name": "Ground", "level": 0],
        ["id": "upper", "name": "Upper", "level": 1],
    ]
    private let areas: JSONValue = [
        ["id": "north", "kind": "zone", "label": "North stand", "note": "From €60"],
        ["id": "box-a", "kind": "section", "label": "Box A", "floorId": "upper"],
    ]
    private var both: JSONValue { both() }

    private func both(floorId: String? = nil, areaId: String? = nil) -> JSONValue {
        [
            "floors": floors,
            "floorId": floorId.map(JSONValue.string) ?? .null,
            "areas": areas,
            "areaId": areaId.map(JSONValue.string) ?? .null,
        ]
    }

    private func makeMenu(_ map: SeatLayerPickerMapState) -> SeatLayerPickerLevelMenu? {
        seatLayerPickerLevelMenu(
            map,
            supportsFloorStack: true,
            strings: SeatLayerPickerStrings(localeIdentifier: "en")
        )
    }

    private func scene(
        _ places: JSONValue?,
        view: String = "venue3d",
        target: String? = nil,
        extra: [String: JSONValue] = [:]
    ) throws -> SeatLayerPickerMapState {
        try snapshot(places, view: view, target: target, extra: extra).map
    }

    private func snapshot(
        _ places: JSONValue?,
        view: String = "venue3d",
        target: String? = nil,
        extra: [String: JSONValue] = [:]
    ) throws -> SeatLayerPickerSnapshot {
        var map: [String: JSONValue] = [
            "rung": "zones",
            "buyerView": .string(view),
            "floors": floors,
            "activeFloorId": "ground",
            "accessNeeds": [["key": "wheelchair", "count": 2]],
        ]
        if let places { map["view3dPlaces"] = places }
        if let target { map["view3dTargetSeatId"] = .string(target) }
        return try XCTUnwrap(decodeSeatLayerPickerSnapshot([
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "places",
            "revision": 1,
            "event": ["key": "event", "currency": "EUR", "mode": "live"],
            "map": .object(map.merging(extra) { $1 }),
            "features": ["venue3d": true, "accessibilityFilter": true],
        ]))
    }

    private func decide(
        _ snapshot: SeatLayerPickerSnapshot,
        wide: Bool = false,
        options: SeatLayerPickerOptions = SeatLayerPickerOptions(),
        hostMapControls: Bool = false
    ) -> SeatLayerPickerLayoutDecision {
        SeatLayerPickerLayoutDecision(SeatLayerPickerLayoutContext(
            snapshot: snapshot,
            bundle: BundleInfo([
                "bundle": "test",
                "protocol": ["min": 2, "max": 2],
                "capabilities": [
                    "native-chrome-contract-v1", "venue-3d-v1", "venue-3d-controls-v1",
                    "venue-3d-places-v1", "access-needs-v1",
                ],
                "commands": [
                    "picker.setBuyerView", "picker.setVenue3DNavigationMode",
                    "picker.setAccessibilityFilter",
                ],
                "events": ["picker.snapshot"],
            ]),
            seatView: nil,
            phase: .ready(ReadyInfo(nil)),
            supportsVenue3D: true,
            options: options,
            pendingSeatId: nil,
            hasActivePrompt: false,
            isRegularWidth: wide,
            isAccessibilityTypeSize: false,
            phoneCartHeight: SeatLayerPickerSizeTokens.peekHeight,
            hostMapControls: hostMapControls
        ))
    }
}
