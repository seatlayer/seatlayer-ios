import SwiftUI
import XCTest
@testable import SeatLayer

/// The ready-made picker as one screen, on a phone and on a tablet: where its
/// parts stand to one another, which the pictures of single parts can not show.
///
/// The map is a drawing of its own here, in place of the page, so a picture
/// needs no network and is the same every time.
@available(iOS 16.0, *)
@MainActor
final class PickerScreenGoldenTests: XCTestCase {
    func testThePhonesSeatCardStandsAtTheFootOfTheMap() throws {
        try render(named: "screen-seat-card", picker(selected: [.arena]))
    }

    /// Ticket types carry their own prices, and each note has a row.
    func testThePhonesSeatCardWithTicketTypesAndNotes() throws {
        try render(named: "screen-seat-card-types", picker(selected: [.typed]))
    }

    /// A long section name wraps and keeps the row and the seat together.
    func testThePhonesSeatCardWithALongName() throws {
        try render(named: "screen-seat-card-long", picker(selected: [.long]))
    }

    /// At a large text size the middle button keeps its glyph alone, and no
    /// word is cut.
    func testThePhonesSeatCardInLargeText() throws {
        try render(
            named: "screen-seat-card-large-text",
            picker(selected: [.long]).environment(\.dynamicTypeSize, .accessibility3)
        )
    }

    /// The ticket types take the lines they need, and the card keeps its seat in
    /// view.
    func testThePhonesSeatCardWithTicketTypesInLargeText() throws {
        try render(
            named: "screen-seat-card-types-large-text",
            picker(selected: [.typed]).environment(\.dynamicTypeSize, .accessibility1)
        )
    }

    func testThePhonesSeatCardRightToLeft() throws {
        try render(
            named: "screen-seat-card-rtl",
            picker(selected: [.typed], locale: "ar")
                .environment(\.layoutDirection, .rightToLeft)
        )
    }

    /// Everything a card can say: the view, the notes, the ticket types and the
    /// seats beside it.
    func testThePhonesSeatCardWithTheView() async throws {
        try await renderCard(
            named: "screen-seat-card-view", everything: false, seat: CGPoint(x: 180, y: 170)
        )
        try await renderCard(
            named: "screen-seat-card-everything", everything: true, seat: CGPoint(x: 180, y: 60)
        )
    }

    /// The view gives way first, and then the words scroll. The buttons stay.
    func testTheSeatCardOnASmallPhoneAndOnItsSide() async throws {
        try await renderCard(
            named: "screen-seat-card-small",
            everything: true,
            seat: CGPoint(x: 140, y: 60),
            size: CGSize(width: 320, height: 568)
        )
        try await renderCard(
            named: "screen-seat-card-sideways",
            everything: true,
            seat: CGPoint(x: 420, y: 20),
            size: CGSize(width: 844, height: 390)
        )
    }

    /// A seat with a chosen ticket type, a table and a standing area, each in
    /// two lines.
    func testThePhonesOpenCart() throws {
        try render(
            named: "screen-cart",
            picker(selected: [.typed, .table, .standing], confirmed: true, cartOpen: true)
        )
    }

    /// One small button in the corner says which level the map shows.
    func testThePhonesLevelButton() throws {
        try render(named: "screen-levels", picker(selected: []))
    }

    /// The list opens over the button, away from the cart.
    func testTheListOfLevels() throws {
        let fixture = makeFixture(selected: [], confirmed: true, view: "map")
        let view = ZStack {
            DrawnMap()
            SeatLayerPickerMapControls()
            SeatLayerPickerLevelLayer(bottomLift: 0, asking: false, open: true)
        }
        .environmentObject(fixture.controller)
        .environmentObject(fixture.presentation)
        .environment(\.seatLayerPickerStyle, fixture.style)
        try render(named: "level-list", view)
    }

    /// Everything around the scene keeps the picker's own look, and the scene's
    /// controls at its foot make room for the card.
    func testThePhonesSeatCardOverTheScene() async throws {
        try render(named: "screen-3d-card", picker(selected: [.arena], view: "venue3d"))
        try await renderCardInTheScene(named: "screen-3d-card-view")
    }

