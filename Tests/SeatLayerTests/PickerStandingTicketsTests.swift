import Combine
import XCTest
@testable import SeatLayer

/// Standing tickets of one area in the cart: the same ones are one line with
/// their number, and leave together.
@MainActor
final class PickerStandingTicketsTests: XCTestCase {
    private let strings = SeatLayerPickerStrings()

    // MARK: - What makes them the same

    func testTheAreaTheCategoryTheTypeAndThePriceMakeThemTheSame() throws {
        let lines = try cart([
            place(1),
            place(1, area: "terrace"),
            place(3, ["categoryKey": "front"]),
            place(4, ["tierId": "student"]),
            place(5, ["unitPrice": 20]),
            place(2),
        ])
        XCTAssertEqual(seatLayerPickerStandingTogether(lines).map(\.quantity), [2, 1, 1, 1, 1])
        XCTAssertEqual(
            seatLayerPickerStandingLike(lines[0], in: lines).map(\.label),
            ["__sl_ga__lawn__1", "__sl_ga__lawn__2"]
        )
    }

    /// A ticket chosen after the hold stays a line of its own: nobody keeps it.
    func testAHeldOneIsNotTheSameAsOneThatIsNot() throws {
        let lines = try cart([place(1, ["held": true]), place(2, ["held": false])])
        XCTAssertEqual(seatLayerPickerStandingTogether(lines).count, 2)
    }

    func testSeatsAndTablesAreLeftAlone() throws {
        let lines = try cart([seat("A-1"), seat("A-2")])
        XCTAssertEqual(seatLayerPickerStandingTogether(lines), lines)
        XCTAssertEqual(seatLayerPickerStandingLike(lines[0], in: lines), [lines[0]])
        XCTAssertNil(seatLayerPickerStandingKey(lines[0]))
    }

    /// An area may have the marks of a place in its own id, and a booked ticket
    /// may come without the number of its place.
    func testTheAreaIsKnownFromItsPlacesAndFromItsId() throws {
        let odd = try cart([place(1, area: "main__lawn"), place(2, area: "main__lawn")])
        XCTAssertEqual(seatLayerPickerStandingTogether(odd).map(\.quantity), [2])
        let booked = try cart([place(1, ["label": "Lawn"]), place(2, ["label": "Lawn", "quantity": 2])])
        XCTAssertEqual(seatLayerPickerStandingTogether(booked).map(\.quantity), [3])
    }

    // MARK: - The list

    func testTheSameTicketsAreOneCardWithTheirNumber() throws {
        let lines = try cart([
            place(1), place(2), place(3, ["tierId": "student", "unitPrice": 18]), place(4), seat("A-1"),
        ])
        let rows = seatLayerPickerCartRows(lines, suites: [])
        XCTAssertEqual(rows.map(\.line.quantity), [3, 1, 1])
        XCTAssertEqual(rows.map(\.line.total), [75, 18, 40])
        XCTAssertEqual(rows.map(\.labels), [
            ["__sl_ga__lawn__1", "__sl_ga__lawn__2", "__sl_ga__lawn__4"],
            ["__sl_ga__lawn__3"],
            ["A-1"],
        ])
        XCTAssertEqual(Set(rows.map(\.id)).count, 3)
    }

    /// One more ticket does not bring in a new card.
    func testTheCardKeepsItsIdentityWhileTheNumberChanges() throws {
        let one = seatLayerPickerCartRows(try cart([place(1)]), suites: [])
        let two = seatLayerPickerCartRows(try cart([place(2), place(5)]), suites: [])
        XCTAssertEqual(one.map(\.id), two.map(\.id))
    }

    func testTheBookedListNamesThemOnceWithTheirNumber() throws {
        let lines = try cart([place(1), place(2), place(3), seat("A-1"), place(1, area: "terrace")])
        XCTAssertEqual(seatLayerPickerBookedNames(lines), ["Lawn × 3", "A-1", "Terrace"])
    }

    // MARK: - Taking them off

    func testTheyLeaveWithOneCommandWhereThePageTakesSeveralLines() async throws {
        let (calls, removed) = try await removing(capabilities: ["cart-lines-remove-v1"])
        XCTAssertEqual(calls, [["labels": ["__sl_ga__lawn__1", "__sl_ga__lawn__2"]]])
        XCTAssertEqual(removed, ["__sl_ga__lawn__1", "__sl_ga__lawn__2"])
    }

