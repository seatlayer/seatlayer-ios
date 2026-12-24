import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// Every part an app can replace, on a phone and on a tablet: with the picker
/// in the state where the part shows, the app's own stands there and the
/// ready-made one does not.
///
/// Read in a window. The app's own part is a see-through view that can be found
/// in it, so a picture tells whether the ready-made one is still drawn. The map
/// is a plain view of the test's own, so no page is loaded.
@available(iOS 16.0, *)
@MainActor
final class ReplaceEveryPartTests: XCTestCase {
    /// A builder is there for every part, and for nothing else.
    func testTheBuildersAreTheListOfParts() {
        XCTAssertEqual(
            Mirror(reflecting: SeatLayerPickerBuilders()).children.compactMap(\.label),
            SeatLayerPickerPart.allCases.map(\.rawValue)
        )
    }

    func testEveryPartOnAPhoneCanBeTheAppsOwn() async throws {
        for part in SeatLayerPickerPart.allCases { try await replace(part, on: .phone) }
    }

    func testEveryPartOnATabletCanBeTheAppsOwn() async throws {
        for part in SeatLayerPickerPart.allCases { try await replace(part, on: .wide) }
    }

    func testTheMapCanBeTheAppsOwn() async throws {
        for layout in [SeatLayerPickerLayoutMode.phone, .wide] {
            let readyMade = host(page(layout: layout), layout: layout)
            try await settle()
            XCTAssertNotNil(first(SeatLayerPickerMapView.self, under: readyMade))
            close(readyMade)

            let marks = Marks()
            let window = host(
                page(layout: layout, builders: SeatLayerPickerBuilders(map: marks.builder())),
                layout: layout
            )
            try await settle()
            XCTAssertTrue(isMarked(window))
            XCTAssertNil(first(SeatLayerPickerMapView.self, under: window))
            close(window)
        }
    }

    /// The filters come up in a sheet, which is a screen of its own.
    func testTheFiltersCanBeTheAppsOwn() async throws {
        for layout in [SeatLayerPickerLayoutMode.phone, .wide] {
            let fixture = makeFixture(Stage(), layout: layout)
            let marks = Marks()
            let window = host(
                AnyView(SeatLayerPickerScope(
                    presentation: fixture.presentation,
                    options: fixture.options,
                    builders: SeatLayerPickerBuilders(accessibilityFilters: marks.builder())
                ) { _ in SeatLayerPickerAccessibilityButton(open: true) }),
                layout: layout
            )
            for _ in 0..<12 where !isMarked(window) { try await settle() }
            XCTAssertTrue(isMarked(window), "\(layout)")
            close(window)
        }
    }

    // MARK: - Parts that stand in for the map

    /// Both ways a map can fail end in the same part.
    func testAVenueThatDidNotLoadHasTheAppsErrorView() async throws {
        for layout in [SeatLayerPickerLayoutMode.phone, .wide] {
            let fixture = makeFixture(Stage(), layout: layout)
            fixture.controller.chartLoadFailure = "chart_unreachable"
            let marks = Marks()
            let window = host(picker(fixture, SeatLayerPickerBuilders(
                map: Self.plainMap, error: marks.builder(fills: true)
            )), layout: layout)
            try await settle()
            XCTAssertTrue(isMarked(window))
            XCTAssertTrue(try picture(window).isRed(at: middleOfTheMap(layout)))
            close(window)
        }
    }

    /// "Try again" stands over a map that is ready, and the press is its own.
    func testAPressOnTheErrorViewDoesNotReachTheMap() async throws {
        let fixture = makeFixture(Stage(), layout: .phone)
        let window = host(
            picker(fixture, SeatLayerPickerBuilders(map: Self.plainMap)), layout: .phone
        )
        defer { close(window) }
        try await settle()
        let map = try XCTUnwrap(first(PlainMapView.self, under: window))
        let middle = middleOfTheMap(.phone)
        XCTAssertTrue(try XCTUnwrap(window.hitTest(middle, with: nil)).isDescendant(of: map))

        fixture.controller.chartLoadFailure = "chart_unreachable"
        try await settle()
        XCTAssertFalse(try XCTUnwrap(window.hitTest(middle, with: nil)).isDescendant(of: map))
    }

