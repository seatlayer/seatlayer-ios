import Combine
import XCTest
@testable import SeatLayer

@MainActor
final class PickerPresentationTests: XCTestCase {
    func testNewestUnansweredSeatIsExcludedUntilLocalConfirmation() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        XCTAssertEqual(presentation.pendingSeat?.label, "A-1")
        presentation.confirmPending()
        XCTAssertNil(presentation.pendingSeat)

        controller.accept(snapshot: snapshot(revision: 2, labels: ["A-1", "A-2"]))
        XCTAssertEqual(presentation.pendingSeat?.label, "A-2")
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])
        XCTAssertFalse(presentation.canCheckout)

        presentation.confirmPending()
        XCTAssertNil(presentation.pendingSeat)
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1", "A-2"])
        XCTAssertTrue(presentation.canCheckout)
    }

    /// A table whose guests are still being chosen is not in the cart, and
    /// choosing them tells the app the table was selected.
    func testATableStillChoosingGuestsStaysOutOfTheCartUntilAnswered() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        var selected: [String] = []
        let selections = presentation.seatSelections.sink { selected.append($0.label) }

        controller.accept(snapshot: snapshot(revision: 1, labels: ["T2"], variableTable: true))
        let table = try XCTUnwrap(presentation.pendingTable)
        XCTAssertEqual(table.label, "T2")
        XCTAssertTrue(presentation.confirmedCartLines.isEmpty)
        XCTAssertEqual(presentation.confirmedCartTotal, 0)
        XCTAssertFalse(presentation.canCheckout)

        presentation.confirmTable(table)
        XCTAssertNil(presentation.pendingTable)
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["T2"])
        XCTAssertEqual(selected, ["T2"])
        XCTAssertEqual(presentation.selectionFlight?.label, "T2")
        _ = selections
    }

    func testSalesClosureDisablesCheckoutPromptsAndNewInventoryMutation() async {
        let transport = PresentationTransportSpy()
        let controller = readyController(
            transport: transport,
            commands: ["picker.bestAvailable", "picker.setTableQuantity"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )

        controller.accept(snapshot: snapshot(
            revision: 1,
            labels: ["A-1"],
            salesClosed: true
        ))

        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])
        XCTAssertFalse(presentation.canCheckout)
        XCTAssertFalse(presentation.canUseBestAvailable)
        controller.accept(generalAdmissionCandidate: GAArea(id: "ga-1", label: "Standing"))
        XCTAssertNil(presentation.activePrompt)
        do {
            _ = try await presentation.setTableQuantity(label: "Table 1", quantity: 4)
            XCTFail("sales-closed table mutation should fail")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "sales_closed")
        } catch {
            XCTFail("unexpected error: \(error)")
        }
        let calls = await transport.recordedCalls()
        XCTAssertTrue(calls.isEmpty)
    }

    func testTierMutationPrecedesLocalConfirmationAndUpdatesCartTruth() async throws {
        let tiers: [JSONValue] = [
            ["id": "adult", "name": "Adult", "price": 100, "currency": "EUR"],
            ["id": "child", "name": "Child", "price": 60, "currency": "EUR"],
        ]
        let transport = PresentationTransportSpy(
            responses: [
                "picker.setSeatTier": ["snapshot": snapshot(
                    revision: 3,
                    labels: ["G-1"],
                    seatPrice: 60,
                    tierId: "child",
                    tiers: tiers
                )],
            ]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.setSeatTier"]
        )
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        var selected: [SelectedSeat] = []
        let selectionCancellable = presentation.seatSelections.sink { selected.append($0) }
        controller.accept(snapshot: snapshot(
            revision: 1,
            labels: ["G-1"],
            seatPrice: 100,
            tierId: "adult",
            tiers: tiers
        ))

        XCTAssertEqual(presentation.pendingSeat?.tierId, "adult")
        XCTAssertEqual(presentation.pendingTierId, "adult")
        presentation.choosePendingTier("child")
        // Panorama/3D state can advance the authoritative snapshot while the
        // unanswered confirmation view is temporarily absent. The local tier
        // decision must survive that renderer-owned inspection round trip.
        controller.accept(snapshot: snapshot(
            revision: 2,
            labels: ["G-1"],
            buyerView: "venue3d",
            seatPrice: 100,
            tierId: "adult",
            tiers: tiers
        ))
        XCTAssertEqual(presentation.pendingTierId, "child")
        let callsBeforeConfirmation = await transport.recordedCalls()
        XCTAssertTrue(callsBeforeConfirmation.isEmpty)

        let confirmed = await presentation.confirmPending(tierId: nil)
        XCTAssertTrue(confirmed)
        XCTAssertNil(presentation.pendingSeat)
        XCTAssertEqual(presentation.confirmedCartLines.first?.tierId, "child")
        XCTAssertEqual(presentation.confirmedCartLines.first?.unitPrice, 60)
        XCTAssertEqual(presentation.selectionFlight?.seatId, "seat-1")
        XCTAssertEqual(presentation.selectionFlight?.label, "G-1")
        XCTAssertEqual(selected.first?.tierId, "child")
        XCTAssertEqual(selected.first?.price, 60)
        _ = selectionCancellable

        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), ["picker.setSeatTier"])
        XCTAssertEqual(calls.first?.payload, ["seatId": "seat-1", "tierId": "child"])
    }

    func testPresentationCheckoutIsSingleFlightThroughTheHostCallback() async throws {
        let transport = PresentationTransportSpy(
            responses: ["picker.continue": checkoutResponse()],
            delayNanoseconds: 30_000_000
        )
        let controller = readyController(transport: transport, commands: ["picker.continue"])
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        XCTAssertTrue(presentation.canCheckout)

        var callbackCount = 0
        var continued: [SeatLayerPickerCheckoutHandoff] = []
        let continueCancellable = presentation.checkoutContinuations.sink { continued.append($0) }
        let handler: SeatLayerPickerCheckoutHandler = { _ in
            callbackCount += 1
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        async let first = presentation.checkout(using: handler)
        async let second = presentation.checkout(using: handler)
        let handoffs = try await [first, second]
        let calls = await transport.recordedCalls()

        XCTAssertEqual(handoffs.map(\.holdId), ["opaque-test-hold", "opaque-test-hold"])
        XCTAssertEqual(callbackCount, 1)
        XCTAssertEqual(continued.map(\.holdId), ["opaque-test-hold"])
        XCTAssertEqual(calls.map(\.name), ["picker.continue"])
        XCTAssertEqual(presentation.checkoutHandoff?.holdId, "opaque-test-hold")
        // A buyer back from the app's checkout can press again.
        XCTAssertTrue(presentation.canCheckout)
        _ = continueCancellable
    }

    /// The button says that seats are being secured for the hold alone: a card's
    /// answer and a ticket that leaves secure none.
    func testOnlyAPressOnCheckoutSecuresSeats() async throws {
        let transport = PresentationTransportSpy(
            responses: ["picker.continue": checkoutResponse()],
            delayNanoseconds: 30_000_000
        )
        let controller = readyController(
            transport: transport, commands: ["picker.continue", "picker.removeCartLine"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(
            revision: 1, labels: ["A-1", "A-2"], seatIds: ["1", "2"]
        ))

        let removal = Task { try? await presentation.removeCartLine("A-1") }
        while !presentation.actionInFlight { await Task.yield() }
        XCTAssertFalse(presentation.makingHold)
        await removal.value

        let checkout = Task { try await presentation.checkout { _ in
            XCTAssertFalse(presentation.makingHold, "the app's own step has other words")
        } }
        while !presentation.actionInFlight { await Task.yield() }
        XCTAssertTrue(presentation.makingHold)
        _ = try await checkout.value
        XCTAssertFalse(presentation.makingHold)
    }

    /// A press after the handoff asks the runtime again and hands the app the
    /// same hold again, as React Native does: "Continue to checkout" is never
    /// a button that cannot check out.
    func testALaterPressHandsTheSameHoldOverAgain() async throws {
        let transport = PresentationTransportSpy(
            responses: ["picker.continue": checkoutResponse()]
        )
        let controller = readyController(transport: transport, commands: ["picker.continue"])
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))

        var delivered: [String] = []
        let handler: SeatLayerPickerCheckoutHandler = { delivered.append($0.holdId) }
        _ = try await presentation.checkout(using: handler)
        controller.accept(snapshot: snapshot(
            revision: 2,
            labels: ["A-1"],
            hold: ["active": true, "ownership": "host"]
        ))
        XCTAssertTrue(presentation.canCheckout)
        XCTAssertFalse(presentation.canMutateCart)

        _ = try await presentation.checkout(using: handler)
        let calls = await transport.recordedCalls()
        XCTAssertEqual(delivered, ["opaque-test-hold", "opaque-test-hold"])
        XCTAssertEqual(calls.map(\.name), ["picker.continue", "picker.continue"])
    }

    func testRemovalInspectionAndClosePublishOnlyAcceptedNativeActions() async throws {
        let transport = PresentationTransportSpy(
            responses: [
                "picker.removeCartLine": ["snapshot": snapshot(revision: 2, labels: [])],
                "picker.abort": [:],
            ]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.removeCartLine", "picker.abort"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        let seat = try XCTUnwrap(controller.snapshot?.selection.first)
        var removals: [String] = []
        var inspections: [SelectedSeat] = []
        var closures: [SeatLayerPickerCloseReason] = []
        var cancellables: Set<AnyCancellable> = []
        presentation.seatRemovals.sink { removals.append($0) }.store(in: &cancellables)
        presentation.seatViewOpenings.sink { inspections.append($0) }.store(in: &cancellables)
        presentation.closures.sink { closures.append($0) }.store(in: &cancellables)

        try await presentation.removeCartLine("A-1")
        presentation.recordSeatViewOpened(seat)
        var hostCloseCount = 0
        await presentation.close(using: { hostCloseCount += 1 }, reason: .systemBack)
        await presentation.close(using: { hostCloseCount += 1 }, reason: .programmatic)

        XCTAssertEqual(removals, ["A-1"])
        XCTAssertEqual(inspections.map(\.label), ["A-1"])
        XCTAssertEqual(closures, [.systemBack])
        XCTAssertEqual(hostCloseCount, 1)
        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), [
            "picker.removeCartLine", "picker.abort",
        ])
    }

    func testSuccessfulRemovalOffersExactSameSessionUndo() async throws {
        let transport = PresentationTransportSpy(
            responses: [
                "picker.removeCartLine": ["snapshot": snapshot(revision: 2, labels: [])],
                "picker.selectObjects": ["snapshot": snapshot(revision: 3, labels: ["A-1"])],
            ]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.removeCartLine", "picker.selectObjects"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        controller.record(.bridge(.init(code: "sold_out", message: "stale attempt")))
        XCTAssertEqual(presentation.lastActionError?.code, "sold_out")

        try await presentation.removeCartLine("A-1")
        XCTAssertNil(presentation.lastActionError)
        XCTAssertEqual(presentation.removalUndo?.sessionId, "session-test")
        XCTAssertEqual(presentation.removalUndo?.labels, ["A-1"])
        XCTAssertTrue(presentation.canUndoRemoval)

        let didUndo = try await presentation.undoRemoval()
        XCTAssertTrue(didUndo)
        XCTAssertNil(presentation.removalUndo)
        XCTAssertEqual(controller.snapshot?.cartLines.map(\.label), ["A-1"])
        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), ["picker.removeCartLine", "picker.selectObjects"])
        XCTAssertEqual(calls.last?.payload, ["objects": ["A-1"]])
    }

    func testUndoRestoresTheRuntimeAcceptedTicketTierBeforeClearingUndo() async throws {
        let tiers: [JSONValue] = [
            ["id": "adult", "name": "Adult", "price": 100, "currency": "EUR"],
            ["id": "child", "name": "Child", "price": 60, "currency": "EUR"],
        ]
        let transport = PresentationTransportSpy(
            responses: [
                "picker.removeCartLine": ["snapshot": snapshot(revision: 2, labels: [])],
                "picker.selectObjects": ["snapshot": snapshot(
                    revision: 3,
                    labels: ["A-1"],
                    seatPrice: 100,
                    tierId: "adult",
                    tiers: tiers
                )],
                "picker.setSeatTier": ["snapshot": snapshot(
                    revision: 4,
                    labels: ["A-1"],
                    seatPrice: 60,
                    tierId: "child",
                    tiers: tiers
                )],
            ]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.removeCartLine", "picker.selectObjects", "picker.setSeatTier"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(
            revision: 1,
            labels: ["A-1"],
            seatPrice: 60,
            tierId: "child",
            tiers: tiers
        ))

        try await presentation.removeCartLine("A-1")
        let didUndo = try await presentation.undoRemoval()
        XCTAssertTrue(didUndo)
        XCTAssertNil(presentation.removalUndo)
        XCTAssertEqual(controller.snapshot?.cartLines.first?.tierId, "child")
        XCTAssertEqual(controller.snapshot?.cartLines.first?.unitPrice, 60)

        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), [
            "picker.removeCartLine", "picker.selectObjects", "picker.setSeatTier",
        ])
        XCTAssertEqual(calls.last?.payload, ["seatId": "seat-1", "tierId": "child"])
    }

    func testReadOnlyAndHostOwnedCartsRejectNativeMutationBeforeTransport() async {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: ["picker.removeCartLine"])
        let readOnly = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(readOnly: true, confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        XCTAssertFalse(readOnly.canMutateCart)
        do {
            try await readOnly.removeCartLine("A-1")
            XCTFail("read-only mutation should fail")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "read_only")
        } catch {
            XCTFail("unexpected error: \(error)")
        }

        var hostOwnedRaw = snapshot(revision: 2, labels: ["A-1"]).objectValue ?? [:]
        hostOwnedRaw["hold"] = ["active": true, "ownership": "host"]
        controller.accept(snapshot: .object(hostOwnedRaw))
        let hostOwned = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        XCTAssertFalse(hostOwned.canMutateCart)
        do {
            try await hostOwned.removeCartLine("A-1")
            XCTFail("host-owned mutation should fail")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "hold_owned_by_host")
        } catch {
            XCTFail("unexpected error: \(error)")
        }
        let calls = await transport.recordedCalls()
        XCTAssertTrue(calls.isEmpty)
    }

    /// Once the app has the hold, what is on it is the app's. A ticket chosen
    /// since then is not, and can go.
    func testATicketChosenAfterTheHandOffCanGoAndAHeldOneCannot() async throws {
        let transport = PresentationTransportSpy(responses: [
            "picker.removeCartLine": ["snapshot": try heldSnapshot(revision: 2, [true], owner: "host")],
        ])
        let controller = readyController(transport: transport, commands: ["picker.removeCartLine"])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: try heldSnapshot(revision: 1, [true, false], owner: "host"))

        for labels in [["A-1"], ["A-1", "A-2"]] {
            do {
                try await presentation.removeCartLines(labels)
                XCTFail("the app has \(labels)")
            } catch let error as SeatLayerError {
                XCTAssertEqual(error.code, "hold_owned_by_host")
            }
        }
        var calls = await transport.recordedCalls()
        XCTAssertTrue(calls.isEmpty)

        try await presentation.removeCartLines(["A-2"])
        calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.payload), [["label": "A-2"]])
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])
    }

    /// A buyer is quicker than the page: the second ticket goes after the first.
    func testTicketsTakenOutQuicklyAfterEachOtherAllGo() async throws {
        let transport = PresentationTransportSpy(
            responseSequences: ["picker.removeCartLine": [
                ["snapshot": snapshot(revision: 2, labels: ["A-2", "A-3"], seatIds: ["2", "3"])],
                ["snapshot": snapshot(revision: 3, labels: ["A-3"], seatIds: ["3"])],
                ["snapshot": snapshot(revision: 4, labels: [])],
            ]],
            delayNanoseconds: 100_000_000
        )
        let controller = readyController(
            transport: transport, commands: ["picker.removeCartLine", "picker.setTableQuantity"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller, options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(
            revision: 1, labels: ["A-1", "A-2", "A-3"], seatIds: ["1", "2", "3"]
        ))

        // Tasks of the main actor start in the order they were made.
        let removals = [
            Task { try await presentation.removeCartLines(["A-1"]) },
            Task { try await presentation.removeCartLines(["A-2"]) },
            Task { try await presentation.removeCartLine("A-3") },
            // A ticket that is gone by then is what was asked for.
            Task { try await presentation.removeCartLine("A-1") },
        ]
        while !presentation.actionInFlight { await Task.yield() }
        do {
            try await presentation.setTableQuantity(label: "A-2", quantity: 2)
            XCTFail("only removals wait")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "busy")
        }
        for removal in removals { try await removal.value }

        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.compactMap { $0.payload?["label"]?.stringValue }, ["A-1", "A-2", "A-3"])
        XCTAssertTrue(presentation.confirmedCartLines.isEmpty)
        XCTAssertFalse(presentation.actionInFlight)
    }

    /// The one button the buyer came for stays through a removal, which takes
    /// a while on a real event. Its press goes after the ticket on its way out.
    func testACheckoutPressedDuringARemovalGoesAfterIt() async throws {
        let transport = PresentationTransportSpy(
            responses: ["picker.continue": checkoutResponse()],
            responseSequences: [
                "picker.removeCartLine": [
                    ["snapshot": snapshot(revision: 2, labels: ["A-2", "A-3"])],
                    ["snapshot": snapshot(revision: 3, labels: ["A-3"])],
                ],
            ],
            delayNanoseconds: 50_000_000
        )
        let controller = readyController(
            transport: transport, commands: ["picker.continue", "picker.removeCartLine"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller, options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1", "A-2", "A-3"]))
        let removals = [
            Task { try await presentation.removeCartLine("A-1") },
            Task { try await presentation.removeCartLine("A-2") },
        ]
        while !presentation.actionInFlight { await Task.yield() }
        await Task.yield()
        XCTAssertTrue(presentation.canCheckout)

        let checkout = Task { try await presentation.checkout { _ in } }
        while !presentation.makingHold { await Task.yield() }
        XCTAssertFalse(presentation.canCheckout, "one press is enough")
        do {
            try await presentation.removeCartLine("A-3")
            XCTFail("nothing leaves the cart behind a checkout")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "busy")
        }
        for removal in removals { try await removal.value }
        XCTAssertTrue(presentation.actionInFlight)
        _ = try await checkout.value

        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), [
            "picker.removeCartLine", "picker.removeCartLine", "picker.continue",
        ])
        XCTAssertFalse(presentation.actionInFlight)
    }

    func testACheckoutPressedAsTheLastTicketLeavesAsksForNothing() async throws {
        let transport = PresentationTransportSpy(
            responses: [
                "picker.continue": checkoutResponse(),
                "picker.removeCartLine": ["snapshot": snapshot(revision: 2, labels: [])],
            ],
            delayNanoseconds: 50_000_000
        )
        let controller = readyController(
            transport: transport, commands: ["picker.continue", "picker.removeCartLine"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller, options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        let removal = Task { try await presentation.removeCartLine("A-1") }
        while !presentation.actionInFlight { await Task.yield() }
        do {
            _ = try await presentation.checkout { _ in XCTFail("nothing to hand over") }
            XCTFail("the cart is empty")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "cart_line_unavailable")
        }
        try await removal.value

        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), ["picker.removeCartLine"])
        XCTAssertNil(presentation.lastActionError, "the empty cart says it")
        XCTAssertFalse(presentation.actionInFlight)
    }

    /// One that waits is asked for after a refusal too, and never in another event.
    func testARemovalThatWaitsOutlivesARefusalAndEndsWithItsEvent() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "conflict", message: "taken"))
        let transport = PresentationTransportSpy(
            responseSequences: [
                "picker.removeCartLine": [["snapshot": snapshot(revision: 2, labels: ["A-1"])]],
            ],
            failOnce: ["picker.removeCartLine": refusal],
            delayNanoseconds: 100_000_000
        )
        let controller = readyController(transport: transport, commands: ["picker.removeCartLine"])
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller, options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1", "A-2"]))
        async let first: Void = presentation.removeCartLine("A-1")
        while !presentation.actionInFlight { await Task.yield() }
        try await presentation.removeCartLine("A-2")
        do {
            try await first
            XCTFail("the page refused it")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "conflict")
        }
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])

        async let last: Void = presentation.removeCartLine("A-1")
        while !presentation.actionInFlight { await Task.yield() }
        async let late: Void = presentation.removeCartLines(["A-1"])
        try await Task.sleep(nanoseconds: 20_000_000)
        var other = try XCTUnwrap(snapshot(revision: 1, labels: ["A-1"]).objectValue)
        other["sessionId"] = "session-other"
        controller.beginLoading()
        controller.accept(snapshot: .object(other))
        _ = try? await last
        try await late
        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.compactMap { $0.payload?["label"]?.stringValue }, ["A-1", "A-2", "A-1"])
        XCTAssertFalse(presentation.actionInFlight)
    }

    /// A card whose ticket stays says why.
    func testARemovalThatIsRefusedOnTheCardIsSaid() async throws {
        let controller = readyController(
            transport: PresentationTransportSpy(), commands: ["picker.removeCartLine"]
        )
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: try heldSnapshot(revision: 1, [true], owner: "host"))
        let seat = try XCTUnwrap(controller.snapshot?.selection.first)
        presentation.askAboutRemoving(seat)
        let gone = await presentation.takeOut(seat)
        XCTAssertFalse(gone)
        XCTAssertEqual(controller.lastError?.code, "hold_owned_by_host")
        XCTAssertEqual(presentation.candidateSeat?.label, "A-1")
    }

    /// Nobody asked about that ticket when it was chosen, so a second press on it
    /// can only be about taking it out.
    func testASecondPressOnATicketNobodyAskedAboutOffersToTakeItOut() throws {
        let afterCheckout = readyController(transport: PresentationTransportSpy(), commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: afterCheckout)
        afterCheckout.accept(snapshot: try heldSnapshot(revision: 1, [true], owner: "host"))
        afterCheckout.accept(snapshot: try heldSnapshot(revision: 2, [true, false], owner: "host"))
        XCTAssertNil(presentation.pendingSeat)
        presentation.acceptRetap(try XCTUnwrap(afterCheckout.snapshot?.selection.last))
        XCTAssertEqual(presentation.candidateSeat?.label, "A-2")
        XCTAssertEqual(presentation.cardIntent, .remove)

        let unasked = readyController(transport: PresentationTransportSpy(), commands: [])
        let quiet = SeatLayerPickerPresentationModel(
            controller: unasked, options: .init(confirmSelection: false)
        )
        unasked.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        quiet.acceptRetap(try XCTUnwrap(unasked.snapshot?.selection.first))
        XCTAssertEqual(quiet.cardIntent, .remove)
    }

    func testHostRejectionReleasesTheExactHandoffAndDoesNotRetainIt() async {
        let transport = PresentationTransportSpy(
            responses: [
                "picker.continue": checkoutResponse(),
                "picker.rejectHandoff": [:],
            ]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.continue", "picker.rejectHandoff"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        var continued: [SeatLayerPickerCheckoutHandoff] = []
        let continueCancellable = presentation.checkoutContinuations.sink { continued.append($0) }

        do {
            _ = try await presentation.checkout { _ in throw HostDeclinedCheckout.example }
            XCTFail("expected the host rejection to surface")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "sl_transport")
        } catch {
            XCTFail("unexpected error: \(error)")
        }

        XCTAssertNil(presentation.checkoutHandoff)
        XCTAssertFalse(presentation.actionInFlight)
        XCTAssertEqual(continued.map(\.holdId), ["opaque-test-hold"])
        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), ["picker.continue", "picker.rejectHandoff"])
        XCTAssertEqual(calls.last?.payload, ["holdId": "opaque-test-hold"])
        _ = continueCancellable
    }

    func testBackConsumesPromptCartConfirmation3DTargetOverviewThenHost() async {
        let targetedMap: [String: JSONValue] = [
            "view3dTargetSeatId": "seat-1",
            "view3dPreviousSeatId": .null,
            "view3dNextSeatId": .null,
            "view3dFocusedSectionId": "section-a",
        ]
        let overviewMap: [String: JSONValue] = [
            "view3dPreviousSeatId": .null,
            "view3dNextSeatId": .null,
            "view3dFocusedSectionId": .null,
        ]
        let transport = PresentationTransportSpy(
            responses: [
                "picker.deselectObjects": ["snapshot": snapshot(
                    revision: 3,
                    labels: [],
                    buyerView: "venue3d",
                    mapAdditions: targetedMap
                )],
                "picker.abort": ["snapshot": snapshot(revision: 6, labels: [])],
            ],
            responseSequences: [
                "picker.setBuyerView": [
                    ["snapshot": snapshot(
                        revision: 4,
                        labels: [],
                        buyerView: "venue3d",
                        mapAdditions: overviewMap
                    )],
                    ["snapshot": snapshot(revision: 5, labels: [])],
                ],
            ]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.deselectObjects", "picker.setBuyerView", "picker.abort"],
            capabilities: ["venue-3d-v1"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(panelInitiallyCollapsed: false)
        )
        controller.accept(snapshot: snapshot(
            revision: 1,
            labels: ["A-1"],
            buyerView: "venue3d",
            mapAdditions: targetedMap
        ))
        controller.accept(generalAdmissionCandidate: GAArea(id: "ga-1", label: "Standing"))

        var steps: [SeatLayerPickerBackStep] = []
        steps.append(await presentation.back())
        steps.append(await presentation.back())
        XCTAssertEqual(presentation.pendingSeat?.label, "A-1")
        // The card goes before the view it stands over.
        steps.append(await presentation.back())
        XCTAssertNil(presentation.pendingSeat)
        steps.append(await presentation.back())
        steps.append(await presentation.back())
        var hostCloseCount = 0
        steps.append(await presentation.back { hostCloseCount += 1 })

        XCTAssertEqual(steps, [.prompt, .cart, .confirmation, .venue, .venue, .close])
        XCTAssertEqual(hostCloseCount, 1)
        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), [
            "picker.deselectObjects", "picker.setBuyerView", "picker.setBuyerView", "picker.abort",
        ])
        XCTAssertEqual(calls[0].payload, ["objects": ["A-1"]])
        XCTAssertEqual(calls[1].payload, ["view": "venue3d", "resetView": true])
        XCTAssertEqual(calls[2].payload, ["view": "map"])
    }

    func testBackWalksOne2DMapRungAtATime() async {
        let transport = PresentationTransportSpy(
            responses: ["picker.abort": ["snapshot": snapshot(revision: 4, labels: [])]],
            responseSequences: [
                "picker.zoomOut": [
                    ["snapshot": snapshot(revision: 2, labels: [], rung: "sections")],
                    ["snapshot": snapshot(revision: 3, labels: [], rung: "zones")],
                ],
            ]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.zoomOut", "picker.abort"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false, panelInitiallyCollapsed: true)
        )
        controller.accept(snapshot: snapshot(
            revision: 1,
            labels: [],
            focused: true,
            rung: "seats"
        ))

        var hostCloseCount = 0
        let steps = [
            await presentation.back(),
            await presentation.back(),
            await presentation.back { hostCloseCount += 1 },
        ]

        XCTAssertEqual(steps, [.section, .section, .close])
        XCTAssertEqual(hostCloseCount, 1)
        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), ["picker.zoomOut", "picker.zoomOut", "picker.abort"])
    }

    func testBackClosesWhereTheWholeVenueIsOnTheScreen() async {
        for rung in ["sections", "seats", "zones"] {
            let controller = readyController(transport: PresentationTransportSpy(), commands: ["picker.zoomOut"])
            let presentation = SeatLayerPickerPresentationModel(
                controller: controller,
                options: .init(confirmSelection: false, panelInitiallyCollapsed: true)
            )
            XCTAssertEqual(presentation.nextBackStep, .close, "the map is still loading")
            controller.accept(snapshot: snapshot(
                revision: 1, labels: [], rung: rung, mapAdditions: ["atVenueFit": true, "canZoomOut": false]
            ))
            XCTAssertEqual(presentation.nextBackStep, .close, rung)
        }
    }

    func testASecondTapOnAnAnsweredSeatAsksBeforeItRemoves() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        presentation.confirmPending()
        let seat = try XCTUnwrap(controller.snapshot?.selection.first)

        controller.accept(seatRetap: seat)
        XCTAssertEqual(presentation.candidateSeat?.label, "A-1")
        XCTAssertEqual(presentation.cardIntent, .remove)
        // A seat the buyer already agreed to stays counted while the card asks.
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])

        presentation.dismissCandidate()
        XCTAssertNil(presentation.candidateSeat)
        XCTAssertEqual(presentation.cardIntent, .add)
    }

    /// Cancel's reply carries the snapshot that drops the seat, so that
    /// snapshot is applied before `cancelPending()` resumes. Tapping the same
    /// seat again is a new question: it asks again and stays out of the cart.
    func testATapAfterCancelAsksAgainWhenTheReplyCarriedTheRemoval() async throws {
        let transport = PresentationTransportSpy(responses: [
            "picker.deselectObjects": ["snapshot": snapshot(revision: 2, labels: [])],
        ])
        let controller = readyController(transport: transport, commands: ["picker.deselectObjects"])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        XCTAssertEqual(presentation.pendingSeat?.label, "A-1")
        let cancelled = await presentation.cancelPending()
        XCTAssertTrue(cancelled)
        XCTAssertNil(presentation.pendingSeat)

        controller.accept(snapshot: snapshot(revision: 3, labels: ["A-1"]))
        XCTAssertEqual(presentation.pendingSeat?.label, "A-1")
        XCTAssertTrue(presentation.confirmedCartLines.isEmpty)
        XCTAssertEqual(presentation.confirmedTicketCount, 0)
    }

    /// The same for a party table: a tap after Cancel asks for its guests again.
    func testATapAfterCancellingATableAsksForItsGuestsAgain() async throws {
        let transport = PresentationTransportSpy(responses: [
            "picker.deselectObjects": ["snapshot": snapshot(revision: 2, labels: [])],
        ])
        let controller = readyController(transport: transport, commands: ["picker.deselectObjects"])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        controller.accept(snapshot: snapshot(revision: 1, labels: ["T2"], variableTable: true))
        XCTAssertEqual(presentation.pendingTable?.label, "T2")
        let cancelled = await presentation.cancelTable()
        XCTAssertTrue(cancelled)
        XCTAssertNil(presentation.pendingTable)

        controller.accept(snapshot: snapshot(revision: 3, labels: ["T2"], variableTable: true))
        XCTAssertEqual(presentation.pendingTable?.label, "T2")
        XCTAssertTrue(presentation.confirmedCartLines.isEmpty)
    }

    /// With no snapshot in the reply, the seat Cancel took is still in the
    /// snapshot in hand until the runtime's next one, and no card asks about
    /// it in between.
    func testCancelDoesNotAskAgainWhileTheOldSnapshotStillListsTheSeat() async throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: ["picker.deselectObjects"])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        let cancelled = await presentation.cancelPending()
        XCTAssertTrue(cancelled)
        XCTAssertEqual(controller.snapshot?.selection.map(\.label), ["A-1"])
        XCTAssertNil(presentation.pendingSeat)

        controller.accept(snapshot: snapshot(revision: 2, labels: []))
        controller.accept(snapshot: snapshot(revision: 3, labels: ["A-1"]))
        XCTAssertEqual(presentation.pendingSeat?.label, "A-1")
    }

    func testACandidateTheBuyerHasNotAgreedToIsNotCounted() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )

        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1", "A-2"]))
        let seat = try XCTUnwrap(controller.snapshot?.selection.last)
        presentation.askAbout(seat)

        XCTAssertEqual(presentation.cardIntent, .add)
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-1"])
        XCTAssertEqual(presentation.confirmedTicketCount, 1)
        XCTAssertEqual(presentation.confirmedCartTotal, 25)
    }

    func testTheSheetStepsDownUnderACardAndBackWhenItGoes() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(panelInitiallyCollapsed: false)
        )

        XCTAssertEqual(presentation.sheetDetent, .open)
        XCTAssertTrue(presentation.cartSheetExpanded)

        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        presentation.askAbout(try XCTUnwrap(controller.snapshot?.selection.first))
        XCTAssertEqual(presentation.sheetDetent, .mini)
        XCTAssertFalse(presentation.cartSheetExpanded)

        presentation.dismissCandidate()
        XCTAssertEqual(presentation.sheetDetent, .peek)

        presentation.cartSheetExpanded = true
        XCTAssertEqual(presentation.sheetDetent, .open)
        XCTAssertEqual(presentation.nextBackStep, .cart)
    }

    func testTheAddLandsBeforeAnythingElseMoves() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        XCTAssertTrue(presentation.mapMayMove)
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        presentation.confirmPending()

        XCTAssertEqual(presentation.cartLanding, .cardDismissed)
        XCTAssertFalse(presentation.mapMayMove)
        presentation.chipDidLand()
        XCTAssertEqual(presentation.cartLanding, .chipLanded)
        XCTAssertFalse(presentation.mapMayMove)
        presentation.endCartLanding()
        XCTAssertEqual(presentation.cartLanding, .mapMayMove)
        XCTAssertTrue(presentation.mapMayMove)
    }

    func testALandingThatNobodyDrawsEndsAndFreesTheMap() async throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))

        // Never a landing of the first time that ends the second one early.
        presentation.confirmPending()
        try await Task.sleep(nanoseconds: UInt64(seatLayerPickerLongestLandingMs / 2) * 1_000_000)
        presentation.beginCartLanding()
        presentation.chipDidLand()
        XCTAssertFalse(presentation.mapMayMove)

        for _ in 0..<100 where !presentation.mapMayMove {
            try await Task.sleep(nanoseconds: 50 * 1_000_000)
        }
        XCTAssertEqual(presentation.cartLanding, .mapMayMove)
        XCTAssertTrue(presentation.mapMayMove)
    }

    func testSeatsAHoldArrivesWithAreAdoptedAndLaterTapsStillAsk() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        var held = try XCTUnwrap(snapshot(revision: 1, labels: ["A-1", "A-2"]).objectValue)
        held["hold"] = ["active": true, "ownership": "picker"]
        controller.accept(snapshot: .object(held))

        // A hold agreed to before this picker opened is not a question.
        XCTAssertNil(presentation.pendingSeat)
        XCTAssertEqual(presentation.confirmedCartLines.count, 2)

        var later = try XCTUnwrap(
            snapshot(revision: 2, labels: ["A-1", "A-2", "A-3"]).objectValue
        )
        later["hold"] = ["active": true, "ownership": "picker"]
        controller.accept(snapshot: .object(later))
        XCTAssertEqual(presentation.pendingSeat?.label, "A-3")
    }

    func testSeatsPickedSinceTheHoldAreCountedForTheCheckoutButton() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        var held = try XCTUnwrap(snapshot(revision: 1, labels: ["A-1", "A-2"]).objectValue)
        held["hold"] = ["active": true, "ownership": "picker"]
        controller.accept(snapshot: .object(held))
        // The cart the hold was made from is not "picked since".
        XCTAssertEqual(presentation.pendingCount, 0)

        var later = try XCTUnwrap(
            snapshot(revision: 2, labels: ["A-1", "A-2", "A-3", "A-4"]).objectValue
        )
        later["hold"] = ["active": true, "ownership": "picker"]
        controller.accept(snapshot: .object(later))
        XCTAssertEqual(presentation.pendingCount, 2)

        // The hold goes and there is nothing left to fold into it.
        controller.accept(snapshot: snapshot(revision: 3, labels: ["A-1", "A-2", "A-3"]))
        XCTAssertEqual(presentation.pendingCount, 0)
    }

    /// The page knows better than the cart as it was when the hold was first
    /// seen: a hold that takes the new seats in is still the same hold here.
    func testAPageThatSaysWhichLinesAreHeldIsCountedByWhatItSays() throws {
        let controller = readyController(transport: PresentationTransportSpy(), commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        func say(_ revision: Int, _ held: [Bool]) throws {
            controller.accept(snapshot: try heldSnapshot(revision: revision, held, owner: "picker"))
        }

        try say(1, [true, false])
        XCTAssertEqual(controller.snapshot?.cartLines.map(\.held), [true, false])
        XCTAssertEqual(presentation.pendingCount, 1)
        try say(2, [true, false, false])
        XCTAssertEqual(presentation.pendingCount, 2)
        try say(3, [true, true, true])
        XCTAssertEqual(presentation.pendingCount, 0)
    }

    func testTheButtonSaysOpeningCheckoutOnlyWhileTheHostIsRunning() async throws {
        let strings = SeatLayerPickerStrings(localeIdentifier: "en")
        let securing = seatLayerCheckoutCtaState(
            SeatLayerPickerCheckoutCtaInput(
                label: "Hold seats",
                canCheckout: false,
                creatingHold: true,
                ticketCount: 2
            ),
            strings: strings
        )
        XCTAssertEqual(securing.label, strings.text(.securingSeats))
        XCTAssertTrue(securing.busy)

        let opening = seatLayerCheckoutCtaState(
            SeatLayerPickerCheckoutCtaInput(
                label: "Hold seats",
                canCheckout: false,
                handoffInFlight: true,
                ticketCount: 2
            ),
            strings: strings
        )
        XCTAssertEqual(opening.label, strings.text(.seatsSecuredOpeningCheckout))
        XCTAssertTrue(opening.busy)

        let more = seatLayerCheckoutCtaState(
            SeatLayerPickerCheckoutCtaInput(
                label: "Hold seats",
                canCheckout: true,
                ticketCount: 4,
                pendingCount: 2,
                holdActive: true
            ),
            strings: strings
        )
        XCTAssertEqual(
            more.label,
            strings.text(.secureMoreAndCheckout, replacing: ["count": "2"])
        )
        XCTAssertTrue(more.enabled)
    }

    func testCheckoutCanResumeAfterTheHostHandsTheBuyerBack() async throws {
        let transport = PresentationTransportSpy(
            responses: ["picker.continue": checkoutResponse()]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.continue"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))

        _ = try await presentation.checkout { _ in }
        XCTAssertNotNil(presentation.checkoutHandoff)
        XCTAssertTrue(presentation.canCheckout)

        presentation.resumeAfterCheckout()
        XCTAssertTrue(presentation.resumedAfterCheckout)
        XCTAssertTrue(presentation.canCheckout)
    }

    func testCheckoutReplacesAMismatchedHoldAndAsksAgain() async throws {
        let transport = PresentationTransportSpy(
            responses: ["picker.continue": checkoutResponse(), "hold": [:]],
            failOnce: ["picker.continue": .bridge(.init(
                code: "hold_selection_mismatch",
                message: "the hold does not match the selection"
            ))]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.continue", "hold"]
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))

        let handoff = try await controller.checkout()

        XCTAssertEqual(handoff.holdId, "opaque-test-hold")
        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), ["picker.continue", "hold", "picker.continue"])
    }

    func testAMismatchWithNoHoldCommandToReplaceItStillSurfaces() async {
        let transport = PresentationTransportSpy(
            failOnce: ["picker.continue": .bridge(.init(
                code: "hold_selection_mismatch",
                message: "the hold does not match the selection"
            ))]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.continue"]
        )
        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))

        do {
            _ = try await controller.checkout()
            XCTFail("a mismatch with no way to replace the hold must surface")
        } catch let error as SeatLayerError {
            XCTAssertEqual(error.code, "hold_selection_mismatch")
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    /// A hold with a seat for each of `held`, and which of them are on it.
    private func heldSnapshot(revision: Int, _ held: [Bool], owner: String) throws -> JSONValue {
        var object = try XCTUnwrap(snapshot(
            revision: revision,
            labels: held.indices.map { "A-\($0 + 1)" }
        ).objectValue)
        var cart = try XCTUnwrap(object["cart"]?.objectValue)
        cart["items"] = .array(try zip(XCTUnwrap(cart["items"]?.arrayValue), held).map { line, held in
            var line = try XCTUnwrap(line.objectValue)
            line["held"] = .bool(held)
            return .object(line)
        })
        object["cart"] = .object(cart)
        object["hold"] = ["active": true, "ownership": .string(owner)]
        return .object(object)
    }

    private func readyController(
        transport: PresentationTransportSpy,
        commands: [String],
        capabilities: [String] = []
    ) -> SeatLayerPickerController {
        let controller = SeatLayerPickerController(
            transport: transport,
            bundleInfo: BundleInfo([
                "bundle": "1.7.19",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(capabilities.map(JSONValue.string)),
                "commands": .array(commands.map(JSONValue.string)),
                "events": .array(["picker.snapshot"]),
            ]),
            revisionWaitNanoseconds: 20_000_000
        )
        controller.markReady(
            ReadyInfo([
                "protocol": 2,
                "mode": "test",
                "transport": "ios",
                "chart": ["event": "event-test"],
            ]),
            payload: nil
        )
        return controller
    }

    /// The buyer came back from the host's checkout with the hold still theirs.
    ///
    /// Checkout stays open throughout; `resumeAfterCheckout()` is what lets
    /// the buyer change the cart again.
    func testComingBackFromCheckoutOpensTheCartAgain() async throws {
        let transport = PresentationTransportSpy(
            responses: ["picker.continue": checkoutResponse()]
        )
        let controller = readyController(transport: transport, commands: ["picker.continue"])
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )

        controller.accept(snapshot: snapshot(revision: 1, labels: ["A-1"]))
        XCTAssertTrue(presentation.canCheckout)

        _ = try await presentation.checkout(using: { _ in })
        controller.accept(snapshot: snapshot(
            revision: 2,
            labels: ["A-1"],
            hold: ["active": true, "ownership": "host"]
        ))
        XCTAssertTrue(presentation.canCheckout)
        XCTAssertFalse(presentation.canMutateCart)

        presentation.resumeAfterCheckout()
        XCTAssertTrue(presentation.canCheckout)
        // And the picker's own controls with it: a seat tapped afterwards must
        // still raise its card rather than joining the cart unasked.
        XCTAssertTrue(presentation.canMutateCart)
        XCTAssertTrue(presentation.canMutateInventory)
    }

    /// Until the host says so, a host-owned hold keeps the picker's cart shut;
    /// checkout stays open so the same hold can be handed over again.
    func testAHostOwnedHoldStillClosesThePickersOwnControls() {
        let controller = readyController(transport: PresentationTransportSpy(), commands: [])
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(
            revision: 1,
            labels: ["A-1"],
            hold: ["active": true, "ownership": "host"]
        ))
        XCTAssertFalse(presentation.canMutateCart)
        XCTAssertTrue(presentation.canCheckout)
    }

    /// A chart that keys its cart lines by ROW gives both seats of 102-A one
    /// `lineKey`. Dropping seat 5 leaves seat 6 standing — and the cart still
    /// holding seat 6 must not read as seat 5 never having left, which is what
    /// shut the undo down and what would have faded the wrong card.
    func testRemovingOneSeatOfARowKeyedRowLeavesTheOtherAlone() async throws {
        let transport = PresentationTransportSpy(
            responses: [
                "picker.removeCartLine": [
                    "snapshot": snapshot(
                        revision: 2,
                        labels: ["A-2"],
                        rowLineKey: "row_1",
                        seatIds: ["seat-2"]
                    ),
                ],
            ]
        )
        let controller = readyController(
            transport: transport,
            commands: ["picker.removeCartLine"]
        )
        let presentation = SeatLayerPickerPresentationModel(
            controller: controller,
            options: .init(confirmSelection: false)
        )
        controller.accept(snapshot: snapshot(
            revision: 1,
            labels: ["A-1", "A-2"],
            rowLineKey: "row_1"
        ))
        XCTAssertEqual(
            presentation.confirmedCartLines.map(\.lineKey),
            ["row_1", "row_1"]
        )

        try await presentation.removeCartLine("A-1")

        // Only the seat that was asked for, named by ITS label.
        let calls = await transport.recordedCalls()
        XCTAssertEqual(calls.map(\.name), ["picker.removeCartLine"])
        XCTAssertEqual(calls.last?.payload, ["label": "A-1"])
        // The sibling stayed.
        XCTAssertEqual(presentation.confirmedCartLines.map(\.label), ["A-2"])
        // And the undo is for the seat that left, not shut down by the one
        // that did not.
        XCTAssertEqual(presentation.removalUndo?.labels, ["A-1"])
        XCTAssertTrue(presentation.canUndoRemoval)
    }

    /// The list identifies each card by its own seat, so exactly one card is
    /// the one that is on its way out.
    func testExactlyOneCardOfARowKeyedRowIsMarkedRemoving() {
        let lines = ["A-1", "A-2"].map { label in
            SeatLayerPickerCartLine(
                lineKey: "row_1",
                label: label,
                displayLabel: nil,
                displayType: nil,
                objectId: "row-a",
                objectType: "seat",
                categoryKey: "standard",
                tierId: nil,
                tierName: nil,
                unitPrice: 25,
                currency: "EUR",
                quantity: 1,
                seatId: "seat-\(label)",
                sectionLabel: "102",
                rowLabel: "A",
                seatNumber: label
            )
        }
        let identities = seatLayerPickerCartRowIdentities(lines)
        let removing: Set<String> = [identities[0]]
        XCTAssertEqual(identities.filter { removing.contains($0) }.count, 1)
        XCTAssertFalse(removing.contains(identities[1]))
    }

    /// A seat added after the hold is "picked since" even when it lands in a
    /// row the hold already owns and so carries that row's key.
    func testASeatAddedIntoAHeldRowIsStillCountedForTheButton() throws {
        let transport = PresentationTransportSpy()
        let controller = readyController(transport: transport, commands: [])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)

        var held = try XCTUnwrap(
            snapshot(revision: 1, labels: ["A-1"], rowLineKey: "row_1").objectValue
        )
        held["hold"] = ["active": true, "ownership": "picker"]
        controller.accept(snapshot: .object(held))
        XCTAssertEqual(presentation.pendingCount, 0)

        var later = try XCTUnwrap(
            snapshot(revision: 2, labels: ["A-1", "A-2"], rowLineKey: "row_1").objectValue
        )
        later["hold"] = ["active": true, "ownership": "picker"]
        controller.accept(snapshot: .object(later))
        XCTAssertEqual(presentation.pendingCount, 1)
    }

    private func snapshot(
        revision: Int,
        labels: [String],
        focused: Bool = false,
        buyerView: String = "map",
        rung: String = "zones",
        mapAdditions: [String: JSONValue] = [:],
        seatPrice: Int = 25,
        tierId: String? = nil,
        tiers: [JSONValue]? = nil,
        salesClosed: Bool = false,
        hold: [String: JSONValue] = ["active": false],
        rowLineKey: String? = nil,
        seatIds: [String]? = nil,
        variableTable: Bool = false
    ) -> JSONValue {
        func seatId(_ index: Int) -> String {
            seatIds?[index] ?? "seat-\(index + 1)"
        }
        let seats: [JSONValue] = labels.enumerated().map { index, label in
            var seat: [String: JSONValue] = [
                "id": .string(seatId(index)),
                "label": .string(label),
                "objectId": .string("row-a"),
                "objectType": .string("seat"),
                "currency": .string("EUR"),
                "price": .int(seatPrice),
            ]
            if let tierId { seat["tierId"] = .string(tierId) }
            if let tiers { seat["tiers"] = .array(tiers) }
            if variableTable {
                seat["objectType"] = "table"
                seat["bookingMode"] = "variable"
                seat["minOccupancy"] = 2
                seat["maxOccupancy"] = 6
                seat["quantity"] = 2
            }
            return .object(seat)
        }
        let items: [JSONValue] = labels.enumerated().map { index, label in
            var item: [String: JSONValue] = [
                "lineKey": .string(rowLineKey ?? "line-\(index + 1)"),
                "label": .string(label),
                "objectId": .string("row-a"),
                "objectType": .string("seat"),
                "categoryKey": .string("standard"),
                "unitPrice": .int(seatPrice),
                "currency": .string("EUR"),
                "quantity": .int(1),
                "seatId": .string(seatId(index)),
            ]
            if let tierId { item["tierId"] = .string(tierId) }
            if variableTable { item["objectType"] = "table" }
            return .object(item)
        }
        var map: [String: JSONValue] = [
            "rung": .string(rung),
            "buyerView": .string(buyerView),
        ]
        if focused { map["focusedSectionId"] = .string("section-a") }
        map.merge(mapAdditions) { _, value in value }
        return [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "session-test",
            "revision": .int(revision),
            "event": [
                "key": "event-test",
                "name": "Opening Night",
                "mode": "test",
                "currency": "EUR",
                "salesClosed": .bool(salesClosed),
            ],
            "features": ["venue3d": true],
            "map": .object(map),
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
                "total": .int(labels.count * seatPrice),
                "items": .array(items),
            ],
            "hold": .object(hold),
        ]
    }

    private func checkoutResponse() -> JSONValue {
        [
            "handoff": [
                "holdId": "opaque-test-hold",
                "expiresAt": 1_800_000_000_000,
                "currency": "EUR",
                "lineItems": .array([]),
                "total": 25,
            ],
        ]
    }
}