    func testTheyLeaveOneAfterTheOtherWhereItDoesNot() async throws {
        let (calls, removed) = try await removing(capabilities: [])
        XCTAssertEqual(calls, [["label": "__sl_ga__lawn__1"], ["label": "__sl_ga__lawn__2"]])
        XCTAssertEqual(removed, ["__sl_ga__lawn__1", "__sl_ga__lawn__2"])
    }

    /// The same words for a refusal whichever way they were asked for.
    func testARefusalNamesTheArea() async throws {
        let refusal = SeatLayerError.bridge(.init(code: "conflict", message: "taken"))
        let transport = PickerPageTransport(refusals: ["picker.removeCartLine": refusal])
        let controller = self.controller(transport, capabilities: ["cart-lines-remove-v1"])
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        do {
            try await presentation.removeCartLines(["__sl_ga__lawn__1", "__sl_ga__lawn__2"])
            XCTFail("the page refused")
        } catch let error as SeatLayerError {
            XCTAssertEqual(controller.failure(for: error)?.label, "Lawn")
        }
        XCTAssertNil(presentation.removalUndo)
    }

    /// A list of a host's own takes them off through the controller.
    func testTheControllerTakesSeveralLinesOff() async throws {
        let transport = PickerPageTransport()
        let controller = self.controller(transport, capabilities: ["cart-lines-remove-v1"])
        _ = try await controller.removeCartLines(["__sl_ga__lawn__1", "A-1"])
        _ = try await controller.removeCartLines(["A-1"])
        let calls = await transport.calls.map(\.payload)
        XCTAssertEqual(calls, [["labels": ["__sl_ga__lawn__1", "A-1"]], ["label": "A-1"]])
    }

    // MARK: - Fixtures

    /// Takes the two places of the lawn off a cart that holds a seat as well.
    private func removing(capabilities: [String]) async throws -> ([JSONValue?], [String]) {
        let transport = PickerPageTransport()
        let controller = self.controller(transport, capabilities: capabilities)
        let presentation = SeatLayerPickerPresentationModel(controller: controller)
        var removed: [String] = []
        let watch = presentation.seatRemovals.sink { removed.append($0) }
        defer { watch.cancel() }
        let row = try XCTUnwrap(seatLayerPickerCartRows(presentation.confirmedCartLines, suites: []).first)
        try await presentation.removeCartLines(row.labels)
        XCTAssertEqual(presentation.removalUndo?.labels, row.labels)
        return (await transport.calls.map(\.payload), removed)
    }

    private func controller(
        _ transport: PickerPageTransport,
        capabilities: [String]
    ) -> SeatLayerPickerController {
        let controller = PickerPage.controller(
            transport: transport, capabilities: capabilities, commands: ["picker.removeCartLine"]
        )
        controller.accept(snapshot: page([place(1), place(2), seat("A-1")]))
        return controller
    }

    private func cart(_ items: [JSONValue]) throws -> [SeatLayerPickerCartLine] {
        try XCTUnwrap(decodeSeatLayerPickerSnapshot(page(items))).cartLines
    }

    private func page(_ items: [JSONValue]) -> JSONValue {
        PickerPage.snapshot(revision: 1, additions: [
            "cart": ["currency": "EUR", "quantity": .int(items.count), "total": 90, "items": .array(items)],
        ])
    }

    /// Place `number` of an area, as the page writes it.
    private func place(
        _ number: Int,
        area: String = "lawn",
        _ more: [String: JSONValue] = [:]
    ) -> JSONValue {
        let line: [String: JSONValue] = [
            "lineKey": .string("ga-\(area)-\(number)"),
            "label": .string("__sl_ga__\(area)__\(number)"),
            "displayLabel": .string(area.capitalized),
            "objectId": .string(area),
            "objectType": "ga",
            "categoryKey": "standard",
            "unitPrice": 25,
            "currency": "EUR",
            "quantity": 1,
        ]
        return .object(line.merging(more) { _, added in added })
    }

    private func seat(_ label: String) -> JSONValue {
        [
            "lineKey": .string(label), "label": .string(label), "objectId": .string(label),
            "seatId": .string("id-" + label), "objectType": "seat", "categoryKey": "standard",
            "unitPrice": 40, "currency": "EUR", "quantity": 1,
        ]
    }
}