    /// From the first moment until the map is framed it is one view, so its
    /// motion does not start again when the page becomes ready.
    func testTheAppsLoadingViewIsMadeOnce() async throws {
        for layout in [SeatLayerPickerLayoutMode.phone, .wide] {
            let fixture = makeFixture(Stage(opens: false), layout: layout)
            let marks = Marks()
            let window = host(picker(fixture, SeatLayerPickerBuilders(
                map: Self.plainMap, loading: marks.builder(fills: true)
            )), layout: layout)
            try await settle()
            XCTAssertTrue(isMarked(window))

            fixture.controller.connect(transport: PartsTransport(), bundleInfo: Self.bundle)
            fixture.controller.markReady(Self.ready, payload: snapshot(Stage()))
            for _ in 0..<5 { try await settle() }
            XCTAssertFalse(isMarked(window), "the map is there")
            XCTAssertEqual(marks.made, 1)
            close(window)
        }
    }

    /// A view of the app's own needs no condition of its own.
    func testAPartWithNothingToSayIsNotAskedFor() async throws {
        for layout in [SeatLayerPickerLayoutMode.phone, .wide] {
            let marks = Marks()
            let builders = SeatLayerPickerBuilders(
                map: Self.plainMap,
                holdLapse: marks.builder(),
                actionError: marks.builder(),
                loading: marks.builder(),
                error: marks.builder(),
                empty: marks.builder(),
                accessPanel: marks.builder(),
                bookedOverlay: marks.builder()
            )
            let window = host(picker(makeFixture(Stage(), layout: layout), builders), layout: layout)
            try await settle()
            XCTAssertEqual(marks.made, 0)
            close(window)
        }
    }

    // MARK: - The ready-made part inside the app's own

    /// What a press on it does is told by `PickerPartsTests`.
    func testAWrappedCheckoutButtonIsTheSameButton() async throws {
        for layout in [SeatLayerPickerLayoutMode.phone, .wide] {
            for stage in [Stage(), Stage(selected: [Self.seat])] {
                let plain = try await shoot(stage, layout: layout, SeatLayerPickerBuilders(
                    map: Self.plainMap, checkoutBar: { $0.defaultContent }
                ))
                let marks = Marks()
                let window = host(picker(
                    makeFixture(stage, layout: layout),
                    SeatLayerPickerBuilders(map: Self.plainMap, checkoutBar: { context in
                        AnyView(context.defaultContent.background(Mark(marks: marks)))
                    })
                ), layout: layout)
                try await settle()
                XCTAssertTrue(isMarked(window), "the button has no size")
                XCTAssertLessThan(try picture(window).difference(from: plain), 0.002)
                close(window)
            }
        }
    }

    // MARK: - Try again

    func testOnePressLoadsThePageOnceInTheReadyMadePicker() async throws {
        let controller = SeatLayerPickerController()
        try await pressTryAgain(controller, in: page(layout: .phone, controller: controller))
    }

    func testOnePressLoadsThePageOnceInALayoutOfTheAppsOwn() async throws {
        let controller = SeatLayerPickerController()
        let configuration = Self.blankPage
        try await pressTryAgain(controller, in: AnyView(
            SeatLayerPickerScope(controller: controller) { controller in
                SeatLayerPickerMap(configuration: configuration, controller: controller)
            }
        ))
    }

    private func pressTryAgain(_ controller: SeatLayerPickerController, in view: AnyView) async throws {
        let window = host(view, layout: .phone)
        defer { close(window) }
        try await settle()
        let map = try XCTUnwrap(first(SeatLayerPickerMapView.self, under: window))
        for _ in 0..<2 {
            let page = try XCTUnwrap(map.subviews.first)
            controller.fail(.transport("Nothing answered."))
            let loads = controller.runtimeGeneration

            // Two quick presses.
            controller.retry()
            controller.retry()
            XCTAssertEqual(controller.phase, .loading)
            try await settle()
            XCTAssertEqual(controller.runtimeGeneration, loads + 1, "the page began more than once")
            XCTAssertEqual(controller.phase, .loading)
            XCTAssertEqual(map.subviews.count, 1)
            XCTAssertFalse(map.subviews.first === page)
            XCTAssertNil(page.window)
            XCTAssertTrue(first(SeatLayerPickerMapView.self, under: window) === map)
        }
    }

