import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// The seat card as a buyer uses it: what a screen reader finds on it, what a
/// press on each of its buttons does, and what it leaves alone.
@available(iOS 16.0, *)
@MainActor
final class SeatCardPressTests: XCTestCase {
    private var stage: SeatCardStage?

    override func tearDown() {
        stage?.close()
        stage = nil
        super.tearDown()
    }

    private func open(
        _ event: SeatCardEvent = SeatCardEvent(),
        still: Data? = nil,
        photograph: Data? = nil,
        locale: String = "en",
        asks: Bool = true,
        options: (inout SeatLayerPickerOptions) -> Void = { _ in }
    ) -> SeatCardStage {
        stage?.close()
        let stage = SeatCardStage(
            event, still: still, photograph: photograph, locale: locale, asks: asks, options: options
        )
        self.stage = stage
        return stage
    }

    private func name(_ stage: SeatCardStage) -> String? {
        stage.element("seatlayer-confirmation-name")?.label
    }

    private func answer(_ stage: SeatCardStage) -> String? {
        stage.element("seatlayer-confirmation-answer")?.label
    }

    /// What the press sweep and the card's way out take, and a little more.
    private func untilTheCardHasGone(_ stage: SeatCardStage) async throws {
        try await stage.settle(turns: 24)
    }

    // MARK: - A dialog

    func testTheCardIsOneDialogNamedByOneSentence() async throws {
        let stage = open()
        try await stage.show(.layer)
        let card = try XCTUnwrap(stage.element("seatlayer-confirmation"))
        XCTAssertEqual(card.label, "Row D, seat 3, Stalls D · Standard, €60")
        XCTAssertEqual(name(stage), "Row D, seat 3, Stalls D · Standard, €60")
        XCTAssertEqual(answer(stage), "Add seat")
        XCTAssertEqual(stage.element("seatlayer-confirmation-close")?.label, "Cancel")
        // Both answers can be given without looking for their buttons.
        let actions = stage.elements.flatMap(\.actions)
        XCTAssertTrue(actions.contains("Add seat"), "\(actions)")
        XCTAssertTrue(actions.contains("Cancel"), "\(actions)")
    }

    func testEverythingThatIsPressedIsAsLargeAsAFinger() async throws {
        var event = SeatCardEvent(most: 4)
        event.seat = SeatCardEvent.photograph.merging(["tiers": SeatCardEvent.types]) { $1 }
        let stage = open(event, photograph: SeatCardStage.picture())
        await stage.warm()
        try await stage.show(.layer)
        let buttons = stage.elements.filter { $0.traits.contains(.button) }
        let names = buttons.map(\.label)
        for expected in ["Cancel", "Add seat", "Fewer seats", "More seats", "View from this seat"] {
            XCTAssertTrue(names.contains(expected), "\(expected) is not among \(names)")
        }
        for button in buttons {
            XCTAssertGreaterThanOrEqual(button.frame.width, 43.5, button.label)
            XCTAssertGreaterThanOrEqual(button.frame.height, 43.5, button.label)
            XCTAssertFalse(button.label.isEmpty)
        }
    }

    // MARK: - Seats together

    func testMoreSeatsAreAskedForAndOneAnswerAddsThem() async throws {
        let stage = open(SeatCardEvent(most: 4))
        try await stage.show(.layer)
        XCTAssertEqual(stage.element("seatlayer-confirmation-count")?.label, "1")
        XCTAssertEqual(stage.element("seatlayer-confirmation-fewer")?.isEnabled, false)

        try await stage.press("seatlayer-confirmation-more")
        try await stage.press("seatlayer-confirmation-more")
        XCTAssertEqual(stage.element("seatlayer-confirmation-count")?.label, "3")
        XCTAssertEqual(name(stage), "Row D, seats 3 to 5, Stalls D · Standard, €180, €60 each")
        XCTAssertEqual(answer(stage), "Add 3 seats")
        // Still one question: nothing is in the cart.
        XCTAssertEqual(stage.presentation.confirmedTicketCount, 0)
        let asked = await stage.page.payloads(of: "picker.setSelectionFocus")
        XCTAssertEqual(asked, [
            ["seatId": "s3", "count": 1], ["seatId": "s3", "count": 2], ["seatId": "s3", "count": 3],
        ])

        try await stage.press("seatlayer-confirmation-fewer")
        XCTAssertEqual(answer(stage), "Add 2 seats")

        try await stage.press("seatlayer-confirmation-answer")
        try await untilTheCardHasGone(stage)
        XCTAssertNil(stage.element("seatlayer-confirmation-answer"))
        XCTAssertEqual(stage.presentation.confirmedTicketCount, 2)
        XCTAssertEqual(stage.actions, [.confirm, .confirm])
        let given = await stage.page.payloads(of: "picker.deselectObjects")
        XCTAssertEqual(given, [])
        // The page is told that the question is over.
        let last = await stage.page.payloads(of: "picker.setSelectionFocus").last
        XCTAssertEqual(last, ["seatId": .null])
    }

