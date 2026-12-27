#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The seat card's answers: the button that takes the seat, or gives it back,
/// and the row it shares with the way to look.

/// The card's answer.
///
/// It stands still until it is pressed. Then its own ink fills it from the
/// leading edge under a tick that draws itself, and its word turns to "Added":
/// the ticket is in the cart already, and this says so.
struct SeatLayerPickerCardPrimary: View {
    let label: String
    let palette: SeatLayerPickerPalette
    /// The app's own primary button, laid over the picker's.
    let style: SeatLayerPickerPartStyle?
    /// Whether it is no more than an offer: giving a seat back is nothing the
    /// card recommends.
    var quiet = false
    /// Whether the press has been committed and the button now says so.
    var added = false
    /// Whether it waits for the answer to its own press. It keeps its colours
    /// then: only a picker that is busy with something else greys it out.
    var answering = false
    /// Nil while the picker is busy.
    let action: (() -> Void)?

    /// How much of the sweep has been drawn.
    @State private var press: Double = 0

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: 7) {
                if added {
                    SeatLayerPickerTickShape()
                        .trim(from: 0, to: press)
                        .stroke(ink, style: StrokeStyle(
                            lineWidth: 2.8 * 16 / 24,
                            lineCap: .round,
                            lineJoin: .round
                        ))
                        .frame(width: 16, height: 16)
                        .accessibilityHidden(true)
                }
                Text(label)
                    .seatLayerPickerCardText(.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    // One word in the place of the other: of two that fade
                    // over each other neither is read.
                    .id(label)
                    .transition(.identity)
            }
            .foregroundColor(ink)
            .padding(.horizontal, seatLayerPickerCardButtonPad)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: SeatLayerPickerSizeTokens.confirmActionHeight)
            .background {
                ZStack(alignment: .leading) {
                    ground
                    GeometryReader { button in
                        ink.opacity(0.20).frame(width: button.size.width * press)
                    }
                }
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(SeatLayerPickerCardPressStyle())
        .disabled(action == nil)
        // The words alone: a drawing brings a name of its own.
        .accessibilityLabel(label)
        .accessibilityIdentifier("seatlayer-confirmation-answer")
        .onChange(of: added) { added in
            guard added else {
                press = 0
                return
            }
            withAnimation(seatLayerPickerAnimation(.pressSweep, reduceMotion: false)) { press = 1 }
        }
    }

    private var waits: Bool { action == nil && !added && !answering }

    private var shape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: (quiet ? nil : style?.cornerRadius)
                ?? SeatLayerPickerRadiusTokens.confirmPrimary,
            style: .continuous
        )
    }

    private var ground: Color {
        if quiet { return palette.quietGround }
        if let styled = style?.background.flatMap({ UIColor(slHex: $0) }) {
            return Color(uiColor: styled)
        }
        return waits
            ? seatLayerPickerBlend(palette.mutedText, 0.16, over: palette.surface)
            : palette.accent
    }

    private var ink: Color {
        if quiet { return waits ? palette.text.opacity(0.45) : palette.text }
        return waits ? palette.mutedText.opacity(0.58) : palette.onAccent
    }
}

/// The tick beside "Added".
struct SeatLayerPickerTickShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: 4 * scale, y: 12 * scale))
        path.addLine(to: CGPoint(x: 9 * scale, y: 17 * scale))
        path.addLine(to: CGPoint(x: 20 * scale, y: 6 * scale))
        return path
    }
}

/// The card's row of buttons: its answer, and before it the way to look where
/// the card has no view for that to stand on.
struct SeatLayerPickerCardGo<Answer: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight

    /// Every word the answer may show, so that the row keeps its shape when one
    /// takes the place of another.
    let answerLabels: [String]
    /// The way to look, or nil where it stands on the view or there is none.
    let look: SeatLayerPickerCardLook?
    /// How wide the card is, once it has been laid out.
    let width: Double?
    /// What the screen keeps free at its foot, for a card that stands on it.
    let foot: Double
    let palette: SeatLayerPickerPalette
    /// The app's own secondary button.
    let lookStyle: SeatLayerPickerPartStyle?
    @ViewBuilder let answer: () -> Answer

    var body: some View {
        content
            .padding(.horizontal, SeatLayerPickerSizeTokens.confirmBodyPadX)
            .padding(.top, SeatLayerPickerSizeTokens.confirmActionPadTop)
            .padding(.bottom, max(SeatLayerPickerSizeTokens.confirmActionPadBottom, foot + 8))
    }

    @ViewBuilder
    private var content: some View {
        if let look {
            let row = seatLayerPickerGoRow(
                available: (width ?? SeatLayerPickerSizeTokens.confirmCardMaxWidth)
                    - 2 * SeatLayerPickerSizeTokens.confirmBodyPadX,
                answer: answerWidth,
                look: SeatLayerPickerCardLookButton.widthBeside(
                    look,
                    dynamicTypeSize: dynamicTypeSize,
                    boldText: legibilityWeight == .bold
                )
            )
            let button = SeatLayerPickerCardLookButton(
                look: look,
                onPicture: false,
                palette: palette,
                style: lookStyle
            )
            switch row {
            case .beside(let width):
                HStack(spacing: SeatLayerPickerSizeTokens.confirmActionGap) {
                    button.frame(width: width)
                    answer()
                }
            case .stacked:
                VStack(spacing: SeatLayerPickerSizeTokens.confirmActionGap) {
                    button
                    answer()
                }
            }
        } else {
            answer()
        }
    }

    private var answerWidth: Double {
        let words = answerLabels.map {
            SeatLayerPickerCardType.primary.width(
                of: $0,
                dynamicTypeSize: dynamicTypeSize,
                boldText: legibilityWeight == .bold
            )
        }
        return (words.max() ?? 0) + 2 * seatLayerPickerCardButtonPad
    }
}
#endif
