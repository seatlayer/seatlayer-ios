import XCTest
@testable import SeatLayer

/// `controller.retry()`: one press puts one new page in the place of the old.
@MainActor
final class PickerRetryTests: XCTestCase {
    func testAPressAfterAFailureLoadsThePageOnce() {
        let (controller, host) = opened()
        controller.fail(Self.offline)

        controller.retry()
        XCTAssertEqual(host.pages, 1)
        XCTAssertEqual(controller.phase, .loading)
        XCTAssertNil(controller.lastError)

        // The second of two quick presses, before the new page has begun and after.
        controller.retry()
        controller.beginLoading()
        controller.retry()
        XCTAssertEqual(host.pages, 1)
    }

    func testANewPageThatFailsCanBeLoadedAgain() {
        let (controller, host) = opened()
        for press in 1...3 {
            controller.fail(Self.offline)
            controller.retry()
            controller.beginLoading()
            XCTAssertEqual(host.pages, press)
        }
    }

    func testAReadyPageWhoseVenueDidNotLoadIsLoadedAgain() {
        let (controller, host) = opened()
        ready(controller)
        controller.chartLoadFailure = "chart_unreachable"

        controller.retry()
        XCTAssertEqual(host.pages, 1)
        XCTAssertEqual(controller.phase, .loading)
        XCTAssertFalse(controller.isReady)
    }

    /// Access can be refused while the page still loads, and its panel offers
    /// the same way out.
    func testAnAccessPanelOverALoadingPageLoadsItOnce() {
        let (controller, host) = opened()
        controller.beginLoading()
        controller.accept(accessUnavailable: Self.paused)

        controller.retry()
        controller.retry()
        XCTAssertEqual(host.pages, 1)
        XCTAssertNil(controller.accessPanelReason)
    }

    func testNothingIsLoadedWithoutAMapOrBeforeItsFirstLoad() {
        let controller = SeatLayerPickerController()
        controller.fail(Self.offline)
        controller.retry()
        XCTAssertEqual(controller.phase, .failed(Self.offline))

        let (unopened, host) = (SeatLayerPickerController(), PageHostSpy())
        unopened.open(on: host)
        unopened.retry()
        XCTAssertEqual(unopened.phase, .idle)
        unopened.beginLoading()
        unopened.markDestroyed()
        unopened.retry()
        XCTAssertEqual(unopened.phase, .destroyed)
        XCTAssertEqual(host.pages, 0)
    }

    /// SwiftUI makes the new map before it takes the old one down.
    func testTheMapThatCameLastIsTheOneLoadedAgain() {
        let (controller, old) = opened()
        let new = PageHostSpy()
        controller.open(on: new)
        controller.close(on: old)
        controller.fail(Self.offline)

        controller.retry()
        XCTAssertEqual(old.pages, 0)
        XCTAssertEqual(new.pages, 1)

        controller.close(on: new)
        controller.fail(Self.offline)
        controller.retry()
        XCTAssertEqual(new.pages, 1)
    }

    // MARK: - What the new page is told

    /// A first page that failed never took the theme, and the new one has it.
    func testTheNewPageGetsTheThemeTheMapWasGiven() async throws {
        let (controller, _) = opened()
        controller.themeRequest = (.dark, nil)
        controller.beginLoading()
        controller.fail(Self.offline)

        controller.retry()
        controller.beginLoading()
        let transport = RetryTransportSpy()
        ready(controller, transport: transport, commands: ["picker.setThemeMode"])

        let sent = try await waitForCall("picker.setThemeMode", on: transport)
        XCTAssertEqual(sent?["mode"]?.stringValue, "dark")
    }

    /// The first page takes the app's hold up as it starts. A later one is asked
    /// for it once it is ready: a page that cannot take it up fails to start.
    func testTheHoldOfTheOldPageIsTakenUpByTheNewOne() async throws {
        let (controller, host) = opened()
        controller.initialHoldId = "hold-from-app"
        ready(controller, holdActive: true)

        controller.retry()
        XCTAssertEqual(host.pages, 1)
        XCTAssertTrue(controller.initialHoldSpent)
        XCTAssertEqual(controller.holdToResumeAfterReload, "hold-from-app")

        // The new page fails, and the hold is still owed to the one after it.
        controller.beginLoading()
        controller.fail(Self.offline)
        controller.retry()
        controller.beginLoading()
        let transport = RetryTransportSpy()
        ready(controller, transport: transport, commands: ["picker.resumeHold"])
        let sent = try await waitForCall("picker.resumeHold", on: transport)
        XCTAssertEqual(sent?["holdId"]?.stringValue, "hold-from-app")
    }

