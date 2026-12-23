#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

// What the waiting line draws: the note above the cart, the turn's clock in
// the header and the ground of the button. Each watches the line itself, so a
// second of its countdown redraws these and nothing around them.

/// How far the buyer has come, painted on the disabled button's own ground
/// from the reading start, under its words.
struct SeatLayerPickerLineFill: View {
    /// 0 to 100.
    let fill: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            color.opacity(wash)
                .frame(width: geometry.size.width * share)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityHidden(true)
    }

    private var share: CGFloat { CGFloat(min(100, max(0, fill)) / 100) }

    private let wash = 0.3
}

/// What the buyer waits for, on the card that otherwise says that sales are
/// closed.
struct SeatLayerPickerLineNoteCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @ObservedObject var waitingLine: SeatLayerPickerWaitingLine
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let note = waitingLine.line?.note {
            SeatLayerPickerStatementCard(
                heading: note.heading,
                copy: note.sentence,
                palette: resolveSeatLayerPickerPalette(
                    style: style,
                    colorScheme: colorScheme,
                    snapshot: controller.snapshot
                )
            )
            .accessibilityIdentifier("seatlayer-line-note")
            // Said once, when it appears: it stands there from then on.
            .onAppear {
                let words = [note.heading, note.sentence].filter { !$0.isEmpty }
                UIAccessibility.post(
                    notification: .announcement,
                    argument: words.joined(separator: ". ")
                )
            }
        }
    }
}

/// The buyer's turn and the time left of it, in the place and the look of the
/// hold's clock. It stops at 0:00 until the page says what follows.
struct SeatLayerPickerLineTurnPill: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @ObservedObject var waitingLine: SeatLayerPickerWaitingLine
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let turn = waitingLine.line?.turn {
            SeatLayerHoldClock(
                expiresAt: turn.endsAt,
                palette: resolveSeatLayerPickerPalette(
                    style: style,
                    colorScheme: colorScheme,
                    snapshot: controller.snapshot
                ),
                awaitingServer: controller.connection?.lineDown == true,
                words: turn.words
            )
        }
    }
}
#endif