    func testTheRowIsThereOnlyWhereItHasSomethingToOffer() async throws {
        for (event, change) in [
            (SeatCardEvent(most: 1), { _ in }),
            (SeatCardEvent(), { _ in }),
            (SeatCardEvent(most: 4), { $0.seatCard.showSeatsTogether = false }),
        ] as [(SeatCardEvent, (inout SeatLayerPickerOptions) -> Void)] {
            let stage = open(event, options: change)
            try await stage.show(.layer)
            XCTAssertEqual(answer(stage), "Add seat")
            XCTAssertNil(stage.element("seatlayer-confirmation-more"))
        }
        let asked = await stage?.page.payloads(of: "picker.setSelectionFocus")
        XCTAssertEqual(asked, [["seatId": "s3"]], "an app that leaves it out asks for no number")
    }

    // MARK: - The ways out

    func testClosingGivesThePressedSeatBack() async throws {
        let stage = open(SeatCardEvent(most: 4))
        try await stage.show(.layer)
        try await stage.press("seatlayer-confirmation-more")
        try await stage.press("seatlayer-confirmation-close")
        try await untilTheCardHasGone(stage)
        XCTAssertNil(stage.element("seatlayer-confirmation-answer"))
        XCTAssertEqual(stage.actions, [.cancel])
        XCTAssertEqual(stage.presentation.confirmedTicketCount, 0)
        let given = await stage.page.payloads(of: "picker.deselectObjects")
        XCTAssertEqual(given, [["objects": ["D-3"]]], "the page gives the others back itself")
    }

    // MARK: - Giving a seat back

    func testTheSameCardAsksAboutTakingASeatBack() async throws {
        let stage = open(SeatCardEvent(most: 4), asks: false)
        try stage.askToRemove()
        try await stage.show(.layer)
        XCTAssertEqual(name(stage), "Row D, seat 3, Stalls D · Standard, €60")
        XCTAssertEqual(answer(stage), "Remove seat")
        XCTAssertNil(stage.element("seatlayer-confirmation-more"), "it asks about one seat")
        try await stage.press("seatlayer-confirmation-answer")
        try await untilTheCardHasGone(stage)
        XCTAssertEqual(stage.actions, [.remove])
        let removed = await stage.page.payloads(of: "picker.removeCartLine")
        XCTAssertEqual(removed.count, 1)
        XCTAssertNil(stage.element("seatlayer-confirmation-answer"))
    }

    func testClosingThatCardKeepsTheSeat() async throws {
        let stage = open(asks: false)
        try stage.askToRemove()
        try await stage.show(.layer)
        try await stage.press("seatlayer-confirmation-close")
        try await untilTheCardHasGone(stage)
        XCTAssertEqual(stage.actions, [.cancel])
        XCTAssertEqual(stage.presentation.confirmedTicketCount, 1)
        let calls = await stage.page.calls.map(\.name)
        XCTAssertFalse(calls.contains("picker.removeCartLine"))
        XCTAssertFalse(calls.contains("picker.deselectObjects"))
    }

    /// The type a seat was bought with is no choice any more: the card says it.
    func testTheTypeOfASeatInTheCartIsSaidAndNotChosen() async throws {
        let event = SeatCardEvent(seat: ["tiers": SeatCardEvent.types, "tierId": "adult"])
        let stage = open(event, asks: false)
        try stage.askToRemove()
        try await stage.show(.layer)
        XCTAssertNil(stage.element("seatlayer-tier-adult"))
        XCTAssertNil(stage.element("seatlayer-tier-child"))
        XCTAssertTrue(name(stage)?.contains("Standard · Adult") == true, name(stage) ?? "no name")
    }

    // MARK: - Ticket types