    // MARK: - One part

    private func replace(_ part: SeatLayerPickerPart, on layout: SeatLayerPickerLayoutMode) async throws {
        let name = "\(part.rawValue) on \(layout == .wide ? "a tablet" : "a phone")"
        let marks = Marks()
        guard let stage = stage(for: part, on: layout) else {
            // The documentation gives it to the other layout. This one never asks.
            let window = host(
                picker(makeFixture(Stage(), layout: layout), own(part, marks.builder())),
                layout: layout
            )
            try await settle()
            XCTAssertEqual(marks.made, 0, name)
            close(window)
            return
        }
        guard stage.standsInPicker else { return }

        let fixture = makeFixture(stage, layout: layout)
        let window = host(picker(fixture, own(part, marks.builder())), layout: layout)
        try await settle()
        if let then = stage.then {
            try await then(fixture)
            try await settle()
        }
        XCTAssertTrue(isMarked(window), "\(name): the app's own is not on the screen")
        let replaced = try picture(window)
        close(window)

        guard stage.readyMadeStands else { return }
        let readyMade = try await shoot(stage, layout: layout, SeatLayerPickerBuilders(map: Self.plainMap))
        XCTAssertGreaterThan(
            replaced.difference(from: readyMade), 0.0001,
            "\(name): the ready-made one is still drawn, or did not show at all"
        )

        guard stage.fills else { return }
        let filled = try await shoot(stage, layout: layout, own(part, marks.builder(fills: true)))
        XCTAssertTrue(
            filled.isRed(at: middleOfTheMap(layout)), "\(name): something stands over the app's own"
        )
    }

    private func own(
        _ part: SeatLayerPickerPart,
        _ builder: @escaping SeatLayerPickerPartBuilder
    ) -> SeatLayerPickerBuilders {
        var builders = SeatLayerPickerBuilders(map: Self.plainMap)
        builders[keyPath: Self.place(of: part)] = builder
        return builders
    }

    private static func place(
        of part: SeatLayerPickerPart
    ) -> WritableKeyPath<SeatLayerPickerBuilders, SeatLayerPickerPartBuilder?> {
        switch part {
        case .header: return \.header
        case .legend: return \.legend
        case .floorSelector: return \.floorSelector
        case .floorStrip: return \.floorStrip
        case .sectionNavigator: return \.sectionNavigator
        case .dockBar: return \.dockBar
        case .accessibilityFilters: return \.accessibilityFilters
        case .map: return \.map
        case .mapControls: return \.mapControls
        case .bestAvailable: return \.bestAvailable
        case .seatConfirmation: return \.seatConfirmation
        case .confirmCard: return \.confirmCard
        case .generalAdmissionPrompt: return \.generalAdmissionPrompt
        case .tablePrompt: return \.tablePrompt
        case .suiteRequest: return \.suiteRequest
        case .cartList: return \.cartList
        case .cartSheet: return \.cartSheet
        case .venue3D: return \.venue3D
        case .seatViewChrome: return \.seatViewChrome
        case .holdCountdown: return \.holdCountdown
        case .holdLapse: return \.holdLapse
        case .actionError: return \.actionError
        case .checkoutBar: return \.checkoutBar
        case .loading: return \.loading
        case .error: return \.error
        case .empty: return \.empty
        case .accessPanel: return \.accessPanel
        case .bookedOverlay: return \.bookedOverlay
        case .toast: return \.toast
        }
    }

