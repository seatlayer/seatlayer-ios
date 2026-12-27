import XCTest
@testable import SeatLayer

/// Suites sold on request: a press on one selects nothing. The page lights it
/// and hands the picker its card and its form, and the organizer answers.
@MainActor
final class PickerSuiteRequestTests: XCTestCase {
    private let strings = SeatLayerPickerStrings(localeIdentifier: "en")

    // MARK: - The page

    private let form: JSONValue = [
        "title": "Ask for Suite 4",
        "about": "12 guests · Level 2",
        "name": "Your name",
        "email": "Email address",
        "phone": "Phone number (optional)",
        "message": "Message (optional)",
        "back": "Back",
        "send": "Send request",
        "sent": "Your request is sent. The organizer answers by email.",
        "done": "Done",
        "limits": ["name": 12, "email": 254, "phone": 40, "message": 1000],
    ]

    /// The event as the page sends it, with fields replaced by `changes`.
    private func asked(_ changes: [String: JSONValue] = [:]) -> JSONValue {
        var suite: [String: JSONValue] = [
            "id": "suite-4",
            "name": "Suite 4",
            "guests": 12,
            "guestsText": "12 guests",
            "kindText": "Whole suite",
            "placeText": "Rows A–B, seats 1–6",
            "includedText": "Private bar and parking",
            "priceText": "Price on request",
            "askText": "Ask for this suite",
            "categoryKey": "suites",
            "seatId": "id-A-3",
            "seatIds": ["id-A-1", "id-A-2", "id-A-3"],
            "form": form,
        ]
        suite.merge(changes) { _, new in new }
        return ["suite": .object(suite)]
    }

    private func other() -> JSONValue {
        asked(["id": "suite-5", "name": "Suite 5", "seatId": "id-C-1", "seatIds": ["id-C-1"]])
    }

    private func seat(_ id: String) -> JSONValue {
        [
            "id": .string(id),
            "label": .string(id),
            "objectId": .string(id),
            "objectType": "seat",
            "categoryKey": "arena",
            "price": 40,
            "currency": "EUR",
        ]
    }

    private func page(
        revision: Int,
        selected: [String] = [],
        buyerView: String = "map"
    ) -> JSONValue {
        PickerPage.snapshot(revision: revision, additions: [
            "map": ["buyerView": .string(buyerView), "rung": "seats"],
            "selection": [
                "seats": .array(selected.map { seat($0) }),
                "maxSelection": 10,
            ],
        ])
    }

    private func pickerController(
        _ transport: PickerPageTransport = PickerPageTransport()
    ) -> SeatLayerPickerController {
        PickerPage.controller(
            transport: transport,
            capabilities: [seatLayerSuiteAskCapability],
            commands: ["picker.deselectObjects", seatLayerRequestSuiteCommand]
        )
    }

    private func given(_ seatId: String) -> PickerPageTransport.Call {
        .init(name: "picker.deselectObjects", payload: ["objects": .array([.string(seatId)])])
    }

    /// Lets what a press started in the background reach the page.
    private func settle() async throws {
        try await Task.sleep(nanoseconds: 50_000_000)
    }

    /// The press on the button runs in a task of its own.
    private func waitUntilSending(_ form: SeatLayerPickerSuiteForm) async {
        for _ in 0..<100 where !form.sending { await Task.yield() }
    }

    // MARK: - Decoding

