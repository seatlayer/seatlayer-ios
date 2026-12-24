import Combine
import XCTest
@testable import SeatLayer

/// `screen-reader-map-v1`: the page's buttons over the map, for VoiceOver.
@MainActor
final class PickerMapReaderTests: XCTestCase {
    private var voiceOver = false
    private let switched = PassthroughSubject<Void, Never>()

    func testThePageIsToldThatVoiceOverIsOnAndOffAgain() async {
        let transport = PickerPageTransport()
        let controller = page(transport)
        voiceOver = true
        let reader = follow(controller)

        await until { controller.mapIsReadable }
        XCTAssertTrue(controller.supportsScreenReader)
        XCTAssertFalse(controller.mapIsOneElement(voiceOver: true))

        voiceOver = false
        switched.send()
        XCTAssertFalse(controller.mapIsOneElement(voiceOver: false))
        await sent(2, by: transport)
        XCTAssertFalse(controller.mapIsReadable)
        // Told on and off, and not a third time.
        switched.send()
        await rest()

        let calls = await transport.calls
        XCTAssertEqual(calls, [
            .init(name: "picker.setScreenReader", payload: ["on": true]),
            .init(name: "picker.setScreenReader", payload: ["on": false]),
        ])
        withExtendedLifetime(reader) {}
    }

    func testAPageThatWasNeverToldOfOneIsSentNothing() async {
        let transport = PickerPageTransport()
        let controller = page(transport)
        let reader = follow(controller)
        await rest()

        let calls = await transport.calls
        XCTAssertTrue(calls.isEmpty)
        XCTAssertFalse(controller.mapIsOneElement(voiceOver: false))
        withExtendedLifetime(reader) {}
    }

    func testAnEarlierPageIsSentNothingAndItsMapIsOneElement() async throws {
        let transport = PickerPageTransport()
        let controller = PickerPage.controller(transport: transport, capabilities: [])
        voiceOver = true
        let reader = follow(controller)
        try await controller.setScreenReaderEnabled(true)
        await rest()

        let calls = await transport.calls
        XCTAssertTrue(calls.isEmpty)
        XCTAssertFalse(controller.supportsScreenReader)
        XCTAssertTrue(controller.mapIsOneElement(voiceOver: true))
        withExtendedLifetime(reader) {}
    }

    func testAMapWhoseButtonsDidNotComeStaysOneElementAndSaysNothingToTheApp() async {
        let transport = PickerPageTransport(refusals: [
            "picker.setScreenReader": .transport("no answer"),
        ])
        let controller = page(transport)
        voiceOver = true
        let reader = follow(controller)
        await sent(1, by: transport)
        await rest()

        XCTAssertFalse(controller.mapIsReadable)
        XCTAssertTrue(controller.mapIsOneElement(voiceOver: true))
        XCTAssertNil(controller.lastError)
        withExtendedLifetime(reader) {}
    }

    func testAPageLoadedAgainIsToldAgain() async {
        let transport = PickerPageTransport()
        let controller = page(transport)
        voiceOver = true
        let reader = follow(controller)
        await until { controller.mapIsReadable }

        controller.phase = .loading
        XCTAssertFalse(controller.mapIsReadable)
        controller.phase = .ready(ReadyInfo(["protocol": 2, "mode": "live", "transport": "ios"]))
        await until { controller.mapIsReadable }

        let calls = await transport.calls
        XCTAssertEqual(calls.map(\.payload), [["on": true], ["on": true]])
        withExtendedLifetime(reader) {}
    }

    func testThreeDIsOneElementAndTheViewFromASeatStaysOpen() async throws {
        let controller = page(PickerPageTransport())
        try await controller.setScreenReaderEnabled(true)
        XCTAssertTrue(controller.mapIsReadable)

        controller.accept(snapshot: PickerPage.snapshot(
            revision: 2,
            additions: ["map": ["rung": "zones", "buyerView": "venue3d"]]
        ))
        XCTAssertEqual(controller.snapshot?.map.isVenue3D, true)
        XCTAssertFalse(controller.mapIsReadable)
        XCTAssertTrue(controller.mapIsOneElement(voiceOver: true))

        controller.seatView = decodeSeatLayerSeatView(["title": "View from T22-2"])
        XCTAssertFalse(controller.mapIsReadable)
        XCTAssertFalse(controller.mapIsOneElement(voiceOver: true))
    }

    func testTheOneElementIsNamedAfterTheVenue() throws {
        let strings = SeatLayerPickerStrings(localeIdentifier: "en")
        let snapshot = try XCTUnwrap(decodeSeatLayerPickerSnapshot(PickerPage.snapshot(revision: 1)))
        XCTAssertEqual(
            SeatLayerPickerMapWords(strings: strings, event: snapshot.event).name,
            "Night at the Grand seat map"
        )
        let unnamed = SeatLayerPickerMapWords(strings: strings, event: nil)
        XCTAssertEqual(unnamed.name, "seat map")
        XCTAssertTrue(unnamed.hint.hasPrefix("Seats are picked with the controls around the map"))
    }

    // MARK: - The page

    private func page(_ transport: PickerPageTransport) -> SeatLayerPickerController {
        PickerPage.controller(
            transport: transport,
            capabilities: ["screen-reader-map-v1"],
            commands: ["picker.setScreenReader"]
        )
    }

    private func follow(_ controller: SeatLayerPickerController) -> SeatLayerPickerMapReader {
        SeatLayerPickerMapReader(
            controller: controller,
            changes: switched.eraseToAnyPublisher(),
            isOn: { [unowned self] in self.voiceOver }
        )
    }

    private func until(_ condition: () -> Bool, line: UInt = #line) async {
        let end = Date().addingTimeInterval(5)
        while !condition(), Date() < end { await wait(0.005) }
        XCTAssertTrue(condition(), line: line)
    }

    private func sent(_ count: Int, by transport: PickerPageTransport, line: UInt = #line) async {
        let end = Date().addingTimeInterval(5)
        var calls = await transport.calls.count
        while calls < count, Date() < end {
            await wait(0.005)
            calls = await transport.calls.count
        }
        XCTAssertEqual(calls, count, line: line)
    }

    /// Long enough for a command that should not be sent.
    private func rest() async { await wait(0.1) }

    private func wait(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
