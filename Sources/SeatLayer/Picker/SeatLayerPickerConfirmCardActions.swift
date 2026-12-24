#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The seat card's recommended answer, and the small theatre around it.
///
/// Three things happen on `Add seat`, and each says something the still button
/// cannot. On arrival one highlight crosses it: this is the thing to press.
/// While it waits it breathes, slowly, for as long as it waits: the offer is
/// still open, and it is the buyer's own hesitation that keeps it open. On the
/// press its own ink fills from the leading edge under a drawn check and the
/// word turns to `Added`: the ticket is in the cart. Only the last of the three
/// is about the buyer's own action, and the ticket was counted before the sweep
/// started — this is a receipt, not a progress bar.

/// The card's recommended answer, and the theatre around it.
struct SeatLayerPickerAddSeatButton: View {
    let label: String
    let palette: SeatLayerPickerPalette
    let style: SeatLayerPickerPartStyle?
    /// Whether this press takes a seat back out of the cart.
    ///
    /// The same button asking the opposite question: it carries the failure
    /// colour and a bin rather than the accent and a tick. A TICK IS THE
    /// WRONG PROMISE ON A REMOVE — it reads as "done, added" on the one press
    /// that empties a line out of the cart — and a cross is the button beside
    /// it, which leaves the seat where it is.
    let destructive: Bool
    /// Whether the press has been committed and the button is now a receipt.
    let added: Bool
    /// Whether the arrival highlight and the breath play at all.
    let invite: Bool
    /// The buyer has found this button, so the card can stop pointing at it.
    let onInviteEnd: () -> Void
    let action: (() -> Void)?
    /// Whether a tick stands before the words. A press that opens something
    /// more has nothing to tick off.
    var tick = true

    @State private var inviteStart = Date()
    @State private var press: Double = 0

    var body: some View {
        Group {
            if invite {
                TimelineView(.animation) { context in
                    surface(elapsedMs: context.date.timeIntervalSince(inviteStart) * 1000)
                }
            } else {
                surface(elapsedMs: nil)
            }
        }
        .onChange(of: added) { isAdded in
            guard isAdded else { return }
            withAnimation(.linear(
                duration: Double(SeatLayerPickerMotionDurationTokens.pressSweep) / 1000
            )) {
                press = 1
            }
        }
    }

    private func surface(elapsedMs: Double?) -> some View {
        let breath = seatLayerPickerInviteBreath(elapsedMs: elapsedMs)
        let sweep = seatLayerPickerInviteSweep(elapsedMs: elapsedMs)
        return content(sweep: sweep)
            .scaleEffect(1 + seatLayerPickerInviteSwell * breath)
            .background {
                // The halo is drawn outside the button's own box, and its
                // colour holds while only its reach grows — a halo that fades
                // as it widens reads as a ripple leaving the button, and this
                // one is the button itself swelling.
                if breath > 0 {
                    let spread = seatLayerPickerInviteHalo * breath
                    RoundedRectangle(
                        cornerRadius: SeatLayerPickerRadiusTokens.button + spread / 2,
                        style: .continuous
                    )
                    .strokeBorder(
                        palette.accent.opacity(seatLayerPickerInviteHaloInk),
                        lineWidth: spread
                    )
                    .padding(-spread / 2)
                    .allowsHitTesting(false)
                }
            }
    }

    private func content(sweep: Double) -> some View {
        Button { action?() } label: {
            HStack(spacing: 7) {
                if destructive, !added {
                    Image(systemName: "trash")
                        .font(.system(
                            size: SeatLayerPickerSizeTokens.confirmActionIconSize,
                            weight: .semibold
                        ))
                        .frame(width: 16, height: 16)
                } else if tick {
                    // The check is drawn rather than swapped in: it grows out
                    // of the press it is answering.
                    SeatLayerPickerTickShape()
                        .trim(from: 0, to: added ? press : 1)
                        .stroke(ink, style: StrokeStyle(
                            lineWidth: 2.8 * 16 / 24,
                            lineCap: .round,
                            lineJoin: .round
                        ))
                        .frame(width: 16, height: 16)
                }
                // Shrinks only when it must: an answer the buyer cannot read is
                // worse than one a point smaller.
                Text(label)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.confirmPrimaryFontSize,
                        weight: .bold
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(CGFloat(seatLayerPickerPrimaryMinimumScale))
            }
            .foregroundColor(ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack(alignment: .leading) {
                    ground
                    // The press filling the button with its own ink from the
                    // leading edge.
                    if press > 0 {
                        GeometryReader { geometry in
                            ink.opacity(0.20)
                                .frame(width: geometry.size.width * press)
                        }
                    }
                    // A band two button-widths wide crossing from wholly
                    // leading to wholly trailing, so the highlight enters and
                    // leaves rather than fading in place.
                    if sweep > 0, sweep < 1 {
                        LinearGradient(
                            stops: [
                                .init(color: ink.opacity(0), location: 0),
                                .init(color: ink.opacity(0.24), location: 0.32),
                                .init(color: ink.opacity(0.24), location: 0.68),
                                .init(color: ink.opacity(0), location: 1),
                            ],
                            startPoint: UnitPoint(x: sweep * 2 - 1.5, y: 0.5),
                            endPoint: UnitPoint(x: sweep * 2 + 0.5, y: 0.5)
                        )
                    }
                }
            }
            .clipShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        // The words alone: a symbol brings a name of its own.
        .accessibilityLabel(label)
        // Reaching the button by keyboard is the same answer as putting a
        // finger on the card: the invitation has done its job and must not keep
        // moving under a focus ring the buyer is already reading.
        .onSeatLayerFocusChange { focused in if focused { onInviteEnd() } }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: style?.cornerRadius ?? SeatLayerPickerRadiusTokens.button,
            style: .continuous
        )
    }

    private var ground: Color {
        if let styled = style?.background.flatMap({ UIColor(slHex: $0) }) {
            return Color(uiColor: styled)
        }
        if action == nil {
            return seatLayerPickerBlend(palette.mutedText, 0.16, over: palette.surface)
        }
        return destructive ? palette.error : palette.accent
    }

    /// `onAccent` is authored against the accent and says nothing about the
    /// failure colour, so the destructive ink is read off the ground it
    /// actually sits on.
    private var ink: Color {
        if action == nil { return palette.mutedText.opacity(0.58) }
        guard destructive else { return palette.onAccent }
        return SeatLayerPickerInk.wordInk(on: SeatLayerPickerInkColor(palette.error)).color
    }
}

/// The tick on `Add seat`.
struct SeatLayerPickerTickShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: 20 * scale, y: 6 * scale))
        path.addLine(to: CGPoint(x: 9 * scale, y: 17 * scale))
        path.addLine(to: CGPoint(x: 4 * scale, y: 12 * scale))
        return path
    }
}

extension View {
    /// `onChange(of: isFocused)` without demanding a newer SwiftUI than the
    /// package's floor.
    func onSeatLayerFocusChange(_ handler: @escaping (Bool) -> Void) -> some View {
        modifier(SeatLayerPickerFocusReporter(handler: handler))
    }
}

private struct SeatLayerPickerFocusReporter: ViewModifier {
    let handler: (Bool) -> Void
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .onChange(of: focused) { handler($0) }
    }
}
#endif
