import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// The view from the seat at the top of its card, over the map and over the 3D
/// venue, as it is laid out: read from a window, with a red picture in the place
/// of the page's or the venue's.
@available(iOS 16.0, *)
@MainActor
final class SeatCardViewOn3DTests: XCTestCase {
    private var stage: SeatCardStage?
    private let red = SeatCardStage.picture()
    private let onMap: JSONValue = ["seatView": true, "venue3d": true, "seatStillOnMap": true]

    override func tearDown() {
        stage?.close()
        stage = nil
        super.tearDown()
    }

    private func open(
        _ event: SeatCardEvent,
        still: Data? = nil,
        photograph: Data? = nil,
        capabilities: [String] = [],
        options: (inout SeatLayerPickerOptions) -> Void = { _ in }
    ) -> SeatCardStage {
        stage?.close()
        let stage = SeatCardStage(
            event, still: still, photograph: photograph, capabilities: capabilities, options: options
        )
        self.stage = stage
        return stage
    }

    private func scene(_ seat: [String: JSONValue] = [:]) -> SeatCardEvent {
        SeatCardEvent(seat: seat, view: "venue3d")
    }

    private func stills(_ stage: SeatCardStage) async -> Int {
        await stage.page.payloads(of: "picker.seatStill").count
    }

    // MARK: - Edge to edge

    func testThePictureTakesTheCardsWholeWidth() async throws {
        for event in [scene(), SeatCardEvent(features: onMap)] {
            let stage = open(event, still: red)
            let window = try await stage.show()
            let picture = try XCTUnwrap(try SeatCardStage.redFrame(window), event.view)
            XCTAssertEqual(
                Double(picture.width), SeatLayerPickerSizeTokens.confirmCardMaxWidth, accuracy: 3
            )
            XCTAssertEqual(
                Double(picture.height), SeatLayerPickerSizeTokens.confirmPhotoHeight, accuracy: 3
            )
            let asked = await stills(stage)
            XCTAssertEqual(asked, 1, event.view)
        }
    }

    /// The card is as tall as it will be before its picture is there: nothing
    /// jumps under the buyer's thumb.
    func testTheViewHasItsPlaceBeforeItsPicture() async throws {
        let waiting = open(scene(SeatCardEvent.photograph), photograph: nil)
        waiting.presentation.seatViewPicture.miss(
            .photograph(reference: "/pub/events/golden-event/assets/seat.png")
        )
        try await waiting.show()
        XCTAssertNil(waiting.element("seatlayer-confirmation-view"))
        let bare = try XCTUnwrap(waiting.element("seatlayer-confirmation-answer")).frame.minY

        let stage = open(scene(), still: red)
        try await stage.show()
        let with = try XCTUnwrap(stage.element("seatlayer-confirmation-answer")).frame.minY
        let view = try XCTUnwrap(stage.element("seatlayer-confirmation-view")).frame
        XCTAssertEqual(Double(view.height), SeatLayerPickerSizeTokens.confirmPhotoHeight, accuracy: 1)
        XCTAssertGreaterThan(with, bare)
    }

    // MARK: - Short of room

    /// The view is drawn lower, and leaves before a word of the card does. The
    /// way to look then stands beside the answer.
    func testTheViewGivesWayWhereTheCardIsShortOfRoom() async throws {
        let stage = open(scene(), still: red)
        try await stage.show()
        let whole = try XCTUnwrap(stage.element("seatlayer-confirmation")).frame.height
        let least = SeatLayerPickerSizeTokens.confirmViewMinHeight
        let given = whole - SeatLayerPickerSizeTokens.confirmPhotoHeight

        let low = open(scene(), still: red)
        let window = try await low.show(.alone(maxHeight: given + least + 10))
        let picture = try XCTUnwrap(try SeatCardStage.redFrame(window))
        XCTAssertEqual(Double(picture.height), least + 10, accuracy: 3)

        let none = open(scene(), still: red)
        let bare = try await none.show(.alone(maxHeight: given + least - 20))
        XCTAssertNil(try SeatCardStage.redFrame(bare))
        XCTAssertNil(none.element("seatlayer-confirmation-view"))
        let look = try XCTUnwrap(none.element("seatlayer-confirmation-look")).frame
        let answer = try XCTUnwrap(none.element("seatlayer-confirmation-answer")).frame
        XCTAssertEqual(look.midY, answer.midY, accuracy: 1)
        XCTAssertNotNil(none.element("seatlayer-confirmation-name"))
    }

