import XCTest
@testable import SeatLayer

/// The venue's own blocks stand on the page while it builds the map. The page
/// draws them and says so; these tests hold what the app asks for, and that its
/// own loading picture gives way to them and to nothing else.
@MainActor
final class PickerVenueSketchTests: XCTestCase {
    private let light = (ground: "#e9edf4", ink: "#172033")

    private func snapshot(prices: Bool = true, view3D: Bool = true) throws -> SeatLayerPickerSnapshot {
        var additions: [String: JSONValue] = [
            "map": ["rung": "zones", "buyerView": "map"],
            "features": ["venue3d": .bool(view3D)],
        ]
        if prices {
            additions["catalog"] = ["categories": [["key": "1", "label": "Standard", "price": 30]]]
        }
        return try XCTUnwrap(decodeSeatLayerPickerSnapshot(
            PickerPage.snapshot(revision: 1, additions: additions)
        ))
    }

    /// The ready-made layout, while the page loads or with its first snapshot.
    private func decide(
        _ snapshot: SeatLayerPickerSnapshot? = nil,
        wide: Bool = false,
        options: SeatLayerPickerOptions = SeatLayerPickerOptions(),
        railScale: Double = 1
    ) -> SeatLayerPickerLayoutDecision {
        SeatLayerPickerLayoutDecision(SeatLayerPickerLayoutContext(
            snapshot: snapshot,
            bundle: snapshot == nil ? nil : BundleInfo([
                "bundle": "test",
                "protocol": ["min": 2, "max": 2],
                "capabilities": ["native-chrome-contract-v1", "venue-3d-v1", "venue-3d-controls-v1"],
                "commands": ["picker.setBuyerView", "picker.setViewportInsets"],
                "events": ["picker.snapshot"],
            ]),
            seatView: nil,
            phase: snapshot == nil ? .loading : .ready(ReadyInfo(nil)),
            supportsVenue3D: snapshot != nil,
            options: options,
            pendingSeatId: nil,
            hasActivePrompt: false,
            isRegularWidth: wide,
            isAccessibilityTypeSize: false,
            phoneCartHeight: SeatLayerPickerSizeTokens.peekHeight,
            railScale: railScale
        ))
    }

    /// The phone's own column of three discs.
    private let corner: JSONValue = ["width": .double(60), "height": .double(152)]

    private func asked(
        _ sketch: SeatLayerPickerVenueSketch?,
        of profile: SeatLayerBridgeProfile = .picker()
    ) -> JSONValue? {
        profile.asking(for: sketch)
            .initPayload(configuration: SeatLayerConfiguration(event: "ev_demo"))["config"]?["venueSketch"]
    }

    // MARK: - What the app asks for

    func testThePageIsAskedForTheVenueInTheColoursOfTheMap() throws {
        let sketch = try XCTUnwrap(SeatLayerPickerVenueSketch(ground: light.ground, ink: light.ink))
        XCTAssertEqual(asked(sketch), ["ground": "#e9edf4", "ink": "#172033"])
        XCTAssertNil(asked(nil))
        XCTAssertNil(asked(nil, of: SeatLayerBridgeProfile.picker().asking(for: sketch)))
        XCTAssertTrue(
            SeatLayerBridgeProfile.picker().optionalCapabilities.contains(seatLayerVenueSketchCapability)
        )
        XCTAssertFalse(
            SeatLayerBridgeProfile.picker().requiredCapabilities.contains(seatLayerVenueSketchCapability)
        )
    }

    func testTheAppsOtherConfigStaysBesideIt() throws {
        let profile = SeatLayerBridgeProfile.picker().settingConfig(["other": "stays"])
        let sketch = try XCTUnwrap(SeatLayerPickerVenueSketch(ground: light.ground, ink: light.ink))
        for asking in [profile.asking(for: sketch), profile.asking(for: sketch).asking(for: nil)] {
            XCTAssertEqual(asking.config["other"], "stays")
        }
    }

    func testAColourGoesToThePageInTheOneFormItTakes() throws {
        let spelled = try XCTUnwrap(SeatLayerPickerVenueSketch(ground: "#FFE9EDF4", ink: "0A1B2C"))
        XCTAssertEqual(spelled.ground, "#e9edf4")
        XCTAssertEqual(spelled.ink, "#0a1b2c")
    }

    func testNoBlocksOnAGroundThatIsSeenThrough() {
        for ground in ["#00000000", "#80e9edf4", "transparent", ""] {
            XCTAssertNil(SeatLayerPickerVenueSketch(ground: ground, ink: light.ink), ground)
        }
        XCTAssertNil(SeatLayerPickerVenueSketch(ground: light.ground, ink: "ink"))
    }

    // MARK: - What will cover them

    func testAPhoneSaysTheBandThatItsControlsWillCover() throws {
        let loading = decide()
        let control = SeatLayerPickerReadyMetrics.topRailHeight(railScale: 1)
        let insets = try XCTUnwrap(loading.venueInsets.with3D)
        XCTAssertEqual(insets.top, control)
        XCTAssertEqual(insets.bottom, loading.bottomChromeHeight)
        XCTAssertGreaterThan(insets.bottom, 0)

        let sketch = try XCTUnwrap(SeatLayerPickerVenueSketch(
            ground: light.ground,
            ink: light.ink,
            insets: loading.venueInsets
        ))
        let sent = try XCTUnwrap(asked(sketch)?["insets3D"])
        XCTAssertEqual(sent, insets.bridgeValue)
        XCTAssertEqual(sent["top"], .double(control))
        XCTAssertEqual(sent["corner"], corner)
    }