    /// What the picker is brought to so that `part` shows, or nil where the part
    /// belongs to the other layout.
    private func stage(for part: SeatLayerPickerPart, on layout: SeatLayerPickerLayoutMode) -> Stage? {
        let wide = layout == .wide
        switch part {
        case .header, .legend, .mapControls, .checkoutBar:
            return Stage()
        case .map, .accessibilityFilters:
            // Each has a test of its own.
            return Stage(standsInPicker: false)
        case .floorSelector:
            return Stage(options: { if wide { $0.chrome.floorStrip = false } })
        case .floorStrip:
            return Stage(options: { $0.chrome.floorStrip = true })
        case .sectionNavigator:
            return wide ? Stage(options: { $0.chrome.sectionNavigator = true }) : nil
        case .dockBar:
            return Stage(
                map: ["rung": "seats", "focusedSectionId": "arena-b"],
                options: { $0.chrome.dock = true }
            )
        case .bestAvailable:
            return Stage(cartOpen: true)
        case .seatConfirmation:
            return wide ? Stage(selected: [Self.seat], asks: true) : nil
        case .confirmCard:
            return wide ? nil : Stage(selected: [Self.seat], asks: true)
        case .generalAdmissionPrompt:
            return Stage(then: { fixture in
                fixture.controller.accept(generalAdmissionCandidate: GAArea(
                    id: "floor", label: "Arena floor", available: 50,
                    categoryKey: "arena", price: 55, currency: "EUR"
                ))
            })
        case .tablePrompt:
            return Stage(selected: [Self.table])
        case .suiteRequest:
            return Stage(then: { fixture in
                fixture.controller.suiteRequest = SeatLayerPickerSuiteRequest(
                    id: "suite-4",
                    name: "Suite 4",
                    guests: 12,
                    guestsText: "12 guests",
                    kindText: "Whole suite",
                    priceText: "Price on request",
                    askText: "Ask for this suite",
                    seatId: "seat-1",
                    seatIds: ["seat-1"],
                    form: SeatLayerSuiteRequestForm(title: "Ask for Suite 4", send: "Send")
                )
            })
        case .cartList:
            return Stage(selected: [Self.seat], cartOpen: true)
        case .cartSheet:
            return wide ? nil : Stage()
        case .venue3D:
            return Stage(
                selected: [Self.seat],
                map: ["buyerView": "venue3d", "view3dTargetSeatId": "seat-1"]
            )
        case .seatViewChrome:
            return Stage(selected: [Self.seat], then: { fixture in
                fixture.controller.accept(seatView: [
                    "seatId": "seat-1",
                    "title": "View from C-6",
                    "caption": "A drawing of the venue, not a photograph",
                ])
            })
        case .holdCountdown:
            return Stage(selected: [Self.seat], hold: [
                "active": true,
                "expiresAt": .double((Date().timeIntervalSince1970 + 600) * 1_000),
            ])
        case .holdLapse:
            // A tablet draws no notice of its own.
            return Stage(readyMadeStands: !wide, then: { fixture in
                fixture.controller.holdLapse = SeatLayerPickerHoldLapse(
                    lapsedLabels: ["C-6"], recoverableLabels: ["C-6"]
                )
            })
        case .actionError:
            return Stage(then: { fixture in
                fixture.controller.record(.bridge(.init(
                    code: "conflict", message: "Seat C-6 has just been taken."
                )))
            })
        case .loading:
            return Stage(opens: false, fills: true)
        case .error:
            return Stage(fills: true, then: { $0.controller.fail(.transport("Nothing answered.")) })
        case .empty:
            return Stage(available: 0, fills: true)
        case .accessPanel:
            return Stage(fills: true, then: { fixture in
                fixture.controller.accept(accessUnavailable: BuyerAccessUnavailableEvent(
                    reason: .paused, code: nil, status: nil, retryable: true
                ))
            })
        case .bookedOverlay:
            return Stage(selected: [Self.seat], fills: true, then: { fixture in
                let handoff = try await fixture.presentation.checkout { _ in }
                try await Task.sleep(nanoseconds: 100_000_000)
                fixture.controller.bookingSubject.send(handoff)
            })
        case .toast:
            return Stage(then: { fixture in
                seatLayerPickerToasts(for: fixture.controller)
                    .show(SeatLayerPickerToast("Seat C-6 has just been taken."))
            })
        }
    }