private enum HostDeclinedCheckout: Error {
    case example
}

private actor PresentationTransportSpy: SeatLayerPickerCommandTransport {
    struct Call: Sendable, Equatable {
        let name: String
        let payload: JSONValue?
    }

    private var calls: [Call] = []
    private let responses: [String: JSONValue]
    private let responseSequences: [String: [JSONValue]]
    private var responseOffsets: [String: Int] = [:]
    private let delayNanoseconds: UInt64

    private var failOnce: [String: SeatLayerError]

    init(
        responses: [String: JSONValue] = [:],
        responseSequences: [String: [JSONValue]] = [:],
        failOnce: [String: SeatLayerError] = [:],
        delayNanoseconds: UInt64 = 0
    ) {
        self.responses = responses
        self.responseSequences = responseSequences
        self.failOnce = failOnce
        self.delayNanoseconds = delayNanoseconds
    }

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        calls.append(.init(name: name, payload: payload))
        if delayNanoseconds > 0 { try await Task.sleep(nanoseconds: delayNanoseconds) }
        if let failure = failOnce.removeValue(forKey: name) { throw failure }
        if let sequence = responseSequences[name] {
            let offset = responseOffsets[name, default: 0]
            if offset < sequence.count {
                responseOffsets[name] = offset + 1
                return sequence[offset]
            }
        }
        return responses[name] ?? [:]
    }

    func recordedCalls() -> [Call] { calls }
}

