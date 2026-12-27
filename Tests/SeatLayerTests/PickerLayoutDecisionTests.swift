import XCTest
@testable import SeatLayer

/// The layout decisions are the one part of the ready layout that can be
/// exercised without a simulator, so they carry the arithmetic every chrome
/// component depends on.
final class PickerLayoutDecisionTests: XCTestCase {
    func testPhoneLayoutReservesRailsAndPeekingSheet() throws {
        let decision = SeatLayerPickerLayoutDecision(
            makeContext(snapshot: try makeSnapshot())
        )

        XCTAssertFalse(decision.usesWideLayout)
        XCTAssertTrue(decision.priceLegendVisible)
        XCTAssertTrue(decision.topRailVisible)
        XCTAssertFalse(decision.floorRailVisible)
        XCTAssertEqual(decision.primaryChromeHeight, SeatLayerPickerReadyMetrics.topRailHeight)
        XCTAssertEqual(decision.topChromeHeight, decision.primaryChromeHeight)
        XCTAssertEqual(decision.bottomChromeHeight, SeatLayerPickerSizeTokens.peekHeight)
        XCTAssertEqual(decision.viewportInsets.top, decision.topChromeHeight)
        XCTAssertEqual(decision.viewportInsets.bottom, decision.bottomChromeHeight)
        XCTAssertEqual(decision.viewportInsets.right, 0, "the map's buttons cover a corner, no strip")
        XCTAssertEqual(decision.viewportInsets.left, 0)
        XCTAssertEqual(decision.viewportInsets.corner, CGSize(width: 60, height: 152))
        XCTAssertFalse(decision.decisionVisible)
        XCTAssertFalse(decision.interactionBlocked)
        XCTAssertEqual(decision.inventoryStatus, .availableOrUnknown)
    }

    func testWideLayoutDropsPhoneSheet() throws {
        let phone = SeatLayerPickerLayoutDecision(
            makeContext(snapshot: try makeSnapshot())
        )
        let wide = SeatLayerPickerLayoutDecision(
            makeContext(snapshot: try makeSnapshot(), isRegularWidth: true)
        )

        XCTAssertTrue(wide.usesWideLayout)
        XCTAssertEqual(wide.bottomChromeHeight, 0)
        XCTAssertNotEqual(wide.viewportInsetKey, phone.viewportInsetKey)
    }

    /// The map ends where the side panel starts, and the page measures from the
    /// map's own edges. With the panel in the inset it was counted twice, and
    /// the venue stood small on the left.
    func testTheSidePanelIsNoPartOfWhatCoversTheMap() throws {
        for accessibilityType in [false, true] {
            let wide = SeatLayerPickerLayoutDecision(makeContext(
                snapshot: try makeSnapshot(),
                isRegularWidth: true,
                isAccessibilityTypeSize: accessibilityType
            ))
            XCTAssertTrue(wide.usesWideLayout)
            XCTAssertGreaterThan(wide.wideRailWidth, 0)
            for insets in [wide.viewportInsets, wide.venueInsets.onMap, try XCTUnwrap(wide.venueInsets.with3D)] {
                XCTAssertEqual(insets.right, 0)
                XCTAssertEqual(insets.left, 0)
                XCTAssertNil(insets.corner, "a wide map has its buttons in a rail")
            }
        }
    }

    /// A host's own controls stand where the host puts them, and a column that
    /// changes sides leaves the right corner free.
    func testTheCornerIsTheOneOfThePickersOwnColumn() throws {
        var context = makeContext(snapshot: try makeSnapshot())
        let own = SeatLayerPickerLayoutDecision(context)
        context.isRightToLeft = true
        let mirrored = SeatLayerPickerLayoutDecision(context)
        XCTAssertEqual(mirrored.viewportInsets.corner?.width, 0)
        XCTAssertNotEqual(mirrored.viewportInsetKey, own.viewportInsetKey)

        context.hostMapControls = true
        let host = SeatLayerPickerLayoutDecision(context)
        XCTAssertNil(host.viewportInsets.corner)
        XCTAssertNil(host.venueInsets.onMap.corner)
    }

