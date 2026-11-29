import CoreGraphics
import XCTest
@testable import SeatLayer

/// `picker.focusPoint`: where the focused seat is on screen, every camera
/// frame, on a runtime with `seat-focus-point-v1`. The glass behind the seat
/// card cuts its hole there, because the page moves its map without building a
/// snapshot and `screenPoint` can only say where the seat was.
@MainActor
final class PickerFocusPointTests: XCTestCase {
    func testTheDecoderReadsThePointForTheSeatItNames() {
        XCTAssertEqual(
            seatLayerFocusPoint(["seatId": "s1", "x": 10, "y": .double(20.5)], for: "s1"),
            CGPoint(x: 10, y: 20.5)
        )
    }

    func testTheDecoderRefusesAnotherSeatAndAnythingButAWholePoint() {
        let payloads: [JSONValue?] = [
            ["seatId": "s2", "x": 10, "y": 20],
            ["x": 10, "y": 20],
            ["seatId": "s1", "y": 20],
            ["seatId": "s1", "x": .double(.nan), "y": 20],
            ["seatId": "s1", "x": 10, "y": .double(.infinity)],
            ["seatId": "s1", "x": "10", "y": 20],
            nil,
            "picker.focusPoint",
        ]
        for payload in payloads {
            XCTAssertNil(seatLayerFocusPoint(payload, for: "s1"), "\(String(describing: payload))")
        }
    }

    func testTheStoreKeepsOnlyTheFocusedSeatsNewestPoint() {
        let store = SeatLayerPickerFocusPoint()
        // Nothing is focused yet, so there is no seat a point could be for.
        store.hear(["seatId": "s1", "x": 1, "y": 1])
        XCTAssertNil(store.point(for: "s1"))

        store.focus("s1")
        store.hear(["seatId": "s1", "x": 100, "y": 300])
        XCTAssertEqual(store.point(for: "s1"), CGPoint(x: 100, y: 300))
        XCTAssertNil(store.point(for: "s2"))

        // Another seat's point is not this card's.
        store.hear(["seatId": "s2", "x": 5, "y": 5])
        XCTAssertEqual(store.point(for: "s1"), CGPoint(x: 100, y: 300))

        store.hear(["seatId": "s1", "x": 100, "y": .double(262.5)])
        XCTAssertEqual(store.point(for: "s1"), CGPoint(x: 100, y: 262.5))
    }

    func testANewFocusDropsAnEarlierCardsPointEvenForTheSameSeat() {
        let store = SeatLayerPickerFocusPoint()
        store.focus("s1")
        store.hear(["seatId": "s1", "x": 100, "y": 300])

        // The same seat asked about again after the map moved: the old point
        // is where it was, not where it is.
        store.focus("s1")
        XCTAssertNil(store.point(for: "s1"))

        store.hear(["seatId": "s1", "x": 100, "y": 410])
        XCTAssertEqual(store.point(for: "s1"), CGPoint(x: 100, y: 410))
    }

    func testTheControllerHearsThePointOnlyWithTheCapability() {
        let without = readyController(capabilities: [])
        without.focusPoint.focus("s1")
        without.accept(focusPoint: ["seatId": "s1", "x": 100, "y": 300])
        XCTAssertNil(without.focusPoint.point(for: "s1"))

        let with = readyController(capabilities: [seatLayerSeatFocusPointCapability])
        with.focusPoint.focus("s1")
        with.accept(focusPoint: ["seatId": "s1", "x": 100, "y": 300])
        XCTAssertEqual(with.focusPoint.point(for: "s1"), CGPoint(x: 100, y: 300))
    }

    func testAPointFromARuntimeThatIsNoLongerMountedIsDropped() {
        let controller = readyController(capabilities: [seatLayerSeatFocusPointCapability])
        controller.runtimeOwner = UUID()
        controller.focusPoint.focus("s1")

        controller.accept(focusPoint: ["seatId": "s1", "x": 100, "y": 300], owner: UUID())
        XCTAssertNil(controller.focusPoint.point(for: "s1"))

        controller.accept(
            focusPoint: ["seatId": "s1", "x": 100, "y": 300],
            owner: controller.runtimeOwner
        )
        XCTAssertEqual(controller.focusPoint.point(for: "s1"), CGPoint(x: 100, y: 300))
    }

    private func readyController(capabilities: [String]) -> SeatLayerPickerController {
        let controller = SeatLayerPickerController(
            transport: FocusPointInertTransport(),
            bundleInfo: BundleInfo([
                "bundle": "1.1.1",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(capabilities.map(JSONValue.string)),
                "commands": .array(["picker.setSelectionFocus"]),
                "events": .array(["picker.snapshot", "picker.focusPoint"]),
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

private actor FocusPointInertTransport: SeatLayerPickerCommandTransport {
    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        .object([:])
    }
}
