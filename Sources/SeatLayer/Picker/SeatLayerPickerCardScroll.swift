#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// How tall the card's body would be if nothing capped it.
struct SeatLayerPickerCardBodyHeightKey: PreferenceKey {
    static var defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// Where the body's last row ends, from the top of the part that is drawn.
private struct SeatLayerPickerCardBodyEndKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// A seat card's notes and ticket types: whole where they fit, else a list that
/// scrolls and fades out at its foot for as long as more follows.
///
/// Without the fade a list cut exactly between two rows looks complete.
struct SeatLayerPickerCardScroll<Content: View>: View {
    /// The most of the card it may take.
    let ceiling: Double
    /// The card's own colour, which the foot fades into.
    let ground: Color
    @ViewBuilder let content: () -> Content

    /// How tall the content wants to be, once it has been laid out.
    @State private var height: Double?
    /// Where the content ends, as scrolled now.
    @State private var end: Double?

    var body: some View {
        let shown = min(height ?? ceiling, ceiling)
        ScrollView(.vertical, showsIndicators: false) {
            content()
                // A scroll view takes every point it is offered, so a card
                // with two notes on it would otherwise be as tall as a card
                // with twelve, with the answers stranded at the foot of a
                // field of empty ground. The body is measured and the card
                // takes exactly that much.
                .background {
                    GeometryReader { geometry in
                        Color.clear
                            .preference(
                                key: SeatLayerPickerCardBodyHeightKey.self,
                                value: Double(geometry.size.height)
                            )
                            .preference(
                                key: SeatLayerPickerCardBodyEndKey.self,
                                value: Double(geometry.frame(in: .named(space)).maxY)
                            )
                    }
                }
        }
        .coordinateSpace(name: space)
        // The body gives way before the answers do: a card that grows past its
        // room must never push its own decision row off the bottom of it, nor
        // cover its seat.
        .frame(maxHeight: shown)
        .overlay(alignment: .bottom) {
            if seatLayerPickerCardHasMore(height: height, end: end, shown: shown) {
                LinearGradient(
                    colors: [ground.opacity(0), ground],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: seatLayerPickerCardFadeHeight(shown: shown))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .onPreferenceChange(SeatLayerPickerCardBodyHeightKey.self) { measured in
            guard measured.isFinite, measured > 0 else { return }
            height = measured
        }
        .onPreferenceChange(SeatLayerPickerCardBodyEndKey.self) { measured in
            guard measured.isFinite else { return }
            end = measured
        }
    }

    private let space = "seatlayer.picker.card.body"
}
#endif