    /// Ticket types take their rows from the room, not from the view.
    func testTicketTypesStandUnderAWholeView() async throws {
        let stage = open(scene(["tiers": SeatCardEvent.types]), still: red)
        let window = try await stage.show()
        let picture = try XCTUnwrap(try SeatCardStage.redFrame(window))
        XCTAssertEqual(Double(picture.height), SeatLayerPickerSizeTokens.confirmPhotoHeight, accuracy: 3)
        XCTAssertNotNil(stage.element("seatlayer-tier-child"))
    }

    // MARK: - No picture

    /// The buyer who looks from the seat has the view itself. Back over the
    /// venue the picture is there again, and the page is not asked again.
    func testThePictureLeavesAtTheSeatAndComesBack() async throws {
        let stage = open(scene(), still: red)
        let window = try await stage.show()
        var seated = scene()
        seated.target = "s3"
        stage.controller.accept(snapshot: seated.snapshot(revision: 2, seats: [3]))
        try await stage.settle()
        XCTAssertNil(try SeatCardStage.redFrame(window))
        stage.controller.accept(snapshot: scene().snapshot(revision: 3, seats: [3]))
        try await stage.settle()
        XCTAssertNotNil(try SeatCardStage.redFrame(window))
        let asked = await stills(stage)
        XCTAssertEqual(asked, 1)
    }

    /// The scene brings a seat out over its card, and the view from the seat
    /// looks over it too. So it is told of the card at both turns.
    func testTheSceneIsToldOfTheCardAtALookFromTheSeatAndAfterIt() async throws {
        let stage = open(scene(), capabilities: ["seat-over-card-3d-v1"])
        func told() async -> [JSONValue] {
            await stage.page.payloads(of: "picker.frameSeat").filter { $0["covered"] != nil }
        }
        try await stage.show(.layer)
        let first = await told()
        XCTAssertEqual(first.last?["seatId"]?.stringValue, "s3")
        var seated = scene()
        seated.target = "s3"
        stage.controller.accept(snapshot: seated.snapshot(revision: 2, seats: [3]))
        try await stage.settle()
        let looking = await told()
        XCTAssertGreaterThan(looking.count, first.count)
        XCTAssertEqual(looking.last?["seatId"]?.stringValue, "s3")
        stage.controller.accept(snapshot: scene().snapshot(revision: 3, seats: [3]))
        try await stage.settle()
        let back = await told()
        XCTAssertGreaterThan(back.count, looking.count)
        XCTAssertEqual(back.last?["seatId"]?.stringValue, "s3")
    }

    /// No picture, no frame: the card is the one an earlier page has.
    func testAViewThatCanNotBeDrawnLeavesTheCardAsItWas() async throws {
        let earlier = open(scene())
        let was = try SeatCardStage.pixels(try await earlier.show())
        let stage = open(scene(), capabilities: ["seat-still-3d-v1", "seat-still-map-v1"])
        let now = try SeatCardStage.pixels(try await stage.show())
        let asked = await stills(stage)
        XCTAssertEqual(asked, 1)
        XCTAssertEqual(was.count, now.count)
        let differing = zip(was, now).filter { abs(Int($0) - Int($1)) > GoldenCanvas.channelTolerance }
        XCTAssertLessThan(Double(differing.count) / Double(max(1, was.count)), 0.002)
    }

    func testAnAppCanLeaveTheViewOutAndKeepsTheWayToLook() async throws {
        let stage = open(scene(), still: red) { $0.seatCard.showView = false }
        let window = try await stage.show()
        XCTAssertNil(try SeatCardStage.redFrame(window))
        XCTAssertEqual(stage.element("seatlayer-confirmation-look")?.label, "Look around")
        let asked = await stills(stage)
        XCTAssertEqual(asked, 0)
    }

    // MARK: - Where a press goes

