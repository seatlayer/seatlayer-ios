import CoreGraphics
import Foundation

/// Where the focused seat is on screen, as the runtime reports it.
///
/// `selection[].screenPoint` is computed when a snapshot is built, and the page
/// moves its map without building one: the card's own lift, a re-frame after a
/// resize or new insets, a glide still under way. A runtime with
/// `seat-focus-point-v1` reports where the seat `picker.setSelectionFocus`
/// names is, as `picker.focusPoint { seatId, x, y }`, in the space of
/// `screenPoint`: once when the focus is set, then on every camera frame while
/// it stays set, whoever moved the camera. Nothing is sent once the focus is
/// cleared or the seat has left the selection.

/// The capability under which the runtime reports where the focused seat is.
let seatLayerSeatFocusPointCapability = "seat-focus-point-v1"

/// The runtime's report of where the focused seat is.
let seatLayerFocusPointEvent = "picker.focusPoint"

/// The point a `picker.focusPoint` payload reports for `seatId`.
///
/// Nil for another seat, and for anything that is not a whole, finite point:
/// half a point would aim the spotlight at the map's top-left corner.
func seatLayerFocusPoint(_ payload: JSONValue?, for seatId: String) -> CGPoint? {
    guard payload?["seatId"]?.stringValue == seatId,
          let x = payload?["x"]?.doubleValue, x.isFinite,
          let y = payload?["y"]?.doubleValue, y.isFinite else { return nil }
    return CGPoint(x: x, y: y)
}

/// The newest point heard for the focused seat.
///
/// Its own small observable, so a point a frame redraws the glass behind the
/// seat card and nothing around it.
@MainActor
final class SeatLayerPickerFocusPoint: ObservableObject {
    @Published private(set) var point: CGPoint?
    private var seatId: String?

    nonisolated init() {}

    /// The newest point heard for `seatId` since it was last focused.
    func point(for seatId: String) -> CGPoint? {
        seatId == self.seatId ? point : nil
    }

    /// `seatId` is now the focused seat.
    ///
    /// Points heard before are for an earlier card, which may have stood over
    /// this same seat before the map moved. A cleared focus keeps the last
    /// point: the glass leaving with its card stays where it was.
    func focus(_ seatId: String) {
        self.seatId = seatId
        if point != nil { point = nil }
    }

    /// A `picker.focusPoint` payload; one for another seat is ignored.
    func hear(_ payload: JSONValue?) {
        guard let seatId,
              let heard = seatLayerFocusPoint(payload, for: seatId),
              heard != point else { return }
        point = heard
    }
}

@MainActor
extension SeatLayerPickerController {
    /// A `picker.focusPoint` from the mounted runtime, on one that names
    /// `seat-focus-point-v1`.
    func accept(focusPoint payload: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner),
              supports(capability: seatLayerSeatFocusPointCapability) else { return }
        focusPoint.hear(payload)
    }
}
