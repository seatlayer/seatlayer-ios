import CoreGraphics
import XCTest
@testable import SeatLayer

/// The light on the map covers every seat the card asks about: where its middle
/// lies from the pressed seat, and how much wider it is than around one.
final class PickerSeatLightTests: XCTestCase {
    private let pressed = CGPoint(x: 180, y: 330)

    func testOneSeatHasTheLightAsItIs() {
        let light = seatLayerPickerSeatLight(pressed: pressed, others: [])
        XCTAssertEqual(light, SeatLayerPickerSeatLight(dx: 0, dy: 0, spread: 0))
    }

    /// The point of a table is its middle: the light reaches the chairs too.
    func testATableHasMoreLightOnEverySide() {
        let light = seatLayerPickerSeatLight(pressed: pressed, others: [], table: true)
        XCTAssertEqual(
            light, SeatLayerPickerSeatLight(spread: SeatLayerPickerSizeTokens.confirmTableLight)
        )
    }

    func testWithoutThePressedSeatsPointTheLightIsAsItIs() {
        let light = seatLayerPickerSeatLight(pressed: nil, others: [CGPoint(x: 220, y: 330)])
        XCTAssertEqual(light, SeatLayerPickerSeatLight())
    }

    func testSeatsToOneSideMoveTheLightToTheirMiddle() {
        let light = seatLayerPickerSeatLight(pressed: pressed, others: [
            CGPoint(x: 220, y: 330), CGPoint(x: 260, y: 330),
        ])
        XCTAssertEqual(light, SeatLayerPickerSeatLight(dx: 40, dy: 0, spread: 40))
    }

    func testSeatsOnBothSidesOnlyWidenIt() {
        let light = seatLayerPickerSeatLight(pressed: pressed, others: [
            CGPoint(x: 140, y: 330), CGPoint(x: 220, y: 330),
        ])
        XCTAssertEqual(light, SeatLayerPickerSeatLight(dx: 0, dy: 0, spread: 40))
    }

    /// A row that stands at an angle, away from the map's top-left corner.
    func testASlantedRowIsMeasuredAlongItself() {
        let light = seatLayerPickerSeatLight(pressed: pressed, others: [
            CGPoint(x: 177, y: 326), CGPoint(x: 174, y: 322),
        ])
        XCTAssertEqual(light, SeatLayerPickerSeatLight(dx: -3, dy: -4, spread: 5))
    }

    /// The middle is that of the box around the seats, however many of them
    /// stand at one end.
    func testTheMiddleIsThatOfTheBoxAroundTheSeats() {
        let light = seatLayerPickerSeatLight(pressed: .zero, others: [
            CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 0), CGPoint(x: 100, y: 0),
        ])
        XCTAssertEqual(light, SeatLayerPickerSeatLight(dx: 50, dy: 0, spread: 50))
    }

    /// In a bent row the farthest seat need not be at a corner of the box.
    func testEverySeatIsWithinTheSpread() {
        let others = [CGPoint(x: 200, y: 318), CGPoint(x: 221, y: 311), CGPoint(x: 243, y: 330)]
        let light = seatLayerPickerSeatLight(pressed: pressed, others: others)
        XCTAssertEqual(light.dx, 31.5, accuracy: 0.001)
        XCTAssertEqual(light.dy, -9.5, accuracy: 0.001)
        let distances = ([pressed] + others).map {
            hypot(Double($0.x - pressed.x) - light.dx, Double($0.y - pressed.y) - light.dy)
        }
        XCTAssertEqual(light.spread, distances.max() ?? 0, accuracy: 0.001)
    }

    /// The map pans under the card: the same seats have the same light wherever
    /// it has gone.
    func testAPannedMapLeavesTheLightAsItIs() {
        let others = [CGPoint(x: 220, y: 334), CGPoint(x: 260, y: 338)]
        let moved = others.map { CGPoint(x: $0.x, y: $0.y - 96) }
        XCTAssertEqual(
            seatLayerPickerSeatLight(pressed: pressed, others: others),
            seatLayerPickerSeatLight(pressed: CGPoint(x: 180, y: 234), others: moved)
        )
    }
}