    /// The card stands beside its seat, and the panel stays as it is.
    func testTheTabletsSeatCardStandsBesideItsSeat() throws {
        try render(
            named: "tablet-seat-card", tablet(selected: [.arena]), size: GoldenCanvas.tablet
        )
    }

    /// The same card there, with the view and the seats beside it.
    func testTheTabletsSeatCardWithTheView() async throws {
        try await renderCard(
            named: "tablet-seat-card-view",
            everything: false,
            seat: CGPoint(x: 380, y: 130),
            size: GoldenCanvas.tablet,
            wide: true
        )
    }

    /// With an empty cart too the panel names the prices, offers the best seats
    /// and keeps its foot.
    func testTheTabletsPanelBeforeAnyTicket() throws {
        try render(
            named: "tablet-panel", tablet(selected: [], confirmed: true), size: GoldenCanvas.tablet
        )
    }

    func testTheTabletsCartStandsInItsPanel() throws {
        try render(named: "tablet-cart", cartOnATablet(), size: GoldenCanvas.tablet)
    }

    /// The panel scrolls as one list over its foot, so every ticket can be
    /// reached.
    func testTheTabletsPanelInLargeText() throws {
        try render(
            named: "tablet-cart-large-text",
            cartOnATablet().environment(\.dynamicTypeSize, .accessibility1),
            size: GoldenCanvas.tablet
        )
    }

    func testTheTabletsPanelRightToLeft() throws {
        try render(
            named: "tablet-cart-rtl",
            cartOnATablet(locale: "ar").environment(\.layoutDirection, .rightToLeft),
            size: GoldenCanvas.tablet
        )
    }

    /// The panel has its own shape before the event is read.
    func testTheTabletsPanelWhileTheEventLoads() throws {
        for scheme in [ColorScheme.light, .dark] {
            let style = SeatLayerPickerStyleEnvironment()
            let palette = resolveSeatLayerPickerPalette(
                style: style, colorScheme: scheme, snapshot: nil
            )
            try assertGolden(
                name: "panel-loading",
                colorScheme: scheme,
                SeatLayerPickerWidePanelLoading(palette: palette)
                    .background(palette.surface)
                    .environment(\.seatLayerPickerStyle, style),
                allowedDifferingFraction: GoldenCanvas.smallChromeDifferingFraction,
                size: CGSize(width: SeatLayerPickerSizeTokens.widePanelWidth, height: 480)
            )
        }
    }

    func testTheTabletsSeatCardOverTheScene() throws {
        try render(
            named: "tablet-3d-card",
            tablet(selected: [.arena], view: "venue3d"),
            size: GoldenCanvas.tablet
        )
    }

    // MARK: - Harness

    private enum Ticket { case arena, long, typed, table, standing }

    private struct Fixture {
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        let style: SeatLayerPickerStyleEnvironment
    }

    private func render<Content: View>(
        named name: String,
        _ view: Content,
        size: CGSize = GoldenCanvas.size
    ) throws {
        let still = view.transaction { $0.disablesAnimations = true }
        for scheme in [ColorScheme.light, .dark] {
            try assertGolden(name: name, colorScheme: scheme, still, size: size, settle: 0.6)
        }
    }

    /// The seat card with a photograph and the seats beside it, and with
    /// `everything` its notes and its ticket types too. The page has moved its
    /// map so that `seat` is clear of the card.
    private func renderCard(
        named name: String,
        everything: Bool,
        seat: CGPoint,
        size: CGSize = GoldenCanvas.size,
        wide: Bool = false
    ) async throws {
        var event = SeatCardEvent(seat: SeatCardEvent.photograph, most: 4)
        event.point = seat
        if everything {
            event.seat.merge(SeatCardEvent.notes) { $1 }
            event.seat["tiers"] = SeatCardEvent.types
        }
        let stage = SeatCardStage(event, photograph: SeatCardStage.photograph())
        stage.map = AnyView(DrawnMap(seat: seat))
        await stage.warm()
        await stage.controller.setSelectionFocus("s3", count: everything ? 1 : 3)
        try render(named: name, stage.view(.picker(wide ? .wide : .phone)), size: size)
    }