    func testAPageThatNeverCameToTheHoldLeavesItToTheNext() {
        let (controller, _) = opened()
        controller.initialHoldId = "hold-from-app"
        controller.beginLoading()
        controller.fail(Self.offline)
        controller.retry()
        XCTAssertFalse(controller.initialHoldSpent)

        // Ready, but the venue and what is held in it did not load.
        controller.beginLoading()
        ready(controller)
        controller.chartLoadFailure = "chart_unreachable"
        controller.retry()
        XCTAssertFalse(controller.initialHoldSpent)

        // The buyer let it go on a page that worked.
        controller.beginLoading()
        ready(controller)
        controller.fail(Self.offline)
        controller.retry()
        XCTAssertTrue(controller.initialHoldSpent)
        XCTAssertNil(controller.holdToResumeAfterReload)
    }

    // MARK: - The access panel

    func testTheReasonStandsUntilAccessWorksAgain() async throws {
        let (controller, _) = opened()
        let transport = RetryTransportSpy(responses: ["refreshAccess": ["refreshed": false]])
        ready(controller, transport: transport, commands: ["refreshAccess"])
        XCTAssertNil(controller.accessPanelReason)

        controller.accept(accessExpired: .init(reason: .expired, code: nil, refreshed: true))
        XCTAssertNil(controller.accessPanelReason, "a renewal that worked is nothing to say")
        controller.accept(accessExpired: .init(reason: .expired, code: nil, refreshed: false))
        XCTAssertEqual(controller.accessPanelReason, .expired)

        let refused = try await controller.refreshAccess()
        XCTAssertFalse(refused)
        XCTAssertEqual(controller.accessPanelReason, .expired)

        await transport.answer("refreshAccess", ["refreshed": true])
        let renewed = try await controller.refreshAccess()
        XCTAssertTrue(renewed)
        XCTAssertNil(controller.accessPanelReason)
    }

    func testANewPageStartsWithoutTheOldOnesReason() {
        let steps: [(SeatLayerPickerController) -> Void] = [
            { $0.beginLoading() },
            { $0.retry() },
            { $0.markDestroyed() },
        ]
        for step in steps {
            let (controller, _) = opened()
            ready(controller)
            controller.accept(accessUnavailable: Self.paused)
            XCTAssertEqual(controller.accessPanelReason, .paused)
            step(controller)
            XCTAssertNil(controller.accessPanelReason)
        }
    }

    // MARK: - Harness

    /// The controller does not keep its map alive.
    private var hosts: [PageHostSpy] = []

    private static let offline = SeatLayerError.transport("Nothing answered.")
    private static let paused = BuyerAccessUnavailableEvent(
        reason: .paused, code: nil, status: nil, retryable: true
    )

    private func opened() -> (SeatLayerPickerController, PageHostSpy) {
        let controller = SeatLayerPickerController()
        let host = PageHostSpy()
        hosts.append(host)
        controller.open(on: host)
        return (controller, host)
    }

    private func ready(
        _ controller: SeatLayerPickerController,
        transport: RetryTransportSpy = RetryTransportSpy(),
        commands: [String] = [],
        holdActive: Bool = false
    ) {
        controller.connect(transport: transport, bundleInfo: BundleInfo([
            "bundle": "1.7.18",
            "protocol": ["min": 2, "max": 2],
            "capabilities": .array([]),
            "commands": .array(commands.map(JSONValue.string)),
            "events": .array(["picker.snapshot"]),
        ]))
        controller.markReady(
            ReadyInfo([
                "protocol": 2,
                "mode": "live",
                "transport": "ios",
                "chart": ["event": "ev_picker"],
            ]),
            payload: [
                "schema": .string(seatLayerPickerSnapshotSchema),
                "sessionId": "session-1",
                "revision": 1,
                "hold": ["active": .bool(holdActive), "owner": "host"],
                "event": ["key": "ev_picker", "name": "Opening Night", "currency": "EUR"],
            ]
        )
    }

    private func waitForCall(
        _ name: String,
        on transport: RetryTransportSpy
    ) async throws -> JSONValue? {
        for _ in 0..<50 {
            if let payload = await transport.calls[name] { return payload }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        return nil
    }
}

@MainActor
private final class PageHostSpy: SeatLayerPickerPageHost {
    private(set) var pages = 0

    func replacePage() { pages += 1 }
}

private actor RetryTransportSpy: SeatLayerPickerCommandTransport {
    private(set) var calls: [String: JSONValue] = [:]
    private var responses: [String: JSONValue]

    init(responses: [String: JSONValue] = [:]) {
        self.responses = responses
    }

    func answer(_ name: String, _ response: JSONValue) {
        responses[name] = response
    }

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        calls[name] = payload ?? .object([:])
        return responses[name] ?? .object([:])
    }
}