    func testReadsEveryWordOfTheCardAndTheForm() throws {
        let suite = try XCTUnwrap(decodeSeatLayerPickerSuiteRequest(asked()))
        XCTAssertEqual(suite.id, "suite-4")
        XCTAssertEqual(suite.name, "Suite 4")
        XCTAssertEqual(suite.guests, 12)
        XCTAssertEqual(suite.guestsText, "12 guests")
        XCTAssertEqual(suite.kindText, "Whole suite")
        XCTAssertEqual(suite.placeText, "Rows A–B, seats 1–6")
        XCTAssertEqual(suite.includedText, "Private bar and parking")
        XCTAssertEqual(suite.priceText, "Price on request")
        XCTAssertEqual(suite.askText, "Ask for this suite")
        XCTAssertEqual(suite.categoryKey, "suites")
        XCTAssertEqual(suite.seatId, "id-A-3")
        XCTAssertEqual(suite.seatIds, ["id-A-1", "id-A-2", "id-A-3"])
        XCTAssertEqual(
            suite.cardNames(),
            SeatLayerPickerSeatCardNames(place: "Whole suite · 12 guests", title: "Suite 4")
        )
        // An app that leaves a seat's category out leaves this out too.
        XCTAssertEqual(suite.cardNames(showsKind: false).place, "12 guests")
        // What a screen reader calls the card.
        XCTAssertEqual(
            seatLayerPickerCardSentence(
                suite.cardNames(),
                price: suite.priceText,
                strings: SeatLayerPickerStrings()
            ),
            "Suite 4, Whole suite · 12 guests, Price on request"
        )

        XCTAssertEqual(suite.form.title, "Ask for Suite 4")
        XCTAssertEqual(suite.form.about, "12 guests · Level 2")
        XCTAssertEqual(suite.form.name, "Your name")
        XCTAssertEqual(suite.form.email, "Email address")
        XCTAssertEqual(suite.form.phone, "Phone number (optional)")
        XCTAssertEqual(suite.form.message, "Message (optional)")
        XCTAssertEqual(suite.form.back, "Back")
        XCTAssertEqual(suite.form.send, "Send request")
        XCTAssertEqual(suite.form.sent, "Your request is sent. The organizer answers by email.")
        XCTAssertEqual(suite.form.done, "Done")
        XCTAssertEqual(suite.form.nameLimit, 12)
        XCTAssertEqual(suite.form.emailLimit, 254)
        XCTAssertEqual(suite.form.phoneLimit, 40)
        XCTAssertEqual(suite.form.messageLimit, 1000)
    }

    func testLeavesOutTheNotesThePageDoesNotSend() throws {
        let suite = try XCTUnwrap(decodeSeatLayerPickerSuiteRequest(
            asked(["placeText": .null, "includedText": .null, "categoryKey": .null])
        ))
        XCTAssertNil(suite.placeText)
        XCTAssertNil(suite.includedText)
        XCTAssertNil(suite.categoryKey)
        XCTAssertTrue(seatLayerPickerSuiteNotes(suite.suite).isEmpty)

        let noted = try XCTUnwrap(decodeSeatLayerPickerSuiteRequest(asked()))
        XCTAssertEqual(
            seatLayerPickerSuiteNotes(noted.suite).map(\.title),
            ["Rows A–B, seats 1–6", "Private bar and parking"]
        )
    }

    func testReadsNothingWithoutWhatTheCardAndTheFormNeed() {
        for key in ["id", "name", "seatId", "form"] {
            XCTAssertNil(decodeSeatLayerPickerSuiteRequest(asked([key: .null])), key)
        }
        XCTAssertNil(decodeSeatLayerPickerSuiteRequest(asked(["form": ["title": "Ask"]])))
        XCTAssertNil(decodeSeatLayerPickerSuiteRequest(asked(["form": ["send": "Send"]])))
        XCTAssertNil(decodeSeatLayerPickerSuiteRequest(["suite": "suite-4"]))
        XCTAssertNil(decodeSeatLayerPickerSuiteRequest(nil))
    }

    func testALimitThatIsNoNumberFallsBackToThePagesOwn() throws {
        let words: JSONValue = [
            "title": "Ask", "send": "Send",
            "limits": ["name": 0, "email": "many", "phone": -4],
        ]
        let form = try XCTUnwrap(decodeSeatLayerSuiteRequestForm(words))
        XCTAssertEqual(form.nameLimit, 120)
        XCTAssertEqual(form.emailLimit, 254)
        XCTAssertEqual(form.phoneLimit, 40)
        XCTAssertEqual(form.messageLimit, 1000)
    }

    func testReadsWhatBecameOfARequest() {
        XCTAssertEqual(
            decodeSeatLayerSuiteRequestAnswer(["sent": true]),
            SeatLayerSuiteRequestAnswer(sent: true)
        )
        XCTAssertEqual(
            decodeSeatLayerSuiteRequestAnswer([
                "sent": false,
                "fields": ["name": "Enter your name.", "email": "Enter an email address."],
                "messageText": "Try again later.",
            ]),
            SeatLayerSuiteRequestAnswer(
                sent: false,
                nameText: "Enter your name.",
                emailText: "Enter an email address.",
                messageText: "Try again later."
            )
        )
        XCTAssertEqual(
            decodeSeatLayerSuiteRequestAnswer(nil),
            SeatLayerSuiteRequestAnswer(sent: false)
        )
    }

