import XCTest
@testable import SeatLayer

/// The parts an app can replace: each has a place in the picker and a row in
/// the documentation, and each shows when its state comes.
@MainActor
final class PickerPartsTests: XCTestCase {
    // MARK: - What stands over the map

    /// The loading part never leaves between the first moment and the first
    /// framing, so a loading view keeps its motion.
    func testTheLoadingPartStandsFromTheStartUntilTheMapIsFramed() {
        XCTAssertEqual(part(.idle), .loading)
        XCTAssertEqual(part(.loading), .loading)
        XCTAssertEqual(part(.ready(ready), awaitingFraming: true), .loading)
        XCTAssertNil(part(.ready(ready)))
        XCTAssertNil(part(.destroyed))
    }

    func testTheErrorPartStandsForAPageAndForAVenueThatDidNotLoad() {
        XCTAssertEqual(part(.failed(.transport("Nothing answered."))), .error)
        XCTAssertEqual(part(.ready(ready), chartFailed: true), .error)
        XCTAssertEqual(
            part(.ready(ready), chartFailed: true, awaitingFraming: true, inventory: .soldOut),
            .error
        )
    }

    func testTheEmptyPartStandsOverAVenueWithNothingToChoose() {
        XCTAssertEqual(part(.ready(ready), inventory: .soldOut), .empty)
        XCTAssertEqual(part(.ready(ready), awaitingFraming: true, inventory: .soldOut), .loading)
        // The venue stays in sight while sales are closed: the cart says why.
        XCTAssertNil(part(.ready(ready), inventory: .salesClosed))
    }

    // MARK: - The list of parts

    /// A part added to the list without a place in the picker would do nothing.
    func testEveryPartHasAPlaceInThePicker() throws {
        let picker = try PickerPartsTests.file("Sources/SeatLayer/Picker")
        let files = try FileManager.default.contentsOfDirectory(at: picker, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        let source = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        for part in SeatLayerPickerPart.allCases {
            XCTAssertTrue(
                source.contains("SeatLayerPickerPartHost(.\(part.rawValue))"),
                "\(part.rawValue) is drawn nowhere"
            )
        }
    }

    func testTheGuideListsEveryPartOnce() throws {
        let guide = try String(contentsOf: PickerPartsTests.file("Docs/native-picker.md"), encoding: .utf8)
        let heading = try XCTUnwrap(guide.range(of: "The canonical 29 parts are:"))
        let rows = guide[heading.upperBound...]
            .components(separatedBy: "\n")
            .drop { !$0.hasPrefix("| `") }
            .prefix { $0.hasPrefix("| `") }
            .map { $0.components(separatedBy: "`")[1] }
        XCTAssertEqual(rows, SeatLayerPickerPart.allCases.map(\.rawValue))
    }

    // MARK: - The checkout button

    /// The phone's button over an empty cart is the door to the best seats.
    func testAPressOverAnEmptyCartOpensTheBestSeatsForm() async throws {
        let (presentation, transport) = presentation()
        presentation.sheetDetent = .peek
        presentation.press(button(findsBestSeats: true)) { _ in }
        XCTAssertEqual(presentation.sheetDetent, .open)
        try await Task.sleep(nanoseconds: 50_000_000)
        let calls = await transport.calls
        XCTAssertEqual(calls, [])
    }

    func testAPressOverTicketsStartsTheCheckout() async throws {
        let (presentation, transport) = presentation()
        presentation.sheetDetent = .peek
        let handed = expectation(description: "the app has the hold")
        presentation.press(button(findsBestSeats: false)) { handoff in
            XCTAssertEqual(handoff.holdId, "hold-1")
            handed.fulfill()
        }
        await fulfillment(of: [handed], timeout: 5)
        XCTAssertEqual(presentation.sheetDetent, .peek)
        let calls = await transport.calls
        XCTAssertEqual(calls, ["picker.continue"])
    }

    // MARK: - Harness

    private var ready: ReadyInfo {
        ReadyInfo([
            "protocol": 2,
            "mode": "live",
            "transport": "ios",
            "chart": ["event": "ev_picker"],
        ])
    }

    private func part(
        _ phase: SeatLayerPickerPhase,
        chartFailed: Bool = false,
        awaitingFraming: Bool = false,
        inventory: SeatLayerPickerInventoryStatus = .availableOrUnknown
    ) -> SeatLayerPickerStatusPart? {
        SeatLayerPickerStatusPart(
            phase: phase,
            chartFailed: chartFailed,
            awaitingFraming: awaitingFraming,
            inventory: inventory
        )
    }

    private func button(findsBestSeats: Bool) -> SeatLayerPickerCheckoutCta {
        SeatLayerPickerCheckoutCta(label: "Checkout", enabled: true, findsBestSeats: findsBestSeats)
    }

    private func presentation() -> (SeatLayerPickerPresentationModel, PartsTransportSpy) {
        let transport = PartsTransportSpy()
        let controller = SeatLayerPickerController(
            transport: transport,
            bundleInfo: BundleInfo([
                "bundle": "1.7.19",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array([]),
                "commands": .array(["picker.continue"]),
                "events": .array(["picker.snapshot"]),
            ]),
            revisionWaitNanoseconds: 1_000_000
        )
        controller.markReady(ready, payload: nil)
        return (SeatLayerPickerPresentationModel(controller: controller), transport)
    }

    private static func file(_ path: String) throws -> URL {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(path)
        return try XCTUnwrap(FileManager.default.fileExists(atPath: url.path) ? url : nil)
    }
}

private actor PartsTransportSpy: SeatLayerPickerCommandTransport {
    private(set) var calls: [String] = []

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        calls.append(name)
        return ["handoff": [
            "holdId": "hold-1",
            "expiresAt": .double(1_800_000_000_000),
            "currency": "EUR",
            "lineItems": .array([]),
            "total": 0,
        ]]
    }
}