    /// The card of a seat in the scene, with the view the page has drawn from
    /// it.
    private func renderCardInTheScene(named name: String) async throws {
        var event = SeatCardEvent(seat: SeatCardEvent.passport, most: 4)
        event.view = "venue3d"
        let stage = SeatCardStage(event, still: SeatCardStage.photograph())
        stage.map = AnyView(DrawnMap(scene: true))
        await stage.warm()
        await stage.controller.setSelectionFocus("s3", count: 1)
        try render(named: name, stage.view(.picker(.phone)))
    }

    /// A page that also finds the best seats and shows one price alone, which
    /// the side panel offers.
    private func tablet(
        selected: [Ticket],
        confirmed: Bool = false,
        view: String = "map",
        locale: String = "en"
    ) -> SeatLayerPicker {
        picker(
            selected: selected,
            confirmed: confirmed,
            view: view,
            locale: locale,
            commands: ["picker.bestAvailable", "picker.setCategoryFilter"]
        )
    }

    private func cartOnATablet(locale: String = "en") -> SeatLayerPicker {
        tablet(selected: [.typed, .table, .standing], confirmed: true, locale: locale)
    }

    private func picker(
        selected: [Ticket],
        confirmed: Bool = false,
        cartOpen: Bool = false,
        view: String = "map",
        locale: String = "en",
        commands: [String] = []
    ) -> SeatLayerPicker {
        let fixture = makeFixture(
            selected: selected, confirmed: confirmed, view: view, commands: commands
        )
        if cartOpen { fixture.presentation.sheetDetent = .open }
        return SeatLayerPicker(
            configuration: SeatLayerConfiguration(event: "golden-event"),
            controller: fixture.controller,
            presentation: fixture.presentation,
            options: fixture.style.options,
            strings: SeatLayerPickerStrings(localeIdentifier: locale),
            builders: SeatLayerPickerBuilders(map: { context in
                AnyView(DrawnMap(scene: context.snapshot?.map.isVenue3D == true))
            }),
            onCheckout: { _ in },
            onClose: {}
        )
    }

