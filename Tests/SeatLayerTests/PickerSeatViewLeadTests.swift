import XCTest
@testable import SeatLayer

/// A seat's card opens with what that seat sees: the venue's own photograph, or
/// else the picture the page draws, over the map and over the 3D venue.
@MainActor
final class PickerSeatViewLeadTests: XCTestCase {
    private typealias Source = SeatLayerPickerSeatViewSource

    private let drawn = Data([0xFF, 0xD8, 0xFF, 0xE0])
    private let reference = "/pub/events/ev_demo/assets/seat-a1.jpg"

    private let drawsOnMap: JSONValue = ["seatView": true, "venue3d": true, "seatStillOnMap": true]

    private var dataURL: String { "data:image/jpeg;base64," + drawn.base64EncodedString() }

    // MARK: - The page draws it

    func testTheCardAsksThePageForTheViewOnce() async throws {
        let page = SeatViewPage(image: .string(dataURL))
        let picker = try picker(on: page)
        let source = try XCTUnwrap(picker.source)
        XCTAssertEqual(source, .still(seatId: "seat-a-1"))
        XCTAssertNil(picker.image)

        await picker.load()
        await picker.load()

        XCTAssertEqual(picker.image, drawn)
        XCTAssertEqual(picker.source, source, "the frame stays where it was")
        let calls = await page.calls
        XCTAssertEqual(calls, [.init(name: "picker.seatStill", payload: ["seatId": "seat-a-1"])])
    }

    /// Back over the venue the picture is there again, and nobody draws it anew.
    func testThePictureLeavesAtTheSeatAndIsThereOnTheWayBack() async throws {
        let page = SeatViewPage(image: .string(dataURL))
        let picker = try picker(on: page)
        await picker.load()

        picker.controller.accept(snapshot: snapshot(revision: 2, target: "seat-a-1"))
        XCTAssertNil(picker.source)

        // The panorama takes the card away for as long as it is open.
        picker.controller.seatView = decodeSeatLayerSeatView(["seatId": "seat-a-1", "title": "View"])
        XCTAssertNil(picker.question)
        picker.controller.seatView = nil

        picker.controller.accept(snapshot: snapshot(revision: 3))
        XCTAssertNotNil(picker.question)
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"))
        XCTAssertEqual(picker.image, drawn)
        await picker.load()
        let calls = await page.calls
        XCTAssertEqual(calls.count, 1)
    }

    /// The buyer at another seat is still not at this one.
    func testAViewFromAnotherSeatKeepsThePicture() throws {
        let picker = try picker(on: SeatViewPage(), snapshot(target: "seat-b-7"))
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"))
    }