    // MARK: - Harness

    private struct Stage {
        var selected: [JSONValue] = []
        /// Whether the buyer is still asked about the seat.
        var asks = false
        /// Whether the page is ready.
        var opens = true
        var available = 90
        var map: [String: JSONValue] = [:]
        var hold: JSONValue = ["active": false]
        var cartOpen = false
        /// Whether the picker shows the part by itself.
        var readyMadeStands = true
        /// Whether the part has the whole map to itself.
        var fills = false
        /// False for a part that is looked for in a test of its own.
        var standsInPicker = true
        var options: (inout SeatLayerPickerOptions) -> Void = { _ in }
        /// What happens once the picker is on the screen.
        var then: (@MainActor (Fixture) async throws -> Void)?
    }

    private struct Fixture {
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        let options: SeatLayerPickerOptions
    }

    private func makeFixture(_ stage: Stage, layout: SeatLayerPickerLayoutMode) -> Fixture {
        var options = SeatLayerPickerOptions()
        options.layout = layout
        options.confirmSelection = stage.asks
        options.haptics = false
        stage.options(&options)

        let controller = stage.opens
            ? SeatLayerPickerController(
                transport: PartsTransport(),
                bundleInfo: Self.bundle,
                revisionWaitNanoseconds: 1_000_000
            )
            : SeatLayerPickerController()
        let presentation = SeatLayerPickerPresentationModel(controller: controller, options: options)
        if stage.opens {
            controller.markReady(Self.ready, payload: snapshot(stage))
            controller.mapFramed = true
        }
        if stage.cartOpen { presentation.sheetDetent = .open }
        return Fixture(controller: controller, presentation: presentation, options: options)
    }

    private func picker(_ fixture: Fixture, _ builders: SeatLayerPickerBuilders) -> AnyView {
        AnyView(SeatLayerPicker(
            configuration: Self.blankPage,
            controller: fixture.controller,
            presentation: fixture.presentation,
            options: fixture.options,
            themeMode: .light,
            builders: builders,
            onCheckout: { _ in },
            onClose: {}
        ))
    }

    /// The picker over a page of its own, which never answers.
    private func page(
        layout: SeatLayerPickerLayoutMode,
        controller: SeatLayerPickerController? = nil,
        builders: SeatLayerPickerBuilders = SeatLayerPickerBuilders()
    ) -> AnyView {
        var options = SeatLayerPickerOptions()
        options.layout = layout
        return AnyView(SeatLayerPicker(
            configuration: Self.blankPage,
            controller: controller,
            options: options,
            themeMode: .light,
            builders: builders,
            onCheckout: { _ in }
        ))
    }

    private func shoot(
        _ stage: Stage,
        layout: SeatLayerPickerLayoutMode,
        _ builders: SeatLayerPickerBuilders
    ) async throws -> Picture {
        let fixture = makeFixture(stage, layout: layout)
        let window = host(picker(fixture, builders), layout: layout)
        defer { close(window) }
        try await settle()
        if let then = stage.then {
            try await then(fixture)
            try await settle()
        }
        return try picture(window)
    }

