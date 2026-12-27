import SwiftUI
import XCTest
@testable import SeatLayer

/// First rendered coverage of the picker chrome. The package unit suite runs on
/// macOS, where the view files are not even compiled, so these run in a
/// simulator and compare a fixed phone canvas against checked-in PNGs.
@available(iOS 16.0, *)
@MainActor
final class ChromeGoldenTests: XCTestCase {
    func testHeaderGolden() throws {
        let fixture = makeFixture()
        try renderBothSchemes(
            named: "header",
            fixture: fixture,
            // One bar on an empty canvas: the loose whole-canvas
            // fraction is larger than the subject itself.
            allowedDifferingFraction: GoldenCanvas.smallChromeDifferingFraction
        ) {
            VStack {
                SeatLayerPickerHeader(onClose: {}, compact: true)
                Spacer()
            }
        }
    }

    func testConfirmCardGolden() throws {
        let fixture = makeFixture(confirmSelection: true)
        XCTAssertNotNil(fixture.presentation.pendingSeat)
        try renderBothSchemes(named: "confirm-card", fixture: fixture) {
            SeatLayerPickerSeatConfirmation()
        }
    }

    func testCartSheetCollapsedGolden() throws {
        let fixture = makeFixture(seatCount: 3)
        fixture.presentation.sheetDetent = .peek
        try renderBothSchemes(named: "cart-sheet-collapsed", fixture: fixture) {
            VStack {
                Spacer()
                SeatLayerPickerCartSheet(onCheckout: { _ in })
            }
        }
    }

    func testCartSheetCollapsedEmptyGolden() throws {
        let fixture = makeFixture(seatCount: 0)
        fixture.presentation.sheetDetent = .peek
        try renderBothSchemes(named: "cart-sheet-collapsed-empty", fixture: fixture) {
            VStack {
                Spacer()
                SeatLayerPickerCartSheet(onCheckout: { _ in })
            }
        }
    }

    func testCartSheetExpandedGolden() throws {
        // Four cards against a three-card cap: the fourth is the sliver that
        // tells the buyer the region scrolls.
        let fixture = makeFixture(seatCount: 4)
        fixture.presentation.sheetDetent = .open
        try renderBothSchemes(named: "cart-sheet-expanded", fixture: fixture) {
            VStack {
                Spacer()
                SeatLayerPickerCartSheet(onCheckout: { _ in })
            }
        }
    }

    func testFilmOfTheSheet() throws {
        try filmSheet("opens", from: .peek, to: .open)
        try filmSheet("closes", from: .open, to: .peek)
    }