/// The public knobs a host sets, and the defaults each one carries.
final class PickerPublicOptionTests: XCTestCase {
    func testTheApprovedDefaultsAreTheOnesTheOwnerChose() {
        let options = SeatLayerPickerOptions()

        XCTAssertNil(options.eventName)
        XCTAssertTrue(options.showBookedOverlay)
        XCTAssertTrue(options.persistColorblindPreference)
        // The ticket panel already names the section the buyer is in.
        XCTAssertFalse(options.chrome.dock)
        XCTAssertTrue(options.chrome.seatCardGlass)
    }

    func testWideOnlyControlsStayOffThePhoneUntilAskedFor() {
        let defaults = SeatLayerPickerChromeOptions()

        for control in [
            defaults.showsFit(wide:),
            defaults.showsExtendHoldPrompt(wide:),
            defaults.showsOverview(wide:),
            defaults.showsZoom(wide:),
            defaults.showsColorblind(wide:),
        ] {
            XCTAssertTrue(control(true))
            XCTAssertFalse(control(false))
        }

        let asked = SeatLayerPickerChromeOptions(
            phoneOverview: true,
            phoneZoom: true,
            phoneColorblind: true,
            phoneFit: true
        )
        XCTAssertTrue(asked.showsFit(wide: false))
        XCTAssertTrue(asked.showsOverview(wide: false))
    }

    func testTheThemeCarriesTheOrganizerLookWithoutInventingOne() {
        let theme = SeatLayerPickerTheme(
            fontFamily: "Inter",
            logo: SeatLayerPickerBrandLogo(imageName: "brand"),
            radius: -4,
            buttonRadius: 6,
            layout: .init(overrides: ["peekHeight": 72])
        )

        XCTAssertEqual(theme.fontFamily, "Inter")
        XCTAssertEqual(theme.logo?.imageName, "brand")
        // A negative radius is not a shape.
        XCTAssertEqual(theme.radius, 0)
        XCTAssertEqual(theme.buttonRadius, 6)
        XCTAssertEqual(theme.layout?.value("peekHeight"), 72)
        // An untouched token still answers with the canonical value.
        XCTAssertEqual(
            theme.layout?.value("headerHeight"),
            SeatLayerPickerSizeTokens.headerHeight
        )
        XCTAssertNil(theme.layout?.value("aTokenThisBuildDoesNotKnow"))
        XCTAssertNil(SeatLayerPickerTheme().layout)
    }
}