    // MARK: - Who asks

    func testTheReadyMadeLayoutAsksByItselfAndAnotherLayoutOnRequest() {
        let untouched = SeatLayerPickerOptions()
        XCTAssertTrue(untouched.asksForSuites(readyMadeLayout: true))
        XCTAssertFalse(untouched.asksForSuites(readyMadeLayout: false))
        XCTAssertNil(untouched.bridgeConfig["askForSuites"])

        let on = SeatLayerPickerOptions(suiteRequests: true)
        XCTAssertTrue(on.asksForSuites(readyMadeLayout: false))
        XCTAssertEqual(on.bridgeConfig["askForSuites"], .bool(true))

        let off = SeatLayerPickerOptions(suiteRequests: false)
        XCTAssertFalse(off.asksForSuites(readyMadeLayout: true))
        XCTAssertNil(off.bridgeConfig["askForSuites"])
    }

    func testAPickerWithoutItsSeatCardAsksOnlyOnRequest() {
        let chrome = SeatLayerPickerChromeOptions(confirmCard: false)
        XCTAssertFalse(SeatLayerPickerOptions(chrome: chrome).asksForSuites(readyMadeLayout: true))
        XCTAssertTrue(
            SeatLayerPickerOptions(chrome: chrome, suiteRequests: true)
                .asksForSuites(readyMadeLayout: true)
        )
        // It is no question about the cart.
        XCTAssertTrue(
            SeatLayerPickerOptions(confirmSelection: false).asksForSuites(readyMadeLayout: true)
        )
    }

    func testAReadOnlyPickerNeverAsks() {
        let options = SeatLayerPickerOptions(readOnly: true, suiteRequests: true)
        XCTAssertFalse(options.asksForSuites(readyMadeLayout: true))
        XCTAssertNil(options.bridgeConfig["askForSuites"])

        let controller = pickerController()
        controller.takesSuiteAsks = false
        controller.accept(suiteAsk: asked())
        XCTAssertNil(controller.suiteRequest)

        controller.takesSuiteAsks = true
        controller.accept(suiteAsk: asked())
        XCTAssertNotNil(controller.suiteRequest)
        XCTAssertNil(seatLayerPickerAskedSuite(controller, options: options))
        XCTAssertNotNil(seatLayerPickerAskedSuite(controller, options: .init()))
    }

    // MARK: - Coming and going

    func testAPressShowsTheSuiteAndDismissingItGivesItBack() async throws {
        let transport = PickerPageTransport()
        let controller = pickerController(transport)
        controller.accept(suiteAsk: asked())
        XCTAssertEqual(controller.suiteRequest?.id, "suite-4")

        try await controller.dismissSuiteRequest()
        XCTAssertNil(controller.suiteRequest)
        var calls = await transport.calls
        XCTAssertEqual(calls, [given("id-A-3")])

        // Nothing is asked for, so there is nothing to give back.
        try await controller.dismissSuiteRequest()
        calls = await transport.calls
        XCTAssertEqual(calls.count, 1)
    }

    func testAnEventThatCannotBeReadLeavesTheCardThatIsUp() {
        let controller = pickerController()
        controller.accept(suiteAsk: asked())
        controller.accept(suiteAsk: asked(["id": "suite-5", "form": .null]))
        XCTAssertEqual(controller.suiteRequest?.id, "suite-4")
    }

    func testThePressThatTookTheCardDownDoesNotBringItBack() async throws {
        let controller = pickerController(PickerPageTransport(delayNanoseconds: 20_000_000))
        controller.accept(suiteAsk: asked())
        controller.leaveSuiteRequest()
        XCTAssertNil(controller.suiteRequest)

        // The page reports the same press on the suite it still has lit.
        controller.accept(suiteAsk: asked())
        XCTAssertNil(controller.suiteRequest)
        // Another suite was pressed: that one opens at once.
        controller.accept(suiteAsk: other())
        XCTAssertEqual(controller.suiteRequest?.id, "suite-5")

        // Once the page has answered, the first may be asked for again.
        for _ in 0..<250 where controller.suiteRequest?.id != "suite-4" {
            XCTAssertEqual(controller.suiteRequest?.id, "suite-5")
            try await Task.sleep(nanoseconds: 20_000_000)
            controller.accept(suiteAsk: asked())
        }
        XCTAssertEqual(controller.suiteRequest?.id, "suite-4")
    }