    private func makeFixture(
        selected: [Ticket],
        confirmed: Bool,
        view: String,
        commands: [String] = []
    ) -> Fixture {
        var options = SeatLayerPickerOptions()
        options.confirmSelection = !confirmed
        options.haptics = false

        let offered: [String] = commands + [
            "picker.setAccessibilityFilter",
            "picker.setBuyerView",
            "picker.setFloor",
            "picker.openSeatView",
            "picker.overview",
            "picker.zoomIn",
            "picker.zoomOut",
            "picker.zoomToFit",
        ]
        let controller = SeatLayerPickerController(
            transport: ScreenInertTransport(),
            bundleInfo: BundleInfo([
                "bundle": "golden",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array([
                    "native-chrome-contract-v1",
                    "access-needs-v1",
                    "floor-stack-v1",
                    "seat-view-v1",
                    "venue-3d-v1",
                    seatLayerScreenPointCapability,
                ].map(JSONValue.string)),
                "commands": .array(offered.map(JSONValue.string)),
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
        // The picker holds the map back until the page has framed it.
        controller.mapFramed = true
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: options
        )
        controller.accept(snapshot: snapshot(selected: selected, view: view))
        var style = SeatLayerPickerStyleEnvironment()
        style.options = options
        return Fixture(controller: controller, presentation: presentation, style: style)
    }

    private func fields(_ ticket: Ticket) -> [String: JSONValue] {
        switch ticket {
        case .arena:
            return [
                "id": "seat-1", "seatId": "seat-1", "label": "B-6",
                "objectId": "row-b", "objectType": "seat",
                "sectionLabel": "Arena B", "rowLabel": "C", "seatNumber": "6",
                "categoryKey": "arena", "currency": "EUR",
                "price": 120, "unitPrice": 120, "quantity": 1,
                "screenPoint": ["x": .double(DrawnMap.seat.x), "y": .double(DrawnMap.seat.y)],
            ]
        case .long:
            return fields(.arena).merging([
                "sectionLabel": "Orchestra Terrace Left, Lower Balcony",
                "rowLabel": "AA",
                "seatNumber": "118",
            ]) { $1 }
        case .typed:
            return [
                "id": "seat-2", "seatId": "seat-2", "label": "D-6",
                "objectId": "row-d", "objectType": "seat",
                "sectionLabel": "Stalls D", "rowLabel": "D", "seatNumber": "6",
                "categoryKey": "stalls", "currency": "EUR",
                "price": 75, "unitPrice": 75, "quantity": 1,
                "tierId": "adult", "tierName": "Adult",
                "tiers": types,
                "accessibility": .array(["step-free"]),
                "commercial": [
                    "restrictedView": true,
                    "note": "A handrail crosses the lower third of the view.",
                ],
                "screenPoint": ["x": .double(DrawnMap.seat.x), "y": .double(DrawnMap.seat.y)],
            ]
        case .table:
            return [
                "id": "table-2", "seatId": "table-2", "label": "T2",
                "objectId": "table-2", "objectType": "table", "bookingMode": "whole",
                "capacity": 4, "sectionLabel": "Terrace", "rowLabel": "T2",
                "categoryKey": "golden", "currency": "EUR",
                "price": 720, "unitPrice": 180, "quantity": 4,
            ]
        case .standing:
            return [
                "id": "floor", "seatId": "floor", "label": "Arena floor",
                "displayLabel": "Arena floor",
                "objectId": "floor", "objectType": "ga",
                "sectionLabel": "Arena floor",
                "categoryKey": "arena", "currency": "EUR",
                "price": 55, "unitPrice": 55, "quantity": 2,
            ]
        }
    }

    private let types: JSONValue = .array([
        ["id": "adult", "name": "Adult", "price": 75],
        ["id": "child", "name": "Child under 14", "price": 40],
        ["id": "senior", "name": "Senior", "price": 60],
    ])

    private var categories: [JSONValue] {
        [
            category("golden", "Golden Circle", color: "#B8860B", price: 180),
            category("arena", "Arena", color: "#F43F5E", price: 120),
            category("stalls", "Stalls", color: "#2F9E44", price: 75, tiers: types),
            category("circle", "Grand Circle", color: "#5C7CFA", price: 45),
        ]
    }

    private func category(
        _ key: String,
        _ label: String,
        color: String,
        price: Int,
        tiers: JSONValue? = nil
    ) -> JSONValue {
        var fields: [String: JSONValue] = [
            "key": .string(key),
            "label": .string(label),
            "color": .string(color),
            "price": .int(price),
            "available": 90,
        ]
        if let tiers { fields["tiers"] = tiers }
        return .object(fields)
    }

    private func snapshot(selected: [Ticket], view: String) -> JSONValue {
        let tickets = selected.map(fields)
        let quantity = tickets.reduce(0) { $0 + Int($1["quantity"]?.doubleValue ?? 0) }
        let total = tickets.reduce(0.0) {
            $0 + ($1["unitPrice"]?.doubleValue ?? 0) * ($1["quantity"]?.doubleValue ?? 0)
        }
        let scene = view == "venue3d"
        var map: [String: JSONValue] = [
            "rung": .string(selected.isEmpty ? "zones" : "seats"),
            "buyerView": .string(view),
            "atVenueFit": true,
            "canZoomIn": true,
            "canZoomOut": true,
            "colorblindSafe": false,
            "accessNeeds": .array([["key": "step-free", "count": 12]]),
            "accessibilityFilter": .array([]),
            "floorMode": "all",
            "activeFloorId": "stalls",
            "floors": .array([
                ["id": "circle", "name": "Grand Circle"],
                ["id": "stalls", "name": "Stalls"],
            ]),
        ]
        if scene { map["view3dTargetSeatId"] = "seat-1" }
        return [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "screen-session",
            "revision": 1,
            "event": [
                "key": "golden-event",
                "name": "Night at the Grand",
                "venue": "Grand Theatre",
                "startsAtLabel": "Fri 1 Jan, 19:30",
                "currency": "EUR",
                "mode": "live",
            ],
            "features": [
                "accessibilityFilter": true,
                "seatView": true,
                "venue3d": true,
            ],
            "map": .object(map),
            "catalog": ["categories": .array(categories)],
            "selection": ["seats": .array(tickets.map(JSONValue.object)), "maxSelection": 10],
            "cart": [
                "currency": "EUR",
                "quantity": .int(quantity),
                "total": .double(total),
                "items": .array(tickets.map(JSONValue.object)),
            ],
            "hold": ["active": false],
        ]
    }
}

/// A block of seats in place of the page's map, and a hall in place of its 3D
/// venue. The seat the card asks about stands at `seat`.
private struct DrawnMap: View {
    static let seat = CGPoint(x: 180, y: 330)

    @Environment(\.colorScheme) private var colorScheme
    /// Where the page draws the pressed seat.
    var seat = DrawnMap.seat
    var scene = false

    var body: some View {
        Canvas { context, size in
            if scene {
                drawScene(context, size: size)
            } else {
                drawPlan(context, size: size)
            }
        }
        // The page lays its map out from the left, whichever way it is read.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func drawPlan(_ context: GraphicsContext, size: CGSize) {
        let ground = colorScheme == .dark
            ? Color(red: 0.06, green: 0.08, blue: 0.13)
            : Color(red: 0.91, green: 0.93, blue: 0.96)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ground))
        let step: CGFloat = 40
        let colors: [Color] = [
            Color(red: 0.96, green: 0.25, blue: 0.37),
            Color(red: 0.18, green: 0.62, blue: 0.27),
            Color(red: 0.36, green: 0.49, blue: 0.98),
        ]
        var y = seat.y.truncatingRemainder(dividingBy: step)
        var row = 0
        while y < size.height {
            var x = seat.x.truncatingRemainder(dividingBy: step)
            while x < size.width {
                let box = CGRect(x: x - 11, y: y - 11, width: 22, height: 22)
                let chosen = abs(x - seat.x) < 1 && abs(y - seat.y) < 1
                context.fill(
                    Path(roundedRect: box, cornerRadius: 6),
                    with: .color(chosen
                        ? Color(red: 0.36, green: 0.30, blue: 0.55)
                        : colors[(row / 5) % colors.count].opacity(0.55))
                )
                x += step
            }
            y += step
            row += 1
        }
    }

    private func drawScene(_ context: GraphicsContext, size: CGSize) {
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.96, green: 0.93, blue: 0.86),
                    Color(red: 0.78, green: 0.68, blue: 0.55),
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )
        let stage = CGRect(
            x: size.width * 0.25, y: size.height * 0.3,
            width: size.width * 0.5, height: size.height * 0.16
        )
        context.fill(Path(stage), with: .color(Color(red: 0.12, green: 0.11, blue: 0.13)))
        for row in 0..<4 {
            let y = size.height * (0.52 + 0.09 * CGFloat(row))
            for seat in 0..<9 {
                let width = size.width / 11
                let box = CGRect(
                    x: size.width * 0.05 + CGFloat(seat) * width * 1.12, y: y,
                    width: width, height: size.height * 0.06
                )
                context.fill(
                    Path(roundedRect: box, cornerRadius: 8),
                    with: .color(Color(red: 0.62, green: 0.18, blue: 0.24))
                )
            }
        }
    }
}

/// These pictures never change a seat; every command resolves to an empty
/// object so a stray call cannot hang a render.
private actor ScreenInertTransport: SeatLayerPickerCommandTransport {
    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        .object([:])
    }
}