    func testAPressOnTheDrawnViewGoesToTheSeat() async throws {
        let stage = open(SeatCardEvent(features: onMap), still: red)
        try await stage.show()
        try await stage.press("seatlayer-confirmation-view")
        let flown = await stage.page.payloads(of: "picker.setBuyerView")
        XCTAssertEqual(flown.count, 1)
        XCTAssertEqual(flown.first?["flyToSeatId"]?.stringValue, "s3")
        XCTAssertEqual(stage.actions, [.venue3D])
    }

    /// The photograph opens itself, and the button on it goes into the hall.
    func testAPhotographOpensAndTheButtonOnItLooksAround() async throws {
        let stage = open(SeatCardEvent(seat: SeatCardEvent.photograph), photograph: red)
        await stage.warm()
        let window = try await stage.show()
        XCTAssertNotNil(try SeatCardStage.redFrame(window))
        let view = try XCTUnwrap(stage.element("seatlayer-confirmation-view")).frame
        let look = try XCTUnwrap(stage.element("seatlayer-confirmation-look")).frame
        XCTAssertTrue(view.insetBy(dx: -1, dy: -1).contains(look), "it stands on the view")

        try await stage.press("seatlayer-confirmation-view")
        let opened = await stage.page.payloads(of: "picker.openSeatView")
        XCTAssertEqual(opened.count, 1)
        try await stage.press("seatlayer-confirmation-look")
        let flown = await stage.page.payloads(of: "picker.setBuyerView")
        XCTAssertEqual(flown.count, 1)
        XCTAssertEqual(stage.actions, [.seatView, .venue3D])
    }

    /// On a phone's map the view is offered only where the venue has a
    /// photograph of it.
    func testWithoutTheHallThePhoneOffersOnlyAPhotograph() async throws {
        let bare = open(SeatCardEvent()) { $0.enable3D = false }
        try await bare.show()
        XCTAssertNil(bare.element("seatlayer-confirmation-look"))

        let stage = open(
            SeatCardEvent(seat: SeatCardEvent.photograph), photograph: red
        ) { $0.enable3D = false }
        await stage.warm()
        try await stage.show()
        XCTAssertEqual(stage.element("seatlayer-confirmation-look")?.label, "View from this seat")
    }

    // MARK: - The venue's own photographs

    /// The ready-made picker asks for the photographs of its own event, and
    /// leaves a transport the app bound above it in place.
    func testTheReadyMadePickerBindsThePhotographsOfItsEvent() async throws {
        let configuration = SeatLayerConfiguration(event: "ev_demo")
        let own = SeatLayerBuyerAssetLoader(eventKey: "ev_demo", apiBase: "https://photos.example.test")
        for bound in [nil, own] {
            var found: SeatLayerBuyerAssetLoader?
            let picker = SeatLayerPicker(
                configuration: configuration,
                builders: SeatLayerPickerBuilders(
                    map: { _ in AnyView(LoaderProbe { found = $0 }) }
                ),
                onCheckout: { _ in }
            )
            let window = show(
                bound.map { AnyView(picker.environment(\.seatLayerBuyerAssetLoader, $0)) }
                    ?? AnyView(picker)
            )
            try await settle()
            XCTAssertEqual(found?.eventKey, "ev_demo")
            if let bound { XCTAssertTrue(found === bound) }
            window.isHidden = true
        }
    }

    private func show(_ root: some View) -> UIWindow {
        let hosting = UIHostingController(rootView: root)
        hosting.view.frame = CGRect(origin: .zero, size: GoldenCanvas.size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: GoldenCanvas.size))
        window.windowScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first
        window.rootViewController = hosting
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    private func settle() async throws {
        for _ in 0..<6 {
            try await Task.sleep(nanoseconds: 50_000_000)
            turnRunLoop()
        }
    }

    /// One short run-loop turn, so SwiftUI lays out what the last change
    /// asked for. Not callable from an async context under Swift 6.
    private func turnRunLoop() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
}

/// Reads the transport a part of the picker finds around it.
private struct LoaderProbe: View {
    @Environment(\.seatLayerBuyerAssetLoader) private var loader
    let found: (SeatLayerBuyerAssetLoader) -> Void

    var body: some View {
        Color.clear.onAppear { found(loader) }
    }
}