    func testAnotherPlaceTakesTheCardDownInTheSameGo() async throws {
        let transport = PickerPageTransport()
        let controller = pickerController(transport)
        controller.accept(snapshot: page(revision: 1, selected: ["id-Z-1"]))
        controller.accept(suiteAsk: asked())

        // The seat that was there before is no press.
        controller.accept(snapshot: page(revision: 2, selected: ["id-Z-1"]))
        XCTAssertNotNil(controller.suiteRequest)

        controller.accept(snapshot: page(revision: 3, selected: ["id-Z-1", "id-Z-2"]))
        XCTAssertNil(controller.suiteRequest)
        XCTAssertEqual(controller.snapshot?.selection.count, 2)
        try await settle()
        let calls = await transport.calls
        XCTAssertEqual(calls, [given("id-A-3")])
    }

    func testAStandingAreaAndASuiteMakeRoomForOneAnother() {
        let controller = pickerController()
        let area = GAArea(id: "ga-1", label: "Pit")
        controller.accept(suiteAsk: asked())
        controller.accept(generalAdmissionCandidate: area)
        XCTAssertNil(controller.suiteRequest)
        XCTAssertNotNil(controller.generalAdmissionCandidate)

        controller.accept(suiteAsk: other())
        XCTAssertEqual(controller.suiteRequest?.id, "suite-5")
        XCTAssertNil(controller.generalAdmissionCandidate)
    }

    func testAnotherSuiteReplacesTheFirstWithNoWordToThePage() async throws {
        let transport = PickerPageTransport()
        let controller = pickerController(transport)
        controller.accept(suiteAsk: asked())
        let first = controller.suiteForm
        first.name = "Dana"
        controller.suiteFormOpen = true

        controller.accept(suiteAsk: other())
        XCTAssertEqual(controller.suiteRequest?.id, "suite-5")
        XCTAssertFalse(controller.suiteFormOpen)
        XCTAssertFalse(controller.suiteForm === first)
        XCTAssertEqual(controller.suiteForm.name, "")
        try await settle()
        let calls = await transport.calls
        XCTAssertTrue(calls.isEmpty)
    }

    func testItGoesWithThePage() {
        let ends: [@MainActor (SeatLayerPickerController) -> Void] = [
            { $0.pageLost() },
            { $0.beginLoading() },
            { $0.markDestroyed() },
            { $0.fail(.transport("gone")) },
        ]
        for end in ends {
            let controller = pickerController()
            controller.accept(suiteAsk: asked())
            controller.suiteForm.name = "Dana"
            controller.suiteFormOpen = true
            end(controller)
            XCTAssertNil(controller.suiteRequest)
            XCTAssertFalse(controller.suiteFormOpen)
            XCTAssertEqual(controller.suiteForm.name, "")
        }
    }

    func testBackLeavesTheFormFirstAndThenTheCard() async throws {
        let transport = PickerPageTransport()
        let controller = pickerController(transport)
        controller.accept(snapshot: page(revision: 1, buyerView: "venue3d"))
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        controller.accept(suiteAsk: asked())
        controller.suiteForm.name = "Dana"
        controller.suiteFormOpen = true

        XCTAssertEqual(presentation.nextBackStep, .confirmation)
        await presentation.back()
        XCTAssertFalse(controller.suiteFormOpen)
        XCTAssertNotNil(controller.suiteRequest)
        XCTAssertEqual(controller.suiteForm.name, "Dana")

        XCTAssertEqual(presentation.nextBackStep, .confirmation)
        await presentation.back()
        XCTAssertNil(controller.suiteRequest)
        let calls = await transport.calls
        XCTAssertEqual(calls, [given("id-A-3")])
        XCTAssertEqual(presentation.nextBackStep, .venue)
    }

    // MARK: - Sending

