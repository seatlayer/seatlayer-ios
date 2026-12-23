import Combine
import XCTest
@testable import SeatLayer

/// The page's message for a moment, and the order's limit a tap ran into.
@MainActor
final class PickerNoticeTests: XCTestCase {
    private let strings = SeatLayerPickerStrings(localeIdentifier: "en")
    private var cancellables: Set<AnyCancellable> = []

    func testReadsTheMessageAndItsTone() {
        XCTAssertEqual(
            decodeSeatLayerPickerNotice(["message": "It’s your turn", "tone": "success"]),
            SeatLayerPickerNotice(message: "It’s your turn", tone: .success)
        )
        XCTAssertEqual(
            decodeSeatLayerPickerNotice(["message": "Your turn ended.", "tone": "warning"])?.tone,
            .warning
        )
        for tone: JSONValue in ["neutral", "error", "loud", .int(3), .null] {
            XCTAssertEqual(
                decodeSeatLayerPickerNotice(["message": "This event is busy.", "tone": tone])?.tone,
                .neutral
            )
        }
        let empty: [JSONValue?] = [nil, .null, "text", [:], ["message": "  "], ["message": 4]]
        for payload in empty { XCTAssertNil(decodeSeatLayerPickerNotice(payload)) }
    }

    func testAMessageIsPublishedAndOnlyGoodNewsIsFelt() {
        let controller = PickerPage.controller(capabilities: [seatLayerWaitingLineCapability])
        let haptics = PickerPageHaptics()
        controller.configureHaptics(enabled: true, adapter: haptics)
        var heard: [SeatLayerPickerNotice] = []
        controller.notices.sink { heard.append($0) }.store(in: &cancellables)

        controller.accept(notice: ["message": "This event is busy.", "tone": "neutral"])
        controller.accept(notice: ["message": "Your turn ended.", "tone": "warning"])
        XCTAssertTrue(haptics.played.isEmpty)
        controller.accept(notice: ["message": "It’s your turn", "tone": "success"])
        XCTAssertEqual(haptics.played, [SeatLayerPickerHaptics.strength(for: .holdCreated)])
        controller.accept(notice: ["tone": "success"])

        XCTAssertEqual(heard.map(\.tone), [.neutral, .warning, .success])
        XCTAssertEqual(haptics.played.count, 1, "a message that says nothing is not felt")
    }

    func testTheLimitIsNamedWithItsNumber() {
        XCTAssertEqual(
            seatLayerPickerLimitWords(6, strings: strings),
            strings.text(.maxTicketsForOrder, replacing: ["count": "6"])
        )
        XCTAssertTrue(seatLayerPickerLimitWords(6, strings: strings).contains("6"))
        XCTAssertEqual(
            seatLayerPickerLimitWords(1, strings: strings),
            strings.text(.maxOneTicketForOrder)
        )
    }

    func testALimitWithoutANumberSaysNothing() {
        let controller = PickerPage.controller(capabilities: [])
        var heard: [Int] = []
        controller.selectionLimits.sink { heard.append($0) }.store(in: &cancellables)

        let silent: [JSONValue?] = [
            nil, .null, [:], ["maxSelection": "6"], ["maxSelection": 0],
            ["maxSelection": .int(-1)], ["maxSelection": .double(2.5)], ["maxSelection": .double(1e300)],
        ]
        for payload in silent { controller.accept(selectionLimit: payload) }
        XCTAssertTrue(heard.isEmpty)

        controller.accept(selectionLimit: ["maxSelection": 6])
        controller.accept(selectionLimit: ["maxSelection": 6])
        XCTAssertEqual(heard, [6, 6], "each tap past the limit is heard")
    }

    func testMessagesOfARuntimeThatIsNoLongerMountedAreDropped() {
        let controller = PickerPage.controller(capabilities: [seatLayerWaitingLineCapability])
        controller.runtimeOwner = UUID()
        var heard = 0
        controller.notices.sink { _ in heard += 1 }.store(in: &cancellables)
        controller.selectionLimits.sink { _ in heard += 1 }.store(in: &cancellables)

        let other = UUID()
        controller.accept(notice: ["message": "It’s your turn"], owner: other)
        controller.accept(selectionLimit: ["maxSelection": 6], owner: other)
        controller.accept(line: ["line": ["button": ["words": "320 ahead of you"]]], owner: other)

        XCTAssertEqual(heard, 0)
        XCTAssertNil(controller.line)
    }
}