    func testTheChosenTypeSetsThePriceAndGoesToThePageWithTheAnswer() async throws {
        let stage = open(SeatCardEvent(seat: ["tiers": SeatCardEvent.types, "tierId": "adult"], most: 4))
        try await stage.show(.layer)
        try await stage.press("seatlayer-confirmation-more")
        try await stage.press("seatlayer-tier-child")
        XCTAssertEqual(name(stage), "Row D, seats 3 and 4, Stalls D · Standard, €60, €30 each")
        XCTAssertEqual(stage.element("seatlayer-tier-child")?.traits.contains(.selected), true)
        XCTAssertEqual(stage.element("seatlayer-tier-adult")?.traits.contains(.selected), false)
        try await stage.press("seatlayer-confirmation-answer")
        let set = await stage.page.payloads(of: "picker.setSeatTier")
        XCTAssertEqual(set, [["seatId": "s3", "tierId": "child"]])
    }

    // MARK: - What an app changes

    func testAnAppLeavesOutWhatItDoesNotWant() async throws {
        let stage = open(SeatCardEvent(seat: SeatCardEvent.notes)) { options in
            options.seatCard.showPrice = false
            options.seatCard.showCategory = false
            options.seatCard.showEntrance = false
            options.seatCard.text = { seat, question in
                ["Free drink with seat \(seat.seatNumber ?? "")", "Show your ticket.", "\(question)"]
            }
        }
        try await stage.show(.layer)
        XCTAssertEqual(name(stage), "Row D, seat 3, Stalls D")
        let labels = stage.elements.map(\.label)
        XCTAssertTrue(labels.contains("Free drink with seat 3, Show your ticket."), "\(labels)")
        XCTAssertFalse(labels.contains { $0.contains("Gate B") || $0.contains("€") }, "\(labels)")
    }

    func testTheNotesAreReadInTheirOrder() async throws {
        let stage = open(SeatCardEvent(seat: SeatCardEvent.notes))
        try await stage.show(.layer)
        let labels = stage.elements.map(\.label)
        let order = ["Step-free", "Aisle seat", "Restricted view", "Entrance", "Add seat"].map { word in
            labels.firstIndex { $0.contains(word) } ?? -1
        }
        XCTAssertFalse(order.contains(-1), "\(labels)")
        XCTAssertEqual(order, order.sorted(), "\(labels)")
    }

    func testFilmOfThePicker() async throws {
        let stage = open(SeatCardEvent(most: 4), photograph: SeatCardStage.picture())
        await stage.warm()
        try await stage.show(.picker(.phone), moving: true)
        try await stage.settle(turns: 30)
        let add = try XCTUnwrap(stage.element("seatlayer-confirmation-answer"))
        try filmNow(stage, "add", 64) { _ = add.press() }
        try await stage.settle(turns: 40)
        try filmNow(stage, "opens", 40) { stage.presentation.sheetDetent = .open }
        try await stage.settle(turns: 20)
        try filmNow(stage, "closes", 40) { stage.presentation.sheetDetent = .peek }
        try await stage.settle(turns: 20)
    }

    private func filmNow(
        _ stage: SeatCardStage, _ name: String, _ pictures: Int, _ start: () -> Void
    ) throws {
        try stage.film(name, pictures: pictures, start)
    }

    // MARK: - Standing still

    /// Nothing on a card that waits moves: no light crosses its button, and
    /// nothing breathes.
    func testACardThatWaitsStandsStill() async throws {
        let stage = open(SeatCardEvent(most: 4))
        let window = try await stage.show(.layer)
        SeatLayerPickerMotion.capturing = false
        defer { SeatLayerPickerMotion.capturing = true }
        try await stage.settle(turns: 12)
        let before = try SeatCardStage.pixels(window)
        for _ in 0..<3 {
            try await stage.settle(turns: 7)
            XCTAssertEqual(try SeatCardStage.pixels(window), before)
        }
        XCTAssertEqual(running(in: window.layer), [])
    }

    private func running(in layer: CALayer) -> [String] {
        (layer.animationKeys() ?? []) + (layer.sublayers ?? []).flatMap { running(in: $0) }
    }

    // MARK: - Right to left

