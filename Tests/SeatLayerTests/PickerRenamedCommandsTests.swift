import XCTest
@testable import SeatLayer

/// A command that got a better name asks the page for the same thing under both.
@MainActor
final class PickerRenamedCommandsTests: XCTestCase {
    func testEveryNewNameSendsItsCommand() async throws {
        let page = RecordingPage()
        let controller = readyController(page)

        _ = try await controller.removeObject("A-1")
        _ = try await controller.setLimitedViewHidden(true)
        _ = try await controller.set3DNavigationMode("pan")
        try await controller.setMapInteractionEnabled(false)
        _ = try await controller.setGeneralAdmissionQuantity(
            areaId: "floor", quantity: 2, tierId: "adult", ttlMs: 60_000
        )
        _ = try await controller.rejectCheckoutHandoff(handoff())

        let calls = await page.calls
        XCTAssertEqual(calls, Self.expected)
    }

    @available(*, deprecated)
    func testEveryOldNameStillSendsTheSameCommand() async throws {
        let page = RecordingPage()
        let controller = readyController(page)

        _ = try await controller.removeCartLine(label: "A-1")
        _ = try await controller.setLimitedViewFilter(true)
        _ = try await controller.setVenue3DNavigationMode("pan")
        try await controller.setInteractionEnabled(false)
        _ = try await controller.holdGeneralAdmission(
            areaId: "floor", quantity: 2, tierId: "adult", ttlMs: 60_000
        )
        _ = try await controller.rejectHandoff("hold-1")

        let calls = await page.calls
        XCTAssertEqual(calls, Self.expected)
    }

    @available(*, deprecated)
    func testTheDockBarAnswersToBothNames() {
        XCTAssertFalse(SeatLayerPickerChromeOptions().dock)
        XCTAssertEqual(
            SeatLayerPickerChromeOptions(zoom: false, dock: true, sectionNavigator: true),
            SeatLayerPickerChromeOptions(zoom: false, showDockBar: true, sectionNavigator: true)
        )
        var chrome = SeatLayerPickerChromeOptions()
        chrome.dock = true
        XCTAssertTrue(chrome.showDockBar)
        chrome.showDockBar = false
        XCTAssertFalse(chrome.dock)
    }

    // MARK: - Fixtures

    private static let expected: [RecordingPage.Call] = [
        .init(name: "picker.removeCartLine", payload: ["label": "A-1"]),
        .init(name: "picker.setLimitedViewFilter", payload: ["on": true]),
        .init(name: "picker.setVenue3DNavigationMode", payload: ["mode": "pan"]),
        .init(name: "picker.setInteractionEnabled", payload: ["enabled": false]),
        .init(name: "picker.holdGA", payload: [
            "areaId": "floor", "qty": 2, "tierId": "adult", "ttlMs": 60_000,
        ]),
        .init(name: "picker.rejectHandoff", payload: ["holdId": "hold-1"]),
    ]

    private func handoff() -> SeatLayerPickerCheckoutHandoff {
        SeatLayerPickerCheckoutHandoff(
            holdId: "hold-1",
            expiresAt: 0,
            currency: "EUR",
            lineItems: [],
            total: 0
        )
    }

    private func readyController(_ page: RecordingPage) -> SeatLayerPickerController {
        let controller = SeatLayerPickerController(
            transport: page,
            bundleInfo: BundleInfo([
                "bundle": "1.7.19",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(["venue-3d-controls-v1"]),
                "commands": .array(Self.expected.map { .string($0.name) }),
                "events": .array(["picker.snapshot"]),
            ]),
            revisionWaitNanoseconds: 1_000_000
        )
        controller.markReady(
            ReadyInfo([
                "protocol": 2,
                "mode": "live",
                "transport": "ios",
                "chart": ["event": "ev_picker"],
            ]),
            payload: nil
        )
        return controller
    }
}

private actor RecordingPage: SeatLayerPickerCommandTransport {
    struct Call: Sendable, Equatable {
        let name: String
        let payload: JSONValue?
    }

    private(set) var calls: [Call] = []

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        calls.append(Call(name: name, payload: payload))
        return .object([:])
    }
}
