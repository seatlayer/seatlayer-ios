import Foundation

// A seat of the 3D view and the card that asks about it: the page brings the seat
// out over the card.

/// The capability of a page whose 3D view does that.
let seatLayerSeatOverCard3DCapability = "seat-over-card-3d-v1"

@MainActor
extension SeatLayerPickerController {
    /// Whether the 3D view brings a seat out over a card (`seat-over-card-3d-v1`).
    /// With a page that can not, `seatOverCard3D(_:covered:)` does nothing.
    public var supportsSeatOverCard3D: Bool {
        supports(capability: seatLayerSeatOverCard3DCapability, command: seatLayerFrameSeatCommand)
    }

    /// Tells the 3D view that a card about the seat `seatId` covers its lowest
    /// `covered` points.
    ///
    /// For a card of your own. A seat the buyer pressed there comes out over the
    /// card, and a seat in sight stays where it is. Call it once the card has its
    /// height, and again when the height changes: the view goes to a seat once for
    /// its press.
    ///
    /// The view from a seat looks at the part over the card. Call it again when the
    /// buyer goes to that view or comes back with the card up, and with a `covered` of
    /// 0 once the card is gone.
    public func seatOverCard3D(_ seatId: String, covered: Double) async {
        let trimmed = seatId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard supportsSeatOverCard3D, !trimmed.isEmpty, covered.isFinite else { return }
        let payload: [String: JSONValue] = [
            "seatId": .string(trimmed), "covered": .double(max(0, covered)),
        ]
        // A view that stays where it is takes nothing from the buyer.
        _ = try? await enqueue { _ in
            try await self.send(seatLayerFrameSeatCommand, .object(payload))
        }
    }
}

#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// What a card about a seat covers of the 3D view, in a map this tall.
struct SeatLayerPickerSceneCover: Equatable {
    let seatId: String
    let covered: Double
    let mapHeight: Double
    /// The buyer looks from a seat.
    var looking = false
}

private struct SeatLayerPickerSceneCoverSender: ViewModifier {
    @EnvironmentObject private var controller: SeatLayerPickerController
    let cover: SeatLayerPickerSceneCover?

    func body(content: Content) -> some View {
        // Told anew when the buyer goes to the view from a seat or comes back.
        var told = cover
        told?.looking = controller.snapshot?.map.view3DTargetSeatId != nil
        return content.task(id: told) {
            guard let cover = told, cover.covered > 0 else { return }
            // Map and card hold still first.
            try? await Task.sleep(nanoseconds: 50 * 1_000_000)
            guard !Task.isCancelled else { return }
            await controller.seatOverCard3D(cover.seatId, covered: cover.covered)
        }
    }
}

extension View {
    /// Tells the 3D view what a card covers of it, and again when that changes.
    /// Nil on the flat map.
    func seatLayerPickerTellsScene(_ cover: SeatLayerPickerSceneCover?) -> some View {
        modifier(SeatLayerPickerSceneCoverSender(cover: cover))
    }
}
#endif
