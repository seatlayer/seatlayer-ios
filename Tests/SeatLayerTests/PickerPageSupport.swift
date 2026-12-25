import Foundation
import XCTest
@testable import SeatLayer

/// What the tests of the page's newer messages share: recorded payloads, a
/// controller on a page that names what a test needs, and the commands it sent.
enum PickerPage {
    /// Recorded from the page, trimmed to what these tests read.
    static let lineBeforeOpening = """
    { "button": { "words": "Opens in 1:59:54", "fill": null, "joins": false },
      "note": { "heading": "Tickets go on sale today at 5:15 PM",
                "sentence": "Keep this page open. It opens by itself." },
      "turn": null }
    """
    static let lineWaiting = """
    { "button": { "words": "320 ahead of you", "fill": 42, "joins": false }, "note": null, "turn": null }
    """
    static let lineTurn = """
    { "button": null, "note": null, "turn": { "words": "Your turn", "endsAt": 1798039347811 } }
    """
    static let lineLeft = """
    { "button": { "words": "Join the line", "fill": null, "joins": true }, "note": null, "turn": null }
    """
    static let lineWaitingRefusal: JSONValue = [
        "code": "line_waiting",
        "message": "320 ahead of you",
        "details": ["buyerMessage": "320 ahead of you"],
    ]

    static func json(_ text: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    static func event(line: String) throws -> JSONValue {
        ["line": try json(line)]
    }

    /// A snapshot with nothing chosen.
    static func snapshot(
        revision: Int,
        line: JSONValue? = nil,
        salesClosed: Bool = false,
        hold: JSONValue = ["active": false],
        additions: [String: JSONValue] = [:]
    ) -> JSONValue {
        var fields: [String: JSONValue] = [
            "schema": .string(seatLayerPickerSnapshotSchema),
            "sessionId": "session-page",
            "revision": .int(revision),
            "event": [
                "key": "ev_demo",
                "name": "Night at the Grand",
                "mode": "live",
                "currency": "EUR",
                "salesClosed": .bool(salesClosed),
            ],
            "hold": hold,
        ]
        if let line { fields["line"] = line }
        fields.merge(additions) { _, added in added }
        return .object(fields)
    }

    @MainActor
    static func controller(
        transport: any SeatLayerPickerCommandTransport = PickerPageTransport(),
        capabilities: [String],
        commands: [String] = []
    ) -> SeatLayerPickerController {
        let controller = SeatLayerPickerController(
            transport: transport,
            bundleInfo: BundleInfo([
                "bundle": "1.7.14",
                "protocol": ["min": 2, "max": 2],
                "capabilities": .array(capabilities.map(JSONValue.string)),
                "commands": .array(commands.map(JSONValue.string)),
                "events": .array(["picker.snapshot"]),
            ]),
            revisionWaitNanoseconds: 1_000_000
        )
        controller.markReady(
            ReadyInfo([
                "protocol": 2,
                "mode": "live",
                "transport": "ios",
                "chart": ["event": "ev_demo"],
            ]),
            payload: nil
        )
        return controller
    }
}

/// Answers each command from a table and remembers what it was sent.
actor PickerPageTransport: SeatLayerPickerCommandTransport {
    struct Call: Sendable, Equatable {
        let name: String
        let payload: JSONValue?
    }

    private(set) var calls: [Call] = []
    private let answers: [String: JSONValue]
    private let refusals: [String: SeatLayerError]
    private let delayNanoseconds: UInt64

    init(
        answers: [String: JSONValue] = [:],
        refusals: [String: SeatLayerError] = [:],
        delayNanoseconds: UInt64 = 0
    ) {
        self.answers = answers
        self.refusals = refusals
        self.delayNanoseconds = delayNanoseconds
    }

    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue {
        calls.append(Call(name: name, payload: payload))
        if delayNanoseconds > 0 { try await Task.sleep(nanoseconds: delayNanoseconds) }
        if let refusal = refusals[name] { throw refusal }
        return answers[name] ?? .object([:])
    }
}

@MainActor
final class PickerPageHaptics: SeatLayerPickerHapticAdapter {
    private(set) var played: [SeatLayerPickerHapticStrength] = []

    func play(_ strength: SeatLayerPickerHapticStrength) { played.append(strength) }
}