    private func filmSheet(
        _ name: String,
        from before: SeatLayerPickerSheetDetent,
        to after: SeatLayerPickerSheetDetent
    ) throws {
        SeatLayerPickerMotion.capturing = false
        defer { SeatLayerPickerMotion.capturing = true }
        let fixture = makeFixture(seatCount: 3)
        let view = VStack {
            Spacer()
            SeatLayerPickerCartSheet(onCheckout: { _ in })
        }
        .background(Color.pink)
        .environmentObject(fixture.controller)
        .environmentObject(fixture.presentation)
        .environment(\.seatLayerPickerStyle, fixture.style)
        let host = UIHostingController(rootView: view)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: GoldenCanvas.size)
        window.rootViewController = host
        window.makeKeyAndVisible()
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        fixture.presentation.sheetDetent = before
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let crop = CGRect(x: 0, y: 480, width: 390, height: 364)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        func shot() -> UIImage {
            UIGraphicsImageRenderer(size: crop.size, format: format).image { _ in
                window.drawHierarchy(
                    in: CGRect(x: 0, y: -crop.minY, width: 390, height: 844),
                    afterScreenUpdates: false
                )
            }
        }
        var shots = [shot()]
        var times = [0]
        fixture.presentation.sheetDetent = after
        let start = Date()
        for _ in 0..<31 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.012))
            shots.append(shot())
            times.append(Int(Date().timeIntervalSince(start) * 1_000))
        }
        print("FILM \(name) \(times)")
        let columns = 8
        let size = CGSize(width: 398 * columns, height: 372 * 4)
        let sheet = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.gray.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, shot) in shots.enumerated() {
                shot.draw(at: CGPoint(x: 398 * (index % columns), y: 372 * (index / columns)))
            }
        }
        try sheet.pngData()?.write(to: GoldenStore.url(for: "film-\(name)"))
        window.isHidden = true
        window.rootViewController = nil
    }

    func testBestSeatsFormGolden() throws {
        let fixture = makeFixture(seatCount: 0)
        try renderBothSchemes(named: "best-seats-form", fixture: fixture) {
            VStack {
                Spacer()
                SeatLayerBestSeatsForm().padding(14)
            }
        }
    }

    func testToastGolden() throws {
        let fixture = makeFixture(seatCount: 2)
        let queue = seatLayerPickerToasts(for: fixture.controller)
        queue.show(
            SeatLayerPickerToast(
                fixture.style.strings.text(.seatsJustTaken),
                tone: .error,
                actionLabel: fixture.style.strings.text(.reselectSeatsOther),
                id: UUID(uuidString: "00000000-0000-0000-0000-0000000000C1")!
            )
        )
        try renderBothSchemes(
            named: "toast",
            fixture: fixture,
            // One bar on an empty canvas: the loose whole-canvas
            // fraction is larger than the subject itself.
            allowedDifferingFraction: GoldenCanvas.smallChromeDifferingFraction
        ) {
            SeatLayerPickerToastBandBody(
                queue: queue,
                bottomInset: 0,
                lifted: false
            )
        }
    }

    func testMapControlsColumnGolden() throws {
        let fixture = makeFixture()
        try renderBothSchemes(
            named: "map-controls",
            fixture: fixture,
            // One bar on an empty canvas: the loose whole-canvas
            // fraction is larger than the subject itself.
            allowedDifferingFraction: GoldenCanvas.smallChromeDifferingFraction
        ) {
            SeatLayerPickerMapControls()
        }
    }

    func testAccessibilityPanelGolden() throws {
        let fixture = makeFixture()
        try renderBothSchemes(named: "accessibility-panel", fixture: fixture) {
            // No fixed height: the sheet sizes to its own content — two
            // provisions and the VIEW group — and this golden is what proves
            // it, rather than a frame that would hide a bound-tall sheet with
            // a hole in the middle.
            SeatLayerPickerAccessibilityFilters()
                .frame(width: GoldenCanvas.size.width)
                .frame(
                    width: GoldenCanvas.size.width,
                    height: GoldenCanvas.size.height,
                    alignment: .bottom
                )
        }
    }

    /// Longer words for the number of seats take their room from the name. In
    /// large type the number stands under the name.
    func testTheNumberOfSeatsIsNeverCut() throws {
        for (name, locale, type) in [
            ("accessibility-panel-greek", "el", DynamicTypeSize.large),
            ("accessibility-panel-large", "en", DynamicTypeSize.accessibility1),
        ] {
            var fixture = makeFixture(jumpsToSeats: true)
            fixture.style.strings = SeatLayerPickerStrings(localeIdentifier: locale)
            try renderBothSchemes(named: name, fixture: fixture) {
                SeatLayerPickerAccessibilityFilters()
                    .frame(width: GoldenCanvas.size.width)
                    .frame(
                        width: GoldenCanvas.size.width,
                        height: GoldenCanvas.size.height,
                        alignment: .bottom
                    )
                    .environment(\.dynamicTypeSize, type)
            }
        }
    }

    // MARK: - Harness

    struct Fixture {
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        var style: SeatLayerPickerStyleEnvironment
    }

    private func renderBothSchemes<Content: View>(
        named name: String,
        fixture: Fixture,
        allowedDifferingFraction: Double = GoldenCanvas.allowedDifferingFraction,
        @ViewBuilder content: () -> Content
    ) throws {
        let view = content()
            .environmentObject(fixture.controller)
            .environmentObject(fixture.presentation)
            .environment(\.seatLayerPickerStyle, fixture.style)
        try assertGolden(
            name: name,
            colorScheme: .light,
            view,
            allowedDifferingFraction: allowedDifferingFraction
        )
        try assertGolden(
            name: name,
            colorScheme: .dark,
            view,
            allowedDifferingFraction: allowedDifferingFraction
        )
    }

    private func makeFixture(
        confirmSelection: Bool = false,
        seatCount: Int = 2,
        jumpsToSeats: Bool = false
    ) -> Fixture {
        var options = SeatLayerPickerOptions()
        options.confirmSelection = confirmSelection
        options.enableBestAvailable = true
        options.layout = .phone
        // The map control column is otherwise a single disc on a phone.
        options.chrome.phoneOverview = true
        options.chrome.phoneColorblind = true

        let controller = SeatLayerPickerController(
            transport: InertTransport(),
            bundleInfo: BundleInfo([
                "bundle": "golden",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(([
                    "native-chrome-contract-v1",
                    "access-needs-v1",
                    "colorblind-safe",
                    "viewport-insets-v1",
                ] + (jumpsToSeats ? ["accessibility-focus-v1"] : [])).map(JSONValue.string)),
                "commands": .array([
                    "picker.setAccessibilityFilter",
                    "picker.setLimitedViewFilter",
                    "picker.setColorblindSafe",
                    "picker.setViewportInsets",
                    "picker.zoomIn",
                    "picker.zoomOut",
                    "picker.zoomToFit",
                    "picker.bestAvailable",
                    "picker.focusAccessibilityFilter",
                ].map(JSONValue.string)),
                "events": .array(["picker.snapshot"]),
            ]),
            revisionWaitNanoseconds: 1_000_000
        )
        controller.markReady(
            ReadyInfo([
                "protocol": 2,
                "mode": "live",
                "transport": "ios",
                "chart": ["event": "golden-event"],
            ]),
            payload: nil
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: options
        )
        controller.accept(snapshot: goldenSnapshot(seatCount: seatCount))

        var style = SeatLayerPickerStyleEnvironment()
        style.options = options
        return Fixture(controller: controller, presentation: presentation, style: style)
    }

    private func goldenSnapshot(seatCount: Int = 2) -> JSONValue {
        let labels = (0..<seatCount).map { "A-\($0 + 11)" }
        let seats: [JSONValue] = labels.enumerated().map { index, label in
            .object([
                "id": .string("seat-\(index + 1)"),
                "label": .string(label),
                "objectId": "row-a",
                "objectType": "seat",
                "rowLabel": "Stalls-A",
                "seatNumber": .string("\(index + 11)"),
                "sectionLabel": "Stalls",
                "categoryKey": "standard",
                "currency": "EUR",
                "price": 45,
            ])
        }
        let items: [JSONValue] = labels.enumerated().map { index, label in
            .object([
                // ONE key for the whole row, as a runtime that keys its
                // cart lines by row hands them over: four tickets under one
                // `lineKey` must still be four cards.
                "lineKey": "line-row-a",
                "label": .string(label),
                "objectId": "row-a",
                "objectType": "seat",
                "categoryKey": "standard",
                "unitPrice": 45,
                "currency": "EUR",
                "quantity": 1,
                "seatId": .string("seat-\(index + 1)"),
                "sectionLabel": "Stalls",
                // The row arrives QUALIFIED, the way a chart that names its
                // rows after their section reports it. The card is titled
                // `Stalls` already, so it must print `A`.
                "rowLabel": "Stalls-A",
                "seatNumber": .string("\(index + 11)"),
            ])
        }
        return [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "golden-session",
            "revision": 1,
            "event": [
                "key": "golden-event",
                "name": "Opening Night",
                "currency": "EUR",
                "mode": "live",
            ],
            "features": ["accessibilityFilter": true, "limitedViewFilter": true],
            "map": [
                "rung": "zones",
                "buyerView": "map",
                "accessNeeds": .array([
                    ["key": "step-free", "count": 12],
                    ["key": "companion", "count": 4],
                ]),
                "accessibilityFilter": .array([]),
                "hideLimitedView": false,
                "colorblindSafe": false,
            ],
            "catalog": [
                "categories": .array([
                    .object([
                        "key": "standard",
                        "label": "Standard",
                        "color": "#4C6FFF",
                        "price": 45,
                        "available": 240,
                    ]),
                    .object([
                        "key": "premium",
                        "label": "Premium",
                        "color": "#B4614F",
                        "price": 95,
                        "available": 32,
                    ]),
                ]),
            ],
            "selection": [
                "seats": .array(seats),
                "validity": [
                    "isValid": true,
                    "count": .int(labels.count),
                    "required": .int(labels.count),
                    "remaining": 0,
                    "seats": .array(seats),
                    "violations": .array([]),
                ],
            ],
            "cart": [
                "currency": "EUR",
                "quantity": .int(labels.count),
                "total": .double(Double(labels.count) * 45),
                "items": .array(items),
            ],
            "hold": ["active": false],
        ]
    }
}

/// The goldens never mutate inventory; every command resolves to an empty
/// object so a stray call cannot hang a render.
private actor InertTransport: SeatLayerPickerCommandTransport {
    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        .object([:])
    }
}