    func testTheNumbersAreThoseReportedOnceTheMapIsThere() throws {
        for wide in [false, true] {
            for scale in [1, 1.3] {
                let expected = decide(wide: wide, railScale: scale).venueInsets
                XCTAssertEqual(
                    expected.with3D,
                    decide(try snapshot(), wide: wide, railScale: scale).viewportInsets
                )
                XCTAssertEqual(
                    expected.onMap,
                    decide(try snapshot(view3D: false), wide: wide, railScale: scale).viewportInsets
                )
            }
        }
    }

    func testNoBandForAControlThePickerDoesNotHave() {
        var chrome = SeatLayerPickerChromeOptions()
        chrome.map3D = false
        for options in [SeatLayerPickerOptions(enable3D: false), SeatLayerPickerOptions(chrome: chrome)] {
            let insets = decide(options: options).venueInsets
            XCTAssertNil(insets.with3D)
            XCTAssertNil(SeatLayerPickerVenueSketch(
                ground: light.ground,
                ink: light.ink,
                insets: insets
            )?.bridgeValue["insets3D"])
        }
    }

    // MARK: - What the page says

    func testThePageSaysOnceThatTheVenueIsShown() {
        let page = UUID()
        let controller = SeatLayerPickerController()
        controller.beginLoading(owner: page)
        XCTAssertFalse(controller.venueShown)
        controller.acceptVenueShown(owner: UUID())
        XCTAssertFalse(controller.venueShown, "a page that is gone says nothing")
        controller.acceptVenueShown(owner: page)
        XCTAssertTrue(controller.venueShown)
        XCTAssertFalse(controller.isReady)
        XCTAssertFalse(controller.mapFramed)
    }

    func testAPageThatTakesAnothersPlaceStartsWithThePicture() {
        let ends: [@MainActor (SeatLayerPickerController) -> Void] = [
            { $0.beginLoading() },
            { $0.pageLost() },
            { $0.markDestroyed() },
        ]
        for end in ends {
            let controller = PickerPage.controller(capabilities: [seatLayerVenueSketchCapability])
            controller.acceptVenueShown()
            XCTAssertTrue(controller.venueShown)
            end(controller)
            XCTAssertFalse(controller.venueShown)
        }
    }

    // MARK: - What the loading view draws

    func testTheLoadingPictureGivesWayToTheVenue() {
        XCTAssertEqual(SeatLayerPickerLoadingLook(venueShown: false, slow: false), .silhouette(slow: false))
        XCTAssertEqual(SeatLayerPickerLoadingLook(venueShown: false, slow: true), .silhouette(slow: true))
        XCTAssertEqual(SeatLayerPickerLoadingLook(venueShown: true, slow: false), .venue)
        XCTAssertEqual(SeatLayerPickerLoadingLook(venueShown: true, slow: true), .slowWords)
    }

    func testItFadesInTheTimeOfTheDesignAndNotAtAllUnderReducedMotion() {
        let fade = SeatLayerPickerMotion.resolve(.exit, reduceMotion: false, curve: .easeExit)
        XCTAssertEqual(fade.durationMilliseconds, 180)
        let still = SeatLayerPickerMotion.resolve(.exit, reduceMotion: true, curve: .easeExit)
        XCTAssertEqual(still.durationMilliseconds, 0)
    }

    // MARK: - The report that lets the blocks go

    func testTheFirstReportIsSentWhereNothingCoversTheMap() async throws {
        let transport = PickerPageTransport()
        let controller = PickerPage.controller(
            transport: transport,
            capabilities: ["viewport-insets-v1", seatLayerVenueSketchCapability],
            commands: ["picker.setViewportInsets"]
        )
        XCTAssertFalse(controller.mapFramed)
        try await controller.setViewportInsets(.zero)
        let calls = await transport.calls
        XCTAssertEqual(calls, [.init(
            name: "picker.setViewportInsets",
            payload: ["top": .double(0), "right": .double(0), "bottom": .double(0), "left": .double(0)]
        )])
        XCTAssertTrue(controller.mapFramed)
    }

    func testTheCornerOfTheButtonsGoesWithTheReport() async throws {
        let transport = PickerPageTransport()
        let controller = PickerPage.controller(
            transport: transport,
            capabilities: ["viewport-insets-v1"],
            commands: ["picker.setViewportInsets"]
        )
        try await controller.setViewportInsets(
            SeatLayerPickerViewportInsets(corner: CGSize(width: 60, height: 152))
        )
        let calls = await transport.calls
        XCTAssertEqual(calls.first?.payload?["corner"], corner)
        for size in [CGSize(width: -1, height: 0), CGSize(width: 0, height: CGFloat.infinity)] {
            do {
                try await controller.setViewportInsets(SeatLayerPickerViewportInsets(corner: size))
                XCTFail("\(size) reached the page")
            } catch {}
        }
    }

    func testAMapThatNothingCoversIsReportedWithItsFirstSnapshot() throws {
        let bare = SeatLayerPickerOptions(chrome: SeatLayerPickerChromeOptions(
            priceLegend: false,
            floorSelector: false,
            mapControls: false,
            accessibility: false,
            cartSheet: false
        ))
        let ready = decide(try snapshot(), options: bare)
        XCTAssertEqual(ready.viewportInsets, .zero)
        XCTAssertNotEqual(ready.viewportInsetKey, decide(options: bare).viewportInsetKey)
    }
}
