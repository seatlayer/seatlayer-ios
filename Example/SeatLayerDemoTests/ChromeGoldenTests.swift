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

    func testFilmOfTheCart() throws {
        typealias Seat = (section: String, row: String, number: String, note: Bool)
        func seats(_ names: [String], note: Bool = false) -> [Seat] {
            names.map { name in
                let p = name.split(separator: " ").map(String.init)
                return (p[0], p[1], p[2], note && p[1] == "A")
            }
        }
        let all = ["Stalls A 11", "Stalls A 12", "Stalls A 13", "Stalls B 5", "Circle C 7", "Circle C 8"]
        try film("chip", from: seats(all), to: seats(all.filter { $0 != "Stalls A 12" }))
        try film("firstchip", from: seats(all), to: seats(all.filter { $0 != "Stalls A 11" }))
        try film("card", from: seats(all), to: seats(all.filter { $0 != "Stalls B 5" }))
        try film("pair", from: seats(["Stalls B 5", "Circle C 7", "Circle C 8", "Circle D 1"]),
                 to: seats(["Stalls B 5", "Circle C 7", "Circle D 1"]))
        try film("line", from: seats(all, note: true), to: seats(all.filter { $0 != "Stalls A 12" }, note: true))
        try film("wrap", from: seats((1...7).map { "Stalls A \($0 + 10)" } + ["Stalls B 5"]),
                 to: seats((2...7).map { "Stalls A \($0 + 10)" } + ["Stalls B 5"]))
        // Which way an offset goes where one reads from the right.
        let probe = ZStack { Color.white; Color.red.frame(width: 40, height: 40).offset(x: -100) }
            .environment(\.layoutDirection, .rightToLeft)
        let picture = try XCTUnwrap(GoldenRenderer.image(of: probe, colorScheme: .light))
        try picture.pngData()?.write(to: GoldenStore.url(for: "film-rtl"))
    }

    private func film(
        _ name: String,
        from before: [(section: String, row: String, number: String, note: Bool)],
        to after: [(section: String, row: String, number: String, note: Bool)]
    ) throws {
        SeatLayerPickerMotion.capturing = false
        defer { SeatLayerPickerMotion.capturing = true }
        let fixture = makeFixture(seatCount: 0)
        fixture.presentation.sheetDetent = .open
        fixture.controller.accept(snapshot: filmSnapshot(before, revision: 2))
        let view = VStack {
            Spacer()
            SeatLayerPickerCartSheet(onCheckout: { _ in })
        }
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
        fixture.presentation.sheetDetent = .open
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let crop = CGRect(x: 0, y: 380, width: 390, height: 464)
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
        fixture.controller.accept(snapshot: filmSnapshot(after, revision: 3))
        let start = Date()
        for _ in 0..<23 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.012))
            shots.append(shot())
            times.append(Int(Date().timeIntervalSince(start) * 1_000))
        }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        shots[23] = shot()
        print("FILM \(name) \(times)")
        let columns = 8
        let size = CGSize(width: 398 * columns, height: 472 * 3)
        let sheet = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.gray.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, shot) in shots.enumerated() {
                shot.draw(at: CGPoint(x: 398 * (index % columns), y: 472 * (index / columns)))
            }
        }
        try sheet.pngData()?.write(to: GoldenStore.url(for: "film-\(name)"))
        window.isHidden = true
        window.rootViewController = nil
    }

    private func filmSnapshot(
        _ seats: [(section: String, row: String, number: String, note: Bool)],
        revision: Int
    ) -> JSONValue {
        guard case .object(var snapshot) = goldenSnapshot(seatCount: seats.count),
              case .object(var selection)? = snapshot["selection"],
              case .object(var cart)? = snapshot["cart"],
              case .array(let picked)? = selection["seats"],
              case .array(let items)? = cart["items"] else { return .null }
        func placed(_ value: JSONValue, _ index: Int, line: Bool) -> JSONValue {
            guard case .object(var one) = value else { return value }
            let seat = seats[index]
            let label = "\(seat.section) \(seat.row)-\(seat.number)"
            one["label"] = .string(label)
            one["sectionLabel"] = .string(seat.section)
            one["rowLabel"] = .string(seat.row)
            one["seatNumber"] = .string(seat.number)
            one["objectId"] = .string("object-" + label)
            if line {
                one["lineKey"] = .string("line-" + label)
                one["seatId"] = .string("id-" + label)
            } else {
                one["id"] = .string("id-" + label)
                if seat.note, seat.number == "13" {
                    one["commercial"] = ["restrictedView": true, "note": "A handrail crosses the view."]
                }
            }
            return .object(one)
        }
        selection["seats"] = .array(picked.enumerated().map { placed($1, $0, line: false) })
        cart["items"] = .array(items.enumerated().map { placed($1, $0, line: true) })
        snapshot["selection"] = .object(selection)
        snapshot["cart"] = .object(cart)
        snapshot["revision"] = .int(revision)
        return .object(snapshot)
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

    // MARK: - Harness

    struct Fixture {
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        let style: SeatLayerPickerStyleEnvironment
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
        seatCount: Int = 2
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
                "capabilities": .array([
                    "native-chrome-contract-v1",
                    "access-needs-v1",
                    "colorblind-safe",
                    "viewport-insets-v1",
                ].map(JSONValue.string)),
                "commands": .array([
                    "picker.setAccessibilityFilter",
                    "picker.setLimitedViewFilter",
                    "picker.setColorblindSafe",
                    "picker.setViewportInsets",
                    "picker.zoomIn",
                    "picker.zoomOut",
                    "picker.zoomToFit",
                    "picker.bestAvailable",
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
