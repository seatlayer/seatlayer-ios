#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// What one tone paints: its ground, its title's ink, its second line's ink.
struct SeatLayerSeatNoteToneColors {
    /// What the row stands on.
    let ground: Color
    /// The title's ink, measured against `ground`.
    let ink: Color
    /// The organizer's second line, one step quieter than `ink`.
    let bodyInk: Color
    /// The drawing's ink.
    let iconInk: Color
}

/// The colours `tone` paints in `palette`, as SwiftUI sees them.
///
/// A thin conversion over the platform-free `seatLayerSeatNoteInk`: the rule
/// lives there so the contrast gate can measure it without a simulator, and
/// this only carries the host's own branded palette into it.
func seatLayerSeatNoteToneColors(
    _ palette: SeatLayerPickerPalette,
    _ tone: SeatLayerSeatNoteTone
) -> SeatLayerSeatNoteToneColors {
    let resolved = seatLayerSeatNoteInk(
        SeatLayerSeatNoteInkPalette(
            surface: SeatLayerPickerInkColor(palette.surface),
            text: SeatLayerPickerInkColor(palette.text),
            mutedText: SeatLayerPickerInkColor(palette.mutedText),
            warning: SeatLayerPickerInkColor(palette.warning),
            warnText: SeatLayerPickerInkColor(palette.warnText),
            premium: SeatLayerPickerInkColor(palette.premium),
            premiumText: SeatLayerPickerInkColor(palette.premiumText)
        ),
        tone
    )
    return SeatLayerSeatNoteToneColors(
        ground: resolved.ground.color,
        ink: resolved.ink.color,
        bodyInk: resolved.bodyInk.color,
        iconInk: resolved.iconInk.color
    )
}

/// What there is to know about a seat, one fact a row.
///
/// Something to weigh stands in a quiet box: a view that is restricted, a
/// wheelchair space, the organizer's own sentence. Where the seat is needs
/// none: it is a line with its drawing before it.
public struct SeatLayerPickerSeatNotes: View {
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var controller: SeatLayerPickerController
    private let rows: [SeatLayerSeatNote]

    /// - Parameters:
    ///   - rows: the notes, in the order they are read in.
    ///   - compact: Retained for source compatibility; nothing reads it.
    public init(rows: [SeatLayerSeatNote], compact: Bool = false) {
        self.rows = rows
    }

    public var body: some View {
        if !rows.isEmpty {
            let palette = resolveSeatLayerPickerPalette(
                style: style,
                colorScheme: colorScheme,
                snapshot: controller.snapshot
            )
            VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.confirmBodyGap) {
                ForEach(rows, id: \.key) { row in
                    SeatLayerPickerSeatNoteRow(row: row, palette: palette)
                }
            }
        }
    }
}

struct SeatLayerPickerSeatNoteRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let row: SeatLayerSeatNote
    let palette: SeatLayerPickerPalette

    var body: some View {
        if row.tone == .place {
            HStack(alignment: .firstTextBaseline, spacing: SeatLayerPickerSizeTokens.confirmNoteGap) {
                icon
                Text(row.note.map { "\(row.title): \($0)" } ?? row.title)
                    .seatLayerPickerCardText(.noteDetail)
                    .foregroundColor(palette.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        } else {
            SeatLayerPickerCardBox(title: row.title, detail: row.note, palette: palette) { icon }
        }
    }

    /// A line about a whole suite has no drawing.
    @ViewBuilder
    private var icon: some View {
        if !row.iconKey.isEmpty {
            SeatLayerPickerSeatIcon(
                iconKey: row.iconKey,
                color: seatLayerSeatNoteToneColors(palette, row.tone).iconInk
            )
            .seatLayerPickerCentred(onFirstLineOf: .noteTitle, dynamicTypeSize: dynamicTypeSize)
        }
    }
}
#endif
