#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// One ticket, on its own card, or one whole suite.
///
/// One line: the place behind its category's colour, where in it the ticket is,
/// then the price and the ×. Nothing is ever cut; a longer line wraps. The same
/// card on every width.
public struct SeatLayerPickerCartCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let line: SeatLayerPickerCartLine
    private let held: Bool
    private let removing: Bool
    private let suite: SeatLayerPickerSuite?
    private let onRemove: () -> Void

    /// - Parameter suite: the whole suite the card stands for, with `line` the
    ///   first of its lines (see `SeatLayerPickerSnapshot.suite(of:)`), or nil
    ///   for one ticket.
    public init(
        line: SeatLayerPickerCartLine,
        held: Bool,
        removing: Bool,
        suite: SeatLayerPickerSuite? = nil,
        onRemove: @escaping () -> Void
    ) {
        self.line = line
        self.held = held
        self.removing = removing
        self.suite = suite
        self.onRemove = onRemove
    }

    public var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        let ticket = SeatLayerPickerCartTicket(
            line: line,
            suite: suite,
            snapshot: controller.snapshot,
            style: style
        )
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                HStack(
                    alignment: .firstTextBaseline,
                    spacing: SeatLayerPickerSizeTokens.cartCardMarkGap
                ) {
                    SeatLayerPickerCartMark(
                        held: held,
                        color: ticket.category?.color,
                        palette: palette
                    )
                    .seatLayerPickerCentredOnCartLine(dynamicTypeSize)
                    VStack(alignment: .leading, spacing: 0) {
                        SeatLayerPickerCartText(
                            name: ticket.words.name,
                            offer: ticket.offer,
                            facts: ticket.words.facts,
                            palette: palette
                        )
                        if let place = suite?.placeText {
                            SeatLayerPickerCartText(
                                facts: [SeatLayerPickerCartFact(word: place)],
                                palette: palette
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, SeatLayerPickerSizeTokens.cartCardPadX)
                .padding(.vertical, SeatLayerPickerSizeTokens.cartCardPadY)
                .padding(.trailing, SeatLayerPickerSizeTokens.cartCardMarkGap)
                SeatLayerPickerCartAmount(text: ticket.amount, palette: palette)
                    .fixedSize()
                if let open = ticket.openView(
                    controller: controller,
                    presentation: presentation,
                    style: style
                ) {
                    SeatLayerPickerCartAction.view(
                        style.strings.text(.viewFromHere),
                        palette: palette,
                        action: open
                    )
                }
                // A line keeps its × while the host owns the hold: the ticket
                // is still the buyer's to drop, and the refusal belongs to the
                // command, not to a control that quietly disappears.
                SeatLayerPickerCartAction.remove(ticket, palette: palette, action: onRemove)
                    .disabled(removing)
            }
            .frame(minHeight: SeatLayerPickerSizeTokens.cartCardMinHeight)
            if !ticket.notes.isEmpty {
                SeatLayerPickerCartNotes(notes: ticket.notes, palette: palette)
                    .padding(.leading, SeatLayerPickerSizeTokens.cartCardPadX
                        + SeatLayerPickerCartMark.width(held: held)
                        + SeatLayerPickerSizeTokens.cartCardMarkGap)
                    .padding(.trailing, SeatLayerPickerSizeTokens.cartCardPadX)
                    .padding(.bottom, SeatLayerPickerSizeTokens.cartCardPadY)
            }
        }
        .seatLayerPickerCartCardBox(held: held, palette: palette)
        .opacity(removing ? SeatLayerPickerOpacityTokens.removing : 1)
        .contentShape(Rectangle())
        .onTapGesture { ticket.showOnMap(controller: controller) }
        .animation(
            seatLayerPickerAnimation(.crossfade, reduceMotion: reduceMotion),
            value: removing
        )
        .seatLayerPickerSwipeToRemove(
            enabled: swipeable,
            plate: palette.error,
            glyph: palette.onAccent,
            onRemove: onRemove
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ticket.spoken)
        // The rotor reaches the removal without hunting for the ×.
        .accessibilityAction(named: Text(ticket.removeWords)) { onRemove() }
        .accessibilityIdentifier("seatlayer-cart-card")
    }

    /// Whether this card may be pushed out of the list at all.
    ///
    /// A held card never is: those seats belong to a hold the host owns, and
    /// the card says so with a lock. Nor is one already on its way out.
    private var swipeable: Bool {
        !held && !removing
    }
}