    func testARightToLeftCardReadsFromTheRight() async throws {
        let stage = open(SeatCardEvent(most: 4), locale: "ar")
        try await stage.show(.layer, rightToLeft: true)
        let name = try XCTUnwrap(stage.element("seatlayer-confirmation-name")).frame
        let close = try XCTUnwrap(stage.element("seatlayer-confirmation-close")).frame
        let fewer = try XCTUnwrap(stage.element("seatlayer-confirmation-fewer")).frame
        let more = try XCTUnwrap(stage.element("seatlayer-confirmation-more")).frame
        XCTAssertLessThan(close.midX, name.midX)
        XCTAssertLessThan(more.midX, fewer.midX)
        XCTAssertNotEqual(stage.element("seatlayer-confirmation-close")?.label, "Cancel")
    }

    // MARK: - On every screen

    /// The buttons are whole and on the screen, whatever the card has to say
    /// and however little room there is.
    func testTheButtonsAreAlwaysWholeAndInView() async throws {
        var event = SeatCardEvent(most: 4)
        event.seat = SeatCardEvent.notes
            .merging(SeatCardEvent.photograph) { $1 }
            .merging(["tiers": SeatCardEvent.types]) { $1 }
        for (size, text) in [
            (GoldenCanvas.size, DynamicTypeSize.large),
            (GoldenCanvas.size, .accessibility5),
            (CGSize(width: 320, height: 568), .large),
            (CGSize(width: 320, height: 568), .accessibility5),
            (CGSize(width: 568, height: 320), .large),
            (CGSize(width: 844, height: 390), .accessibility5),
        ] {
            let stage = open(event, photograph: SeatCardStage.picture())
            await stage.warm()
            try await stage.show(.picker(.phone), size: size, text: text)
            let screen = CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5)
            for button in ["seatlayer-confirmation-close", "seatlayer-confirmation-answer"] {
                let frame = try XCTUnwrap(stage.element(button), "\(button) at \(size)").frame
                XCTAssertTrue(screen.contains(frame), "\(button) at \(size), \(text): \(frame)")
                XCTAssertGreaterThanOrEqual(frame.height, 43.5, "\(button) at \(size), \(text)")
            }
        }
    }

    /// On a phone the card is a sheet across the foot of the screen, over the
    /// cart's row.
    func testThePhonesCardStandsOnTheFootOfTheScreen() async throws {
        let stage = open()
        let window = try await stage.show(.picker(.phone))
        let card = try XCTUnwrap(stage.element("seatlayer-confirmation")).frame
        XCTAssertEqual(card.width, window.bounds.width, accuracy: 1)
        XCTAssertEqual(card.maxY, window.bounds.maxY, accuracy: 1)
        // A layout of the app's own gives it a gutter and daylight under it.
        let own = open()
        try await own.show(.layer)
        let floating = try XCTUnwrap(own.element("seatlayer-confirmation-answer")).frame
        XCTAssertLessThan(floating.maxY, window.bounds.maxY - SeatLayerPickerSizeTokens.confirmCardRestInset)
        XCTAssertGreaterThan(floating.minX, SeatLayerPickerSizeTokens.confirmCardGutter)
    }

    /// A message is read above the card, and the card keeps its place. On a
    /// phone on its side the card leaves no room over it: the message is on the
    /// screen all the same, and moves nothing.
    func testAMessageStandsAboveTheCard() async throws {
        for size in [GoldenCanvas.size, CGSize(width: 844, height: 390)] {
            let stage = open(SeatCardEvent(seat: SeatCardEvent.notes))
            let window = try await stage.show(.picker(.phone), size: size)
            let before = try SeatCardStage.pixels(window)
            let answer = try XCTUnwrap(stage.element("seatlayer-confirmation-answer")).frame
            let name = try XCTUnwrap(stage.element("seatlayer-confirmation-name")).frame
            seatLayerPickerToasts(for: stage.controller)
                .show(SeatLayerPickerToast("Seat C-6 has just been taken."))
            try await stage.settle()
            let message = try XCTUnwrap(
                try SeatCardStage.changedFrame(window, since: before), "nothing is said at \(size)"
            )
            XCTAssertEqual(stage.element("seatlayer-confirmation-answer")?.frame, answer)
            XCTAssertGreaterThan(message.height, 24)
            XCTAssertLessThan(message.height, 90, "\(message) at \(size)")
            XCTAssertLessThan(message.maxY, answer.minY)
            if size == GoldenCanvas.size { XCTAssertLessThanOrEqual(message.maxY, name.minY) }
        }
    }
}