    private func host(_ view: AnyView, layout: SeatLayerPickerLayoutMode) -> UIWindow {
        SeatLayerPickerMotion.capturing = true
        let size = layout == .wide ? GoldenCanvas.tablet : GoldenCanvas.size
        let still = AnyView(view.transaction { $0.disablesAnimations = true })
        let controller = UIHostingController(rootView: still)
        controller.view.frame = CGRect(origin: .zero, size: size)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: size)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: size))
        }
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = controller
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        return window
    }

    private func close(_ window: UIWindow) {
        window.isHidden = true
        window.rootViewController = nil
    }

    private func settle() async throws {
        for _ in 0..<4 {
            try await Task.sleep(nanoseconds: 40_000_000)
            turnRunLoop()
        }
    }

    /// One short run-loop turn, so SwiftUI lays out what the last change
    /// asked for. Not callable from an async context under Swift 6.
    private func turnRunLoop() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }

    private func middleOfTheMap(_ layout: SeatLayerPickerLayoutMode) -> CGPoint {
        layout == .wide ? CGPoint(x: 400, y: 420) : CGPoint(x: 195, y: 420)
    }

    /// Whether the app's own part is in the window and has a size there.
    private func isMarked(_ window: UIWindow) -> Bool {
        window.layoutIfNeeded()
        guard let mark = first(MarkView.self, under: window) else { return false }
        let frame = mark.convert(mark.bounds, to: window)
        return !frame.isEmpty && frame.intersects(window.bounds)
    }

    private func first<Kind: UIView>(_ kind: Kind.Type, under view: UIView) -> Kind? {
        if let found = view as? Kind { return found }
        for child in view.subviews {
            if let found = first(kind, under: child) { return found }
        }
        return nil
    }

    private func picture(_ window: UIWindow) throws -> Picture {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return try XCTUnwrap(Picture(try XCTUnwrap(image.cgImage)))
    }

    // MARK: - The event

    private static var blankPage: SeatLayerConfiguration {
        var configuration = SeatLayerConfiguration(event: "ev_demo")
        configuration.pageURL = URL(string: "about:blank")
        return configuration
    }

    private static let plainMap: SeatLayerPickerPartBuilder = { _ in AnyView(PlainMap()) }

    private static var ready: ReadyInfo {
        ReadyInfo([
            "protocol": 2,
            "mode": "live",
            "transport": "ios",
            "chart": ["event": "ev_demo"],
        ])
    }

    private static var bundle: BundleInfo {
        BundleInfo([
            "bundle": "parts",
            "protocol": ["min": 2, "max": 2],
            "capabilities": .array([
                "native-chrome-contract-v1",
                "native-seat-view-chrome-v1",
                "access-needs-v1",
                "floor-stack-v1",
                "seat-view-v1",
                "table-quantity-v1",
                "venue-3d-v1",
                seatLayerScreenPointCapability,
            ].map(JSONValue.string)),
            "commands": .array([
                "picker.bestAvailable",
                "picker.continue",
                "picker.focusSection",
                "picker.openSeatView",
                "picker.overview",
                "picker.setAccessibilityFilter",
                "picker.setBuyerView",
                "picker.setFloor",
                "picker.setTableQuantity",
                "picker.zoomIn",
                "picker.zoomOut",
                "picker.zoomToFit",
            ].map(JSONValue.string)),
            "events": .array(["picker.snapshot", "seatView.changed"].map(JSONValue.string)),
        ])
    }

    private static let seat: JSONValue = [
        "id": "seat-1", "seatId": "seat-1", "label": "C-6",
        "objectId": "row-c", "objectType": "seat",
        "sectionLabel": "Arena B", "rowLabel": "C", "seatNumber": "6",
        "categoryKey": "arena", "currency": "EUR",
        "price": 120, "unitPrice": 120, "quantity": 1,
        "screenPoint": ["x": 180, "y": 330],
    ]

    private static let table: JSONValue = [
        "id": "table-2", "seatId": "table-2", "label": "T2",
        "objectId": "table-2", "objectType": "table", "bookingMode": "variable",
        "minOccupancy": 1, "maxOccupancy": 4, "capacity": 4,
        "sectionLabel": "Terrace", "rowLabel": "T2",
        "categoryKey": "arena", "currency": "EUR",
        "price": 180, "unitPrice": 180, "quantity": 2,
    ]

    private func snapshot(_ stage: Stage) -> JSONValue {
        let map: [String: JSONValue] = [
            "rung": .string(stage.selected.isEmpty ? "zones" : "seats"),
            "buyerView": "map",
            "atVenueFit": true,
            "canZoomIn": true,
            "canZoomOut": true,
            "accessNeeds": .array([["key": "step-free", "count": 12]]),
            "accessibilityFilter": .array([]),
            "floorMode": "all",
            "activeFloorId": "stalls",
            "floors": .array([
                ["id": "circle", "name": "Grand Circle"],
                ["id": "stalls", "name": "Stalls"],
            ]),
        ]
        return [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "parts-session",
            "revision": 1,
            "event": [
                "key": "ev_demo",
                "name": "Night at the Grand",
                "venue": "Grand Theatre",
                "startsAtLabel": "Fri 1 Jan, 19:30",
                "currency": "EUR",
                "mode": "live",
            ],
            "features": ["accessibilityFilter": true, "seatView": true, "venue3d": true],
            "map": .object(map.merging(stage.map) { $1 }),
            "catalog": [
                "categories": .array([
                    [
                        "key": "arena", "label": "Arena", "color": "#F43F5E",
                        "price": 120, "available": .int(stage.available),
                    ],
                    [
                        "key": "stalls", "label": "Stalls", "color": "#2F9E44",
                        "price": 75, "available": .int(stage.available),
                    ],
                ]),
                "sections": .array([
                    ["id": "arena-a", "label": "Arena A", "seatsLeft": 40],
                    ["id": "arena-b", "label": "Arena B", "seatsLeft": 32],
                ]),
            ],
            "selection": ["seats": .array(stage.selected), "maxSelection": 10],
            "cart": [
                "currency": "EUR",
                "quantity": .int(stage.selected.count),
                "total": .int(120 * stage.selected.count),
                "items": .array(stage.selected),
            ],
            "hold": stage.hold,
        ]
    }
}

