#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The glass the seat card stands on.
///
/// A veil over the whole map with one feathered hole punched in it, over the
/// seat the card is asking about, or over all of them where it asks about
/// several. The hole is the point of it: on a map of several thousand seats the
/// buyer has to be able to find the ring they just tapped, and a flat wash over
/// everything makes the map quieter without making that one seat easier to see.
///
/// **Drawn, not blurred.** SwiftUI's materials cannot blur a hosted web view —
/// they sample the SwiftUI layer tree, and the map is not in it — so a
/// `.ultraThinMaterial` here would be a rectangle of nothing over a map that
/// stayed exactly as sharp as before. The veil is a real fill with a real
/// punched hole rather than a blur that does not happen.
struct SeatLayerPickerSpotlight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where the seat sits on screen, in the spotlight's own coordinates, or
    /// nil when the runtime reports no screen point.
    let seatPoint: CGPoint?
    /// The pan the map has made since the snapshot that reported the point.
    ///
    /// `picker.frameSeat` publishes no revision — it is camera only — so a
    /// seat's reported point is where it sat before the lift. Without this the
    /// hole lands a whole lift band away from the seat.
    let anchorDy: Double
    /// The runtime's own reports of where the seat is, every camera frame.
    ///
    /// The page moves its map on its own — a re-frame after a resize or new
    /// insets, a glide still under way — and publishes no snapshot for it, so
    /// `seatPoint` plus `anchorDy` can only be where the seat was. A reported
    /// point is where it is, and the hole follows it once one has arrived.
    @ObservedObject var focus: SeatLayerPickerFocusPoint
    /// The seat the card is asking about.
    let seatId: String
    /// Where the hole lies from that seat, and how much wider it is, for the
    /// other seats the card asks about.
    let light: SeatLayerPickerSeatLight
    /// The host's own scrim colour, where it named one.
    let tint: Color?
    /// The top of the picker's own cart sheet, where the veil ends. Nil veils
    /// everything.
    let sheetTop: Double?
    let onPress: () -> Void

    var body: some View {
        GeometryReader { geometry in
            // A flat `opacity.confirmScrimFlat` for every viewer: with no blur
            // under it, the veil is already opaque enough, and the hole is
            // what finds the seat.
            (tint ?? .black)
                .opacity(SeatLayerPickerOpacityTokens.confirmScrimFlat)
                .mask { mask(in: geometry.size) }
                .seatLayerPickerEndsAtSheet(top: sheetTop)
                .contentShape(Rectangle())
                .onTapGesture(perform: onPress)
        }
        // The map behind it is already inert while a decision is up, and the
        // veil is decoration over that: everything it could announce, the card
        // in front of it says.
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func mask(in size: CGSize) -> some View {
        if let seat = focus.point(for: seatId)
            ?? seatPoint.map({ CGPoint(x: $0.x, y: $0.y + anchorDy) }) {
            SeatLayerPickerSpotlightHole(seat: seat, light: light, size: size)
                // Another number of seats moves the hole over them. The map's
                // own movement is followed at once.
                .animation(
                    seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion),
                    value: light
                )
        } else {
            // No screen point: the veil is flat rather than pretending to a
            // hole it cannot place.
            Rectangle()
        }
    }
}

/// The veil's mask: full everywhere but in one feathered hole.
///
/// A gradient's stops do not move by themselves, so the hole is drawn again at
/// every step from one number of seats to the next.
private struct SeatLayerPickerSpotlightHole: View, Animatable {
    /// Where the pressed seat is now.
    let seat: CGPoint
    var light: SeatLayerPickerSeatLight
    let size: CGSize

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { AnimatablePair(AnimatablePair(light.dx, light.dy), light.spread) }
        set {
            light = SeatLayerPickerSeatLight(
                dx: newValue.first.first,
                dy: newValue.first.second,
                spread: newValue.second
            )
        }
    }

    var body: some View {
        // Both radii grow by the same length: the feather stays as wide as it
        // is around one seat.
        let clear = SeatLayerPickerSizeTokens.confirmScrimClearRadius + light.spread
        let feather = SeatLayerPickerSizeTokens.confirmScrimFeatherRadius + light.spread
        RadialGradient(
            stops: [
                // Wholly clear out to the seat's own ring, then feathered to
                // full: a hard edge would read as a hole cut in paper.
                .init(color: .clear, location: 0),
                .init(color: .clear, location: min(0.99, clear / max(1, feather))),
                .init(color: .black, location: 1),
            ],
            center: UnitPoint(
                x: (seat.x + CGFloat(light.dx)) / max(1, size.width),
                y: (seat.y + CGFloat(light.dy)) / max(1, size.height)
            ),
            startRadius: 0,
            endRadius: feather
        )
    }
}
#endif
