import CoreGraphics
import Foundation

/// How the light on the map differs from the one around a single seat, so that
/// every seat its card asks about is in it.
///
/// It is said from the pressed seat, because that is the one whose place the
/// page keeps reporting while its map moves. The map only pans under an open
/// card, so what the snapshot says of the distances between the seats stays
/// right meanwhile.
struct SeatLayerPickerSeatLight: Equatable {
    /// From the pressed seat to the middle of the light.
    var dx: Double = 0
    var dy: Double = 0
    /// How much wider the light is than the one around a single seat.
    var spread: Double = 0
}

/// The light over the pressed seat and the `others` its card asks about, from
/// their points in one snapshot.
///
/// Its middle is the middle of the box around them, and it reaches as much
/// further as the farthest of them is from there. A single seat, and a pressed
/// seat without a point, have the light as it is around one. A `table` that is
/// sold as one has its point in the middle, and the light reaches its chairs.
func seatLayerPickerSeatLight(
    pressed: CGPoint?,
    others: [CGPoint],
    table: Bool = false
) -> SeatLayerPickerSeatLight {
    guard let pressed, !others.isEmpty else {
        return SeatLayerPickerSeatLight(
            spread: table ? SeatLayerPickerSizeTokens.confirmTableLight : 0
        )
    }
    let seats = [pressed] + others
    var (low, high) = (pressed, pressed)
    for seat in others {
        low = CGPoint(x: min(low.x, seat.x), y: min(low.y, seat.y))
        high = CGPoint(x: max(high.x, seat.x), y: max(high.y, seat.y))
    }
    let middle = CGPoint(x: (low.x + high.x) / 2, y: (low.y + high.y) / 2)
    return SeatLayerPickerSeatLight(
        dx: Double(middle.x - pressed.x),
        dy: Double(middle.y - pressed.y),
        spread: seats.map { Double(hypot($0.x - middle.x, $0.y - middle.y)) }.max() ?? 0
    )
}