    func testCardUpBlocksInteractionWithoutImmersiveInspection() throws {
        let decision = SeatLayerPickerLayoutDecision(
            makeContext(snapshot: try makeSnapshot(), pendingSeatId: "seat-1")
        )

        XCTAssertTrue(decision.decisionVisible)
        XCTAssertFalse(decision.immersiveInspectionVisible)
        XCTAssertTrue(decision.interactionBlocked)
        XCTAssertFalse(decision.statusOverlayVisible)
        XCTAssertEqual(
            decision.decisionTruthTopReserve,
            decision.primaryChromeHeight + 8
        )
    }

    /// A seat tapped in the 3D venue is asked about there, as one on the map.
    func testASeatTappedInTheVenueIsAskedAboutThere() throws {
        let venue = try makeSnapshot(buyerView: "venue3d")
        for wide in [false, true] {
            let decision = SeatLayerPickerLayoutDecision(
                makeContext(snapshot: venue, pendingSeatId: "seat-1", isRegularWidth: wide)
            )

            XCTAssertTrue(decision.decisionVisible)
            XCTAssertFalse(decision.immersiveInspectionVisible)
            XCTAssertTrue(decision.interactionBlocked)
            XCTAssertFalse(decision.sceneBlocked, "the way back from a seat's view is one press")
        }
        // Another question, and a page that has failed, stand over the scene.
        var context = makeContext(snapshot: venue)
        context.hasActivePrompt = true
        XCTAssertTrue(SeatLayerPickerLayoutDecision(context).sceneBlocked)
        XCTAssertFalse(SeatLayerPickerLayoutDecision(makeContext(snapshot: venue)).sceneBlocked)
    }

    /// The view from the seat answers the card's own question, so the card
    /// waits behind it, whichever way the buyer came to it.
    func testTheSeatsOwnViewTakesTheCardOffTheScreen() throws {
        for buyerView in ["map", "venue3d"] {
            let snapshot = try makeSnapshot(buyerView: buyerView)
            let own = SeatLayerPickerLayoutDecision(makeContext(
                snapshot: snapshot,
                pendingSeatId: "seat-1",
                seatView: decodeSeatLayerSeatView(["seatId": "seat-1", "title": "A-11"])
            ))
            XCTAssertFalse(own.decisionVisible, buyerView)
            XCTAssertTrue(own.immersiveInspectionVisible, buyerView)

            let other = SeatLayerPickerLayoutDecision(makeContext(
                snapshot: snapshot,
                pendingSeatId: "seat-1",
                seatView: decodeSeatLayerSeatView(["seatId": "seat-2", "title": "A-12"])
            ))
            XCTAssertTrue(other.decisionVisible, buyerView)
        }
    }

    func testExpandedSheetHeightFlowsIntoBottomInsets() throws {
        let expanded = SeatLayerPickerLayoutDecision(
            makeContext(snapshot: try makeSnapshot(), phoneCartHeight: 420)
        )

        XCTAssertEqual(expanded.bottomChromeHeight, 420)
        XCTAssertEqual(expanded.viewportInsets.bottom, 420)
        XCTAssertEqual(
            expanded.bottomOverlayControlInset,
            420 + SeatLayerPickerReadyMetrics.immersiveControlInset
        )
    }

    func testTestModeReservesTruthBandAboveTheMap() throws {
        let decision = SeatLayerPickerLayoutDecision(
            makeContext(snapshot: try makeSnapshot(mode: "test"))
        )

        XCTAssertTrue(decision.isTestMode)
        XCTAssertTrue(decision.truthBandVisibleAtTop)
        XCTAssertEqual(
            decision.topChromeHeight,
            decision.primaryChromeHeight + SeatLayerPickerReadyMetrics.truthBandHeight
        )
    }