/// The app's own parts of one picker.
@MainActor
private final class Marks {
    /// How many were made. A view that stays is made once.
    var made = 0

    /// - Parameter fills: over red, with all the room the part is given.
    func builder(fills: Bool = false) -> SeatLayerPickerPartBuilder {
        { [self] _ in
            fills
                ? AnyView(ZStack {
                    Color(UIColor(red: 1, green: 0, blue: 0, alpha: 1))
                    Mark(marks: self)
                })
                : AnyView(Mark(marks: self).frame(width: 44, height: 44))
        }
    }
}

private final class MarkView: UIView {}

private struct Mark: UIViewRepresentable {
    let marks: Marks

    func makeUIView(context: Context) -> MarkView {
        marks.made += 1
        return MarkView()
    }

    func updateUIView(_ uiView: MarkView, context: Context) {}
}

private final class PlainMapView: UIView {}

/// A grey ground in place of the page.
private struct PlainMap: UIViewRepresentable {
    func makeUIView(context: Context) -> PlainMapView {
        let view = PlainMapView()
        view.backgroundColor = UIColor(red: 0.91, green: 0.93, blue: 0.96, alpha: 1)
        return view
    }

    func updateUIView(_ uiView: PlainMapView, context: Context) {}
}

private actor PartsTransport: SeatLayerPickerCommandTransport {
    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        guard name == "picker.continue" else { return .object([:]) }
        return ["handoff": [
            "holdId": "hold-1",
            "expiresAt": .double((Date().timeIntervalSince1970 + 600) * 1_000),
            "currency": "EUR",
            "lineItems": .array([]),
            "total": 120,
        ]]
    }
}

/// The pixels of a window, for telling two of them apart.
private struct Picture {
    private let bytes: [UInt8]
    private let width: Int
    private let height: Int

    init?(_ image: CGImage) {
        width = image.width
        height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.bytes = bytes
    }

    func isRed(at point: CGPoint) -> Bool {
        let index = (Int(point.y) * width + Int(point.x)) * 4
        return bytes[index] > 200 && bytes[index + 1] < 90 && bytes[index + 2] < 90
    }

    /// The share of the pixels that are visibly not the same.
    func difference(from other: Picture) -> Double {
        guard bytes.count == other.bytes.count, !bytes.isEmpty else { return 1 }
        var differing = 0
        for index in stride(from: 0, to: bytes.count, by: 4) {
            for channel in 0..<3 where abs(
                Int(bytes[index + channel]) - Int(other.bytes[index + channel])
            ) > GoldenCanvas.channelTolerance {
                differing += 1
                break
            }
        }
        return Double(differing) / Double(width * height)
    }
}