    func testAViewThatCanNotBeDrawnLeavesNoFrameAndNoError() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "boom", message: "No picture."))
        for page in [
            SeatViewPage(image: .null),
            SeatViewPage(image: "data:image/jpeg;base64,"),
            SeatViewPage(refusal: refusal),
        ] {
            let picker = try picker(on: page)
            await picker.load()
            XCTAssertNil(picker.source)
            XCTAssertNotNil(picker.question, "the card stays")
            XCTAssertNil(picker.controller.lastError)
            XCTAssertNil(picker.controller.lastFailure)
            XCTAssertNil(picker.presentation.lastActionError)
        }
    }

    func testAPageThatDrawsNoneIsAskedForNone() async throws {
        let page = SeatViewPage(image: .string(dataURL))
        let picker = try picker(on: page, without: "seat-still-3d-v1")
        XCTAssertNil(picker.source)
        XCTAssertFalse(picker.controller.supportsSeatStill)
        let still = await picker.controller.seatStill("seat-a-1")
        XCTAssertNil(still)
        let calls = await page.calls
        XCTAssertEqual(calls, [])
    }

    // MARK: - The venue's own photograph

    func testTheVenuesOwnPhotographComesFirst() async throws {
        let page = SeatViewPage(image: .string(dataURL))
        let photograph = Data([1, 2, 3])
        let picker = try picker(on: page, snapshot(photograph: reference), loader: loader { photograph })
        XCTAssertEqual(picker.source, .photograph(reference: reference))
        await picker.load()
        XCTAssertEqual(picker.image, photograph)
        let calls = await page.calls
        XCTAssertEqual(calls, [])
    }

    func testWithoutItsPhotographTheDrawnViewTakesThePlace() async throws {
        let page = SeatViewPage(image: .string(dataURL))
        let picker = try picker(
            on: page,
            snapshot(photograph: reference),
            loader: loader { throw SeatLayerAssetUnavailable() }
        )
        await picker.load()
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"))
        XCTAssertNil(picker.image)
        await picker.load()
        XCTAssertEqual(picker.image, drawn)
    }

    /// No request can be made for it, so no frame waits for one.
    func testAPhotographNobodyCanAskForCountsAsNone() throws {
        let picker = try picker(
            on: SeatViewPage(),
            snapshot(photograph: reference),
            loader: SeatLayerBuyerAssetLoader(eventKey: "")
        )
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"))
    }

    func testAPageThatDoesNotNameItsPhotographsHasNone() throws {
        let picker = try picker(
            on: SeatViewPage(),
            snapshot(photograph: reference),
            without: seatLayerSeatViewThumbnailCapability,
            loader: loader { Data([1]) }
        )
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"))
    }

    // MARK: - Where the card has none

    /// A whole suite is not one seat's view. Over the map it has the photograph
    /// the venue took there.
    func testASuiteHasNoDrawnPicture() throws {
        let photographs = loader { Data([1]) }
        let venue = try picker(
            on: SeatViewPage(), snapshot(photograph: reference, suite: true), loader: photographs
        )
        XCTAssertNotNil(venue.controller.snapshot?.suite(of: try XCTUnwrap(venue.question?.seat)))
        XCTAssertNil(venue.source)

        let map = try picker(
            on: SeatViewPage(),
            snapshot(view: "map", photograph: reference, suite: true, features: drawsOnMap),
            loader: photographs
        )
        XCTAssertEqual(map.source, .photograph(reference: reference))
        let bare = try picker(
            on: SeatViewPage(), snapshot(view: "map", suite: true, features: drawsOnMap)
        )
        XCTAssertNil(bare.source)
    }

    func testAnEventOrAnAppWithoutTheViewsHasNoPicture() throws {
        XCTAssertNil(try picker(on: SeatViewPage(), snapshot(features: ["venue3d": true])).source)
        XCTAssertNil(try picker(on: SeatViewPage(), snapshot(features: ["seatView": true])).source)
        XCTAssertNil(try picker(on: SeatViewPage(), options: { $0.enableSeatView = false }).source)
        XCTAssertNil(try picker(on: SeatViewPage(), options: { $0.enable3D = false }).source)
        // A photograph opens without the scene's help.
        let photograph = try picker(
            on: SeatViewPage(),
            snapshot(photograph: reference),
            loader: loader { Data([1]) },
            options: { $0.enable3D = false }
        )
        XCTAssertEqual(photograph.source, .photograph(reference: reference))
    }

    // MARK: - Over the map

    func testTheMapsCardOpensWithTheVenuesPhotograph() async throws {
        let page = SeatViewPage(image: .string(dataURL))
        let photograph = Data([1, 2, 3])
        let picker = try picker(
            on: page,
            snapshot(view: "map", photograph: reference),
            loader: loader { photograph }
        )
        XCTAssertEqual(picker.source, .photograph(reference: reference))
        await picker.load()
        XCTAssertEqual(picker.image, photograph)
        let calls = await page.calls
        XCTAssertEqual(calls, [])
    }

    func testTheMapsCardOpensWithThePictureThePageDraws() async throws {
        let page = SeatViewPage(image: .string(dataURL))
        let picker = try picker(on: page, snapshot(view: "map", features: drawsOnMap))
        XCTAssertTrue(picker.controller.supportsSeatStillOnMap)
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"))
        await picker.load()
        XCTAssertEqual(picker.image, drawn)
        let calls = await page.calls
        XCTAssertEqual(calls, [.init(name: "picker.seatStill", payload: ["seatId": "seat-a-1"])])
    }

    /// The page can, and this event or this phone can not: both are asked.
    func testOverTheMapBothThePageAndTheEventHaveToSaySo() throws {
        let page = SeatViewPage(image: .string(dataURL))
        let event = try picker(on: page, snapshot(view: "map"))
        XCTAssertFalse(event.controller.supportsSeatStillOnMap)
        XCTAssertNil(event.source)
        let old = try picker(
            on: page, snapshot(view: "map", features: drawsOnMap), without: "seat-still-map-v1"
        )
        XCTAssertFalse(old.controller.supportsSeatStillOnMap)
        XCTAssertNil(old.source)
        // The scene does not ask for either.
        XCTAssertEqual(
            try picker(on: page, without: "seat-still-map-v1").source, .still(seatId: "seat-a-1")
        )
    }

    func testAnAppCanLeaveTheViewOut() throws {
        for view in ["map", "venue3d"] {
            let picker = try picker(
                on: SeatViewPage(),
                snapshot(view: view, photograph: reference, features: drawsOnMap),
                loader: loader { Data([1]) },
                options: { $0.seatCard.showView = false }
            )
            XCTAssertNotNil(picker.question)
            XCTAssertNil(picker.source)
        }
    }

    // MARK: - One question, one picture

    /// A seat in the cart pressed again is asked about with its view too.
    func testTheQuestionToRemoveASeatHasThePicture() throws {
        let picker = try picker(on: SeatViewPage(), options: { $0.confirmSelection = false })
        XCTAssertNil(picker.question)
        picker.presentation.askAboutRemoving(try XCTUnwrap(picker.controller.snapshot?.selection.first))
        XCTAssertEqual(picker.question?.question, .remove)
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"))
    }

    func testANewQuestionStartsAnew() async throws {
        let picker = try picker(on: SeatViewPage(image: .null), options: { $0.confirmSelection = false })
        let seat = try XCTUnwrap(picker.controller.snapshot?.selection.first)
        picker.presentation.askAboutRemoving(seat)
        await picker.load()
        let first = picker.presentation.seatViewPicture
        XCTAssertNil(picker.source)

        picker.presentation.dismissCandidate()
        XCTAssertTrue(picker.presentation.seatViewPicture === first, "the card on its way out keeps it")
        picker.presentation.askAboutRemoving(seat)
        XCTAssertFalse(picker.presentation.seatViewPicture === first)
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"), "it is asked for again")
    }

    func testAnAnswerForACardThatIsGoneIsDropped() async throws {
        let page = SeatViewPage(image: .string(dataURL), holdsStills: true)
        let picker = try picker(on: page)
        let card = Task { await picker.load() }
        await page.waitForStill()
        card.cancel()
        await page.releaseStills()
        await card.value
        XCTAssertNil(picker.image)
        XCTAssertEqual(picker.source, .still(seatId: "seat-a-1"), "not a picture that did not come")
    }

    /// Neither waits for the other.
    func testThePictureStandsInNoQueue() async throws {
        let page = SeatViewPage(image: .string(dataURL), holdsStills: true)
        let picker = try picker(on: page)
        let card = Task { await picker.load() }
        await page.waitForStill()
        XCTAssertFalse(picker.presentation.actionInFlight)
        _ = try await picker.controller.setBuyerView("venue3d", flyToSeatId: "seat-a-1")
        let calls = await page.calls
        XCTAssertEqual(calls.map(\.name), ["picker.seatStill", "picker.setBuyerView"])
        await page.releaseStills()
        await card.value
        XCTAssertEqual(picker.image, drawn)
    }

    // MARK: - A card of the app's own

    func testALayoutOfItsOwnAsksForTheViewItself() async throws {
        let page = SeatViewPage(image: .string(dataURL))
        let controller = try picker(on: page).controller
        XCTAssertTrue(controller.supportsSeatStill)
        let still = await controller.seatStill("seat-b-2", width: 480)
        XCTAssertEqual(still, drawn)
        let calls = await page.calls
        XCTAssertEqual(calls, [
            .init(name: "picker.seatStill", payload: ["seatId": "seat-b-2", "width": 480]),
        ])
    }

    func testOnlyAPictureIsAPicture() {
        XCTAssertEqual(seatLayerImageBytes(dataURL: dataURL), drawn)
        XCTAssertEqual(seatLayerImageBytes(dataURL: "data:image/png;base64,AQI="), Data([1, 2]))
        for other in [
            nil, "", "data:image/jpeg;base64", "data:image/jpeg;base64,", "data:image/jpeg;base64,%%",
            "data:image/svg+xml,<svg/>", "data:text/html;base64,AQI=", "https://example.test/a.jpg",
        ] {
            XCTAssertNil(seatLayerImageBytes(dataURL: other), other ?? "nil")
        }
    }

    // MARK: - Harness

    /// The picker with the buyer's question up, and what its card would do.
    @MainActor
    private struct Picker {
        let controller: SeatLayerPickerController
        let presentation: SeatLayerPickerPresentationModel
        let loader: SeatLayerBuyerAssetLoader

        var question: Question? {
            guard controller.seatView?.hasContent != true,
                  let seat = presentation.pendingSeat ?? presentation.candidateSeat else { return nil }
            return .init(seat: seat, question: presentation.cardIntent)
        }

        var source: Source? {
            guard let seat = question?.seat else { return nil }
            return controller.seatViewSource(
                for: seat,
                options: presentation.options,
                loader: loader,
                missed: presentation.seatViewPicture.missed
            )
        }

        var image: Data? {
            source.flatMap { presentation.seatViewPicture.image(from: $0)?.bytes }
        }

        /// What the picture's frame does each time it comes on the screen.
        func load() async {
            guard let source else { return }
            await presentation.seatViewPicture.load(source, controller: controller, loader: loader)
        }
    }

    private struct Question {
        let seat: SelectedSeat
        let question: SeatLayerPickerCardIntent
    }

    private func picker(
        on page: SeatViewPage,
        _ snapshot: JSONValue? = nil,
        without missing: String? = nil,
        loader: SeatLayerBuyerAssetLoader? = nil,
        options change: (inout SeatLayerPickerOptions) -> Void = { _ in }
    ) throws -> Picker {
        var options = SeatLayerPickerOptions()
        options.confirmSelection = true
        change(&options)
        let controller = PickerPage.controller(
            transport: page,
            capabilities: [
                "native-seat-view-chrome-v1",
                "seat-view-v1",
                "venue-3d-v1",
                seatLayerSeatViewThumbnailCapability,
                "seat-still-3d-v1",
                "seat-still-map-v1",
            ].filter { $0 != missing },
            commands: ["picker.openSeatView", "picker.setBuyerView", "picker.seatStill"]
        )
        let presentation = SeatLayerPickerPresentationModel(controller: controller, options: options)
        controller.accept(snapshot: snapshot ?? self.snapshot())
        XCTAssertNotNil(controller.snapshot)
        return Picker(
            controller: controller,
            presentation: presentation,
            loader: loader ?? SeatLayerBuyerAssetLoader(eventKey: "ev_demo")
        )
    }

    private func loader(_ answer: @escaping @Sendable () throws -> Data) -> SeatLayerBuyerAssetLoader {
        SeatLayerBuyerAssetLoader(
            eventKey: "ev_demo",
            token: BuyerAccessToken(token: "abc"),
            fetch: { _, _ in try answer() }
        )
    }

    /// The buyer over the 3D venue, at the place of `target` when it is given.
    private func snapshot(
        revision: Int = 1,
        view: String = "venue3d",
        target: String? = nil,
        photograph: String? = nil,
        suite: Bool = false,
        features: JSONValue = ["seatView": true, "venue3d": true]
    ) -> JSONValue {
        var seat: [String: JSONValue] = [
            "id": "seat-a-1",
            "label": "A-1",
            "objectId": "row-a",
            "objectType": "seat",
            "sectionLabel": "Gallery",
            "rowLabel": "A",
            "seatNumber": "1",
            "categoryKey": "standard",
            "currency": "EUR",
            "price": 25,
        ]
        if let photograph { seat["seatViewThumb"] = ["reference": .string(photograph), "kind": "real"] }
        if suite { seat["suite"] = ["id": "suite-1", "name": "Suite 1", "seats": 1] }
        var additions: [String: JSONValue] = [
            "features": features,
            "map": [
                "rung": "seats",
                "buyerView": .string(view),
                "view3dTargetSeatId": target.map(JSONValue.string) ?? .null,
            ],
            "catalog": ["categories": [["key": "standard", "label": "Standard", "price": 25]]],
            "selection": ["seats": [.object(seat)]],
        ]
        if suite {
            additions["suites"] = [[
                "id": "suite-1", "name": "Suite 1", "guests": 1, "price": 25, "currency": "EUR",
                "labels": ["A-1"], "seatIds": ["seat-a-1"],
            ]]
        }
        return PickerPage.snapshot(revision: revision, additions: additions)
    }
}

/// A page that draws the view from a seat, or holds its answer back.
private actor SeatViewPage: SeatLayerPickerCommandTransport {
    private(set) var calls: [PickerPageTransport.Call] = []
    private let image: JSONValue
    private let refusal: SeatLayerError?
    private var holdsStills: Bool
    private var held: [CheckedContinuation<Void, Never>] = []

    init(image: JSONValue = .null, refusal: SeatLayerError? = nil, holdsStills: Bool = false) {
        self.image = image
        self.refusal = refusal
        self.holdsStills = holdsStills
    }

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        calls.append(.init(name: name, payload: payload))
        guard name == "picker.seatStill" else { return .object([:]) }
        if holdsStills { await withCheckedContinuation { held.append($0) } }
        if let refusal { throw refusal }
        return ["image": image]
    }

    func waitForStill() async {
        while held.isEmpty { await Task.yield() }
    }

    func releaseStills() {
        holdsStills = false
        held.forEach { $0.resume() }
        held = []
    }
}