    func testTheScenesWayBackStartsUnderTheTestBadge() throws {
        let live = SeatLayerPickerLayoutDecision(makeContext(snapshot: try makeSnapshot()))
        let test = SeatLayerPickerLayoutDecision(makeContext(snapshot: try makeSnapshot(mode: "test")))
        // Under the Map | 3D control it stands clear of the badge already.
        XCTAssertEqual(live.sceneTopLine, live.primaryChromeHeight + 6)
        XCTAssertEqual(test.sceneTopLine, live.sceneTopLine)

        // With nothing else on the top line, the badge alone makes the room.
        let bare = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(mode: "test"),
            options: SeatLayerPickerOptions(chrome: SeatLayerPickerChromeOptions(priceLegend: false, map3D: false))
        ))
        XCTAssertEqual(bare.primaryChromeHeight, 0)
        XCTAssertGreaterThanOrEqual(
            bare.sceneTopLine,
            bare.anchorPlan.testBadgeTop(floorStripHeight: nil) + SeatLayerPickerSizeTokens.testChipHeight
        )
    }

    func testAPhonesLevelsStandInTheCornerAndTakeNoBandOfTheMap() throws {
        let decision = SeatLayerPickerLayoutDecision(
            makeContext(snapshot: try makeSnapshot(floors: ["Stalls", "Circle"]))
        )

        XCTAssertTrue(decision.levelButtonVisible)
        XCTAssertFalse(decision.floorRailVisible)
        XCTAssertFalse(decision.panelFloorStripVisible)
        XCTAssertEqual(decision.primaryChromeHeight, SeatLayerPickerReadyMetrics.topRailHeight)
    }

    func testATabletsLevelsStandInItsPanelAndTakeNoBandOfTheMap() throws {
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(floors: ["Stalls", "Circle"]),
            options: stripAskedFor,
            containerWidth: 1180,
            containerHeight: 820
        ))

        XCTAssertTrue(decision.panelFloorStripVisible)
        XCTAssertFalse(decision.floorRailVisible)
        XCTAssertFalse(decision.levelButtonVisible)
        XCTAssertEqual(decision.primaryChromeHeight, 0)
    }

    /// The prices of the wide layout are a list in its side panel: the map
    /// keeps the band that the phone's row of chips takes.
    func testATabletsPricesTakeNoBandOverTheMap() throws {
        let tablet = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(), containerWidth: 1180, containerHeight: 820
        ))
        XCTAssertTrue(tablet.priceLegendVisible)
        XCTAssertFalse(tablet.topRailVisible)
        XCTAssertEqual(tablet.viewportInsets.top, 0)
        XCTAssertEqual(tablet.wideRailWidth, SeatLayerPickerSizeTokens.widePanelWidth)

        let phone = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(), containerWidth: 390, containerHeight: 844
        ))
        XCTAssertTrue(phone.topRailVisible)
        XCTAssertEqual(phone.viewportInsets.top, SeatLayerPickerReadyMetrics.topRailHeight)
    }

    func testTheSceneHasNoLevelsToChoose() throws {
        for wide in [false, true] {
            let decision = SeatLayerPickerLayoutDecision(makeContext(
                snapshot: try makeSnapshot(floors: ["Stalls", "Circle"], buyerView: "venue3d"),
                isRegularWidth: wide,
                options: stripAskedFor
            ))
            XCTAssertFalse(decision.floorRailVisible)
            XCTAssertFalse(decision.panelFloorStripVisible)
            XCTAssertFalse(decision.levelButtonVisible)
        }
    }

    /// The strip on a phone's map, which a host has to ask for.
    private var stripAskedFor: SeatLayerPickerOptions {
        SeatLayerPickerOptions(chrome: SeatLayerPickerChromeOptions(floorStrip: true))
    }

    func testTheStripAskedForAddsItsBand() throws {
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(floors: ["Stalls", "Circle"]),
            options: stripAskedFor
        ))

        XCTAssertTrue(decision.floorRailVisible)
        XCTAssertFalse(decision.levelButtonVisible)
        XCTAssertEqual(
            decision.primaryChromeHeight,
            SeatLayerPickerReadyMetrics.topRailHeight
                + SeatLayerPickerReadyMetrics.floorRailHeight
        )
    }

    func testTheRailsBandsGrowWithTheirText() throws {
        // `type.scaleClamp.rail` is 1.3; the largest step under it is 1.24.
        // The legend's band and chips grow by it, and the levels' chips do
        // while the air around them stays: the band the map is told about is
        // the one that is drawn.
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(floors: ["Stalls", "Circle"]),
            options: stripAskedFor,
            railScale: 1.24
        ))

        XCTAssertEqual(decision.primaryChromeHeight, 44 * 1.24 + 44 + 28 * 0.24, accuracy: 1e-9)
        XCTAssertEqual(
            SeatLayerPickerReadyMetrics.floorRailHeight(railScale: 1.24)
                - SeatLayerPickerReadyMetrics.floorRailHeight,
            SeatLayerPickerSizeTokens.floorChipHeight * 0.24,
            accuracy: 1e-9
        )
    }

    func testSmallerTextKeepsTheRailsDesignHeights() throws {
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(floors: ["Stalls", "Circle"]),
            options: stripAskedFor,
            railScale: 0.82
        ))

        XCTAssertEqual(
            decision.primaryChromeHeight,
            SeatLayerPickerReadyMetrics.topRailHeight + SeatLayerPickerReadyMetrics.floorRailHeight
        )
    }

    func testHeldSidewaysTheLevelsShareTheTopLineWhereTheyFit() throws {
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(mode: "test", floors: ["Stalls", "Circle"]),
            isRegularHeight: false,
            options: stripAskedFor,
            containerWidth: 852,
            containerHeight: 393,
            levelsFitTopLine: true
        ))

        XCTAssertTrue(decision.levelsOnTopLine)
        // The levels' own line is given back to the map.
        XCTAssertEqual(decision.primaryChromeHeight, SeatLayerPickerReadyMetrics.topRailHeight)
        XCTAssertEqual(
            decision.topChromeHeight,
            SeatLayerPickerReadyMetrics.topRailHeight + SeatLayerPickerReadyMetrics.truthBandHeight
        )
    }

    func testOnANarrowMapTheTestChipGoesUnderTheControl() throws {
        for buyerView in ["map", "venue3d"] {
            let snapshot = try makeSnapshot(mode: "test", buyerView: buyerView, venue3D: true)
            let beside = SeatLayerPickerLayoutDecision(makeContext(snapshot: snapshot, supportsVenue3D: true))
            let under = SeatLayerPickerLayoutDecision(makeContext(
                snapshot: snapshot, chipFitsTopLine: false, supportsVenue3D: true
            ))

            XCTAssertTrue(under.showsBuyerViewControl, buyerView)
            XCTAssertFalse(beside.testChipUnderControl, buyerView)
            XCTAssertTrue(under.testChipUnderControl, buyerView)
            // The page and the scene's own line are told how far down it reaches.
            let chipBottom = under.anchorPlan.leadingRailTop + SeatLayerPickerSizeTokens.testChipHeight
            XCTAssertGreaterThanOrEqual(under.topChromeHeight, chipBottom, buyerView)
            XCTAssertEqual(under.sceneTopLine, chipBottom + 6, buyerView)
            XCTAssertGreaterThan(under.topChromeHeight, beside.topChromeHeight, buyerView)
        }

        let live = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(venue3D: true), chipFitsTopLine: false, supportsVenue3D: true
        ))
        XCTAssertFalse(live.testChipUnderControl)
    }

    func testTheWayBackOutOfASectionHasTheCornerOfAWideMap() throws {
        let section = try makeSnapshot(mode: "test", rung: "seats", focusedSection: "s-1")
        func decide(
            _ snapshot: SeatLayerPickerSnapshot,
            wide: Bool = true,
            chrome: SeatLayerPickerChromeOptions = SeatLayerPickerChromeOptions()
        ) -> Bool {
            SeatLayerPickerLayoutDecision(makeContext(
                snapshot: snapshot,
                options: SeatLayerPickerOptions(chrome: chrome),
                containerWidth: wide ? 1032 : 393,
                containerHeight: wide ? 1376 : 852
            )).backDiscInCorner
        }

        XCTAssertTrue(decide(section))
        XCTAssertFalse(decide(section, wide: false), "the phone's column has its own way back")
        XCTAssertFalse(decide(try makeSnapshot(mode: "test")), "the whole venue has no step back")
        XCTAssertFalse(decide(section, chrome: SeatLayerPickerChromeOptions(overview: false)))
    }

    func testTheLevelsKeepTheirOwnLineUprightOrWhenTheyDoNotFit() throws {
        let floors = try makeSnapshot(floors: ["Stalls", "Circle"])
        let cases: [(String, SeatLayerPickerLayoutContext)] = [
            ("upright", makeContext(
                snapshot: floors, options: stripAskedFor,
                containerWidth: 393, containerHeight: 852, levelsFitTopLine: true
            )),
            ("sideways, too wide", makeContext(
                snapshot: floors, isRegularHeight: false, options: stripAskedFor,
                containerWidth: 852, containerHeight: 393, levelsFitTopLine: false
            )),
        ]
        for (name, context) in cases {
            let decision = SeatLayerPickerLayoutDecision(context)
            XCTAssertFalse(decision.levelsOnTopLine, name)
            XCTAssertEqual(
                decision.primaryChromeHeight,
                SeatLayerPickerReadyMetrics.topRailHeight + SeatLayerPickerReadyMetrics.floorRailHeight,
                name
            )
        }
    }

    func testTheLevelsOnTheTopLineStandInTheMiddleOfTheSwitchesLine() {
        let strip = 34.0
        let withSwitch = SeatLayerPickerAnchorPlan(
            topTrailingControlHeight: SeatLayerPickerSizeTokens.viewModeControlHeight
        )
        XCTAssertEqual(
            withSwitch.topLineLevelsTop(stripHeight: strip),
            SeatLayerPickerSizeTokens.mapAnchorInset
                + (SeatLayerPickerSizeTokens.viewModeControlHeight - strip) / 2
        )
        XCTAssertEqual(
            SeatLayerPickerAnchorPlan().topLineLevelsTop(stripHeight: strip),
            SeatLayerPickerSizeTokens.mapAnchorInset
        )
    }

    func testLoadingPhaseAlwaysShowsTheStatusOverlay() throws {
        let decision = SeatLayerPickerLayoutDecision(
            makeContext(snapshot: nil, phase: .loading)
        )

        XCTAssertTrue(decision.statusOverlayVisible)
        XCTAssertTrue(decision.interactionBlocked)
        XCTAssertFalse(decision.priceLegendVisible)
        XCTAssertEqual(decision.viewportInsetKey.hasPrefix("-:"), true)
    }

    func testTheCompositionIsKeyedOffThePickersOwnContainerWidth() throws {
        // A regular size class describes the WINDOW. A picker handed a narrow
        // box inside it — a split view, a sheet, an iPad sidebar — is a phone.
        let narrow = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            isRegularWidth: true,
            containerWidth: 420
        ))
        XCTAssertFalse(narrow.usesWideLayout)

        let wide = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            isRegularWidth: false,
            containerWidth: SeatLayerPickerSizeTokens.wideBreakpoint,
            containerHeight: SeatLayerPickerSizeTokens.tabletShortestSide
        ))
        XCTAssertTrue(wide.usesWideLayout)

        // Between the two breakpoints the compact composition holds.
        let between = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            isRegularWidth: true,
            containerWidth: SeatLayerPickerSizeTokens.phoneBreakpoint + 1
        ))
        XCTAssertFalse(between.usesWideLayout)
    }

    func testAPhoneHeldSidewaysKeepsThePhoneLayout() throws {
        // Every iPhone held sideways is shorter than `tabletShortestSide`, and
        // the larger ones are wider than `wideBreakpoint`: the box the picker
        // measures, safe areas included. Plus and Pro Max are also regular in
        // width. The 320-point SE (1st generation) runs the iOS 15 floor.
        let sideways: [(String, Double, Double, Bool)] = [
            ("iPhone SE (1st generation)", 568, 320, false),
            ("iPhone SE", 667, 375, false),
            ("iPhone 16", 852, 393, false),
            ("iPhone 16 Pro", 874, 402, false),
            ("iPhone 16 Plus", 932, 430, true),
            ("iPhone 16 Pro Max", 956, 440, true),
        ]
        for (name, width, height, regularWidth) in sideways {
            let decision = SeatLayerPickerLayoutDecision(makeContext(
                snapshot: try makeSnapshot(),
                isRegularWidth: regularWidth,
                isRegularHeight: false,
                containerWidth: width,
                containerHeight: height
            ))
            XCTAssertFalse(decision.usesWideLayout, name)
            XCTAssertGreaterThan(decision.bottomChromeHeight, 0, "\(name) keeps the one-row cart")
            XCTAssertEqual(decision.viewportInsets.right, 0, name)
        }
    }

    func testATabletBoxStillTakesTheWideLayout() throws {
        let tablets: [(String, Double, Double)] = [
            ("iPad mini landscape", 1133, 744),
            ("iPad Air 11 landscape", 1180, 820),
            ("iPad Pro 13 landscape", 1376, 1032),
            ("iPad Pro 13 portrait", 1032, 1376),
        ]
        for (name, width, height) in tablets {
            let decision = SeatLayerPickerLayoutDecision(makeContext(
                snapshot: try makeSnapshot(),
                isRegularWidth: true,
                containerWidth: width,
                containerHeight: height
            ))
            XCTAssertTrue(decision.usesWideLayout, name)
        }
        // Upright on the smaller iPads the box is under `wideBreakpoint`.
        let upright = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            isRegularWidth: true,
            containerWidth: 820,
            containerHeight: 1180
        ))
        XCTAssertFalse(upright.usesWideLayout)
    }

    func testAWideButShortBoxIsLaidOutAsAPhone() throws {
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            isRegularWidth: true,
            containerWidth: 1000,
            containerHeight: SeatLayerPickerSizeTokens.tabletShortestSide - 1
        ))
        XCTAssertFalse(decision.usesWideLayout)
    }

    func testAnAppThatAsksForTheWideLayoutGetsItSideways() throws {
        var options = SeatLayerPickerOptions()
        options.layout = .wide
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            isRegularWidth: false,
            isRegularHeight: false,
            options: options,
            containerWidth: 852,
            containerHeight: 393
        ))
        XCTAssertTrue(decision.usesWideLayout)
    }

    func testBeforeTheFirstMeasureASidewaysPhoneIsAPhone() throws {
        // Plus and Pro Max held sideways are regular in width, compact in height.
        let sideways = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            isRegularWidth: true,
            isRegularHeight: false,
            containerWidth: nil
        ))
        XCTAssertFalse(sideways.usesWideLayout)
    }

    func testAnUnmeasuredContainerStillFallsBackToTheSizeClass() throws {
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            isRegularWidth: true,
            containerWidth: nil
        ))

        XCTAssertTrue(decision.usesWideLayout)
    }

    func testWithNoDockTheBottomAnchorsSitAtTheMapsOwnEdge() throws {
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(),
            bottomSafeInset: 34
        ))

        XCTAssertFalse(decision.dockMounted)
        XCTAssertEqual(decision.anchorPlan.bottomLift, 0)
        XCTAssertEqual(
            decision.anchorPlan.insets(for: .bottomTrailing).bottom,
            SeatLayerPickerSizeTokens.mapAnchorInset
        )
    }

    func testAMountedDockAbsorbsTheSafeInsetOnceAndLiftsTheAnchors() throws {
        var options = SeatLayerPickerOptions()
        options.chrome.showDockBar = true
        let decision = SeatLayerPickerLayoutDecision(makeContext(
            snapshot: try makeSnapshot(rung: "seats", focusedSection: "s-1"),
            options: options,
            bottomSafeInset: 34
        ))

        XCTAssertTrue(decision.dockMounted)
        XCTAssertEqual(
            decision.anchorPlan.bottomLift,
            SeatLayerPickerSizeTokens.dockBarHeight + 34
        )
        XCTAssertEqual(
            decision.bottomChromeHeight,
            SeatLayerPickerSizeTokens.peekHeight + SeatLayerPickerSizeTokens.dockBarHeight + 34
        )
    }

    // MARK: - Fixtures

    private func makeContext(
        snapshot: SeatLayerPickerSnapshot?,
        phase: SeatLayerPickerPhase = .ready(ReadyInfo(nil)),
        pendingSeatId: String? = nil,
        hasActivePrompt: Bool = false,
        isRegularWidth: Bool = false,
        isRegularHeight: Bool = true,
        isAccessibilityTypeSize: Bool = false,
        phoneCartHeight: Double = SeatLayerPickerSizeTokens.peekHeight,
        options: SeatLayerPickerOptions = SeatLayerPickerOptions(),
        containerWidth: Double? = nil,
        containerHeight: Double? = nil,
        levelsFitTopLine: Bool = false,
        chipFitsTopLine: Bool = true,
        supportsVenue3D: Bool = false,
        railScale: Double = 1,
        bottomSafeInset: Double = 0,
        seatView: SeatLayerSeatView? = nil
    ) -> SeatLayerPickerLayoutContext {
        SeatLayerPickerLayoutContext(
            snapshot: snapshot,
            bundle: makeBundle(),
            seatView: seatView,
            phase: phase,
            supportsVenue3D: supportsVenue3D,
            options: options,
            pendingSeatId: pendingSeatId,
            hasActivePrompt: hasActivePrompt,
            isRegularWidth: isRegularWidth,
            isRegularHeight: isRegularHeight,
            isAccessibilityTypeSize: isAccessibilityTypeSize,
            phoneCartHeight: phoneCartHeight,
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            levelsFitTopLine: levelsFitTopLine,
            chipFitsTopLine: chipFitsTopLine,
            railScale: railScale,
            bottomSafeInset: bottomSafeInset
        )
    }

    private func makeBundle() -> BundleInfo {
        BundleInfo([
            "bundle": "test",
            "protocol": ["min": 2, "max": 2],
            "capabilities": .array(["native-chrome-contract-v1"].map(JSONValue.string)),
            "commands": .array(["picker.setViewportInsets"].map(JSONValue.string)),
            "events": .array(["picker.snapshot"].map(JSONValue.string)),
        ])
    }

    private func makeSnapshot(
        mode: String = "live",
        floors: [String] = [],
        rung: String = "zones",
        focusedSection: String? = nil,
        buyerView: String = "map",
        venue3D: Bool = false
    ) throws -> SeatLayerPickerSnapshot {
        var map: [String: JSONValue] = [
            "rung": .string(rung),
            "buyerView": .string(buyerView),
        ]
        if let focusedSection { map["focusedSectionId"] = .string(focusedSection) }
        if !floors.isEmpty {
            map["floors"] = .array(floors.enumerated().map { index, label in
                .object(["id": .string("floor-\(index)"), "name": .string(label)])
            })
        }
        return try XCTUnwrap(decodeSeatLayerPickerSnapshot([
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "layout-session",
            "revision": 1,
            "event": ["key": "event", "currency": "EUR", "mode": .string(mode)],
            "map": .object(map),
            "features": ["venue3d": .bool(venue3D)],
            "catalog": ["categories": .array([
                .object([
                    "key": "standard",
                    "label": "Standard",
                    "price": 30,
                    "available": 12,
                ]),
            ])],
        ]))
    }
}