/// How wide the card the finger is on happens to be.
private struct SeatLayerPickerCardWidthKey: PreferenceKey {
    static var defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// A ticket the buyer can push out of the list.
///
/// The native way out, beside the × rather than instead of it: the card
/// follows the finger toward the removing edge, uncovers a red plate as it
/// goes, and leaves once it has travelled far enough — or once it has been
/// thrown, which is the same instruction given faster. Everything the × does
/// afterwards, a swipe does too, down to the cue.
///
/// Deliberately not `.swipeActions`: that is a List's, the cart is a stack of
/// cards, and the gap a removed card leaves is closed by the snapshot that no
/// longer carries the line rather than by the gesture.
private struct SeatLayerPickerSwipeToRemove: ViewModifier {
    let enabled: Bool
    let plate: Color
    let glyph: Color
    let onRemove: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    /// How far the card has travelled toward the removing edge, in points.
    /// Always positive; which way that is on screen is the layout direction's
    /// business.
    @State private var travelled: Double = 0
    @State private var width: Double = 0
    @State private var committed = false

    func body(content: Content) -> some View {
        if enabled {
            ZStack {
                // The plate is drawn only while there is something to see, so
                // a list at rest is the same list it has always been.
                if travelled > 0 {
                    RoundedRectangle(
                        cornerRadius: SeatLayerPickerSizeTokens.cartCardRadius
                    )
                    .fill(plate)
                    .overlay(alignment: .trailing) {
                        Image(systemName: "trash")
                            .seatLayerPickerFont(
                                size: SeatLayerPickerCartCardMetrics.plateGlyph,
                                weight: .semibold
                            )
                            .foregroundColor(glyph)
                            .padding(
                                .trailing,
                                SeatLayerPickerCartCardMetrics.plateGlyphInset
                            )
                    }
                    .accessibilityHidden(true)
                }
                // `offset` already runs the reading way, so travel toward the
                // leading edge is a negative offset in both directions.
                content.offset(x: -travelled)
            }
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: SeatLayerPickerCardWidthKey.self,
                        value: Double(geometry.size.width)
                    )
                }
            }
            .onPreferenceChange(SeatLayerPickerCardWidthKey.self) { width = $0 }
            .highPriorityGesture(swipe)
        } else {
            content
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                travelled = seatLayerPickerRubberBand(
                    toward(Double(value.translation.width)),
                    0,
                    width
                )
            }
            .onEnded { value in
                let travel = toward(Double(value.translation.width))
                let velocity = seatLayerPickerSwipeVelocity(
                    translation: travel,
                    predictedEnd: toward(Double(value.predictedEndTranslation.width))
                )
                guard seatLayerPickerSwipeCommits(
                    travelled: travelled,
                    width: width,
                    velocity: velocity
                ) else {
                    returnHome()
                    return
                }
                commit()
            }
    }

    /// A drag's horizontal translation, which is measured on screen in both
    /// directions, as travel toward the leading edge.
    private func toward(_ dx: Double) -> Double {
        layoutDirection == .rightToLeft ? dx : -dx
    }

    private func returnHome() {
        withAnimation(
            seatLayerPickerAnimation(.sheet, reduceMotion: reduceMotion, curve: .spring)
        ) {
            travelled = 0
        }
    }

    /// Out of the plate first, then gone: a card that vanishes under the
    /// finger leaves the buyer unsure which ticket they removed.
    private func commit() {
        guard !committed else { return }
        committed = true
        guard let animation = seatLayerPickerAnimation(
            .sheet,
            reduceMotion: reduceMotion,
            curve: .spring
        ) else {
            finish()
            return
        }
        withAnimation(animation) { travelled = width }
        let dwell = Double(SeatLayerPickerMotionDurationTokens.sheet) / 1_000
        DispatchQueue.main.asyncAfter(deadline: .now() + dwell) { finish() }
    }

    private func finish() {
        committed = false
        travelled = 0
        onRemove()
    }
}

extension View {
    /// Lets a finger push this card out of the list.
    func seatLayerPickerSwipeToRemove(
        enabled: Bool,
        plate: Color,
        glyph: Color,
        onRemove: @escaping () -> Void
    ) -> some View {
        modifier(SeatLayerPickerSwipeToRemove(
            enabled: enabled,
            plate: plate,
            glyph: glyph,
            onRemove: onRemove
        ))
    }
}

extension Color {
    /// This colour with `amount` of `other` mixed into it.
    func seatLayerPickerBlended(with other: Color, amount: Double) -> Color {
        let fraction = min(1, max(0, amount))
        let base = UIColor(self)
        let mix = UIColor(other)
        var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        guard base.getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              mix.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else { return self }
        let t = CGFloat(fraction)
        return Color(uiColor: UIColor(
            red: r1 + (r2 - r1) * t,
            green: g1 + (g2 - g1) * t,
            blue: b1 + (b2 - b1) * t,
            alpha: a1 + (a2 - a1) * t
        ))
    }
}
#endif