    func testSendsWhatWasTypedAndSaysItWasSent() async throws {
        let transport = PickerPageTransport(answers: [
            seatLayerRequestSuiteCommand: ["sent": true],
        ])
        let controller = pickerController(transport)
        let haptics = PickerPageHaptics()
        controller.configureHaptics(enabled: true, adapter: haptics)
        controller.accept(suiteAsk: asked())
        let form = controller.suiteForm
        form.name = "  Dana Cole "
        form.email = "dana@example.com\n"
        form.message = " For a birthday "

        await form.send(through: controller, strings: strings)
        XCTAssertTrue(form.sent)
        XCTAssertFalse(form.sending)
        XCTAssertEqual(
            haptics.played,
            [SeatLayerPickerHaptics.strength(for: .seatConfirmed)]
        )
        // The card goes when the buyer has read it, not before.
        XCTAssertNotNil(controller.suiteRequest)

        // It is sent once.
        await form.send(through: controller, strings: strings)
        let calls = await transport.calls
        XCTAssertEqual(calls, [.init(name: seatLayerRequestSuiteCommand, payload: [
            "suiteId": "suite-4",
            "name": "Dana Cole",
            "email": "dana@example.com",
            "phone": "",
            "message": "For a birthday",
        ])])
    }

    func testSaysWhatIsWrongAndTypingTakesEachLineAway() async throws {
        let controller = pickerController(PickerPageTransport(answers: [
            seatLayerRequestSuiteCommand: [
                "sent": false,
                "fields": ["name": "Enter your name.", "email": "Enter an email address."],
            ],
        ]))
        controller.accept(suiteAsk: asked())
        let form = controller.suiteForm
        await form.send(through: controller, strings: strings)
        XCTAssertFalse(form.sent)
        XCTAssertEqual(form.answer?.nameText, "Enter your name.")

        form.mend(name: true)
        XCTAssertNil(form.answer?.nameText)
        XCTAssertEqual(form.answer?.emailText, "Enter an email address.")
        form.mend(email: true)
        XCTAssertNil(form.answer?.emailText)
    }

    func testOnePressIsSentAtATime() async throws {
        let transport = PickerPageTransport(
            answers: [seatLayerRequestSuiteCommand: ["sent": true]],
            delayNanoseconds: 50_000_000
        )
        let controller = pickerController(transport)
        controller.accept(suiteAsk: asked())
        let form = controller.suiteForm
        let strings = self.strings
        let first = Task { await form.send(through: controller, strings: strings) }
        await waitUntilSending(form)
        XCTAssertTrue(form.sending)
        await form.send(through: controller, strings: strings)
        await first.value
        let calls = await transport.calls
        XCTAssertEqual(calls.count, 1)
    }

    func testALostConnectionIsSaidInThePickersOwnWords() async throws {
        let controller = pickerController(PickerPageTransport(refusals: [
            seatLayerRequestSuiteCommand: .timeout(
                command: seatLayerRequestSuiteCommand,
                seconds: 15
            ),
        ]))
        controller.accept(suiteAsk: asked())
        let form = controller.suiteForm
        form.name = "Dana"
        await form.send(through: controller, strings: strings)
        XCTAssertFalse(form.sent)
        XCTAssertFalse(form.sending)
        XCTAssertEqual(form.answer?.messageText, strings.text(.checkConnection))
        XCTAssertEqual(form.name, "Dana")
        // It stands in the form, not in the picker's message as well.
        XCTAssertNil(controller.lastError)
    }

    func testAnAnswerForASuiteThatHasGoneIsDropped() async throws {
        let controller = pickerController(PickerPageTransport(
            answers: [seatLayerRequestSuiteCommand: ["sent": true]],
            delayNanoseconds: 50_000_000
        ))
        controller.accept(suiteAsk: asked())
        let form = controller.suiteForm
        let strings = self.strings
        let first = Task { await form.send(through: controller, strings: strings) }
        await waitUntilSending(form)
        controller.accept(suiteAsk: other())
        await first.value
        XCTAssertFalse(form.sent)
        XCTAssertFalse(controller.suiteForm.sent)
        XCTAssertEqual(controller.suiteRequest?.id, "suite-5")
    }

    func testSendingWithoutASuiteIsAnError() async {
        let transport = PickerPageTransport()
        let controller = pickerController(transport)
        do {
            try await controller.sendSuiteRequest(name: "Dana", email: "dana@example.com")
            XCTFail("There is no suite to ask for.")
        } catch {
            XCTAssertEqual((error as? SeatLayerError)?.code, BridgeErrorCode.badPayload)
        }
        let calls = await transport.calls
        XCTAssertTrue(calls.isEmpty)
    }
}
