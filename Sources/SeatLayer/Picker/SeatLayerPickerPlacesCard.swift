#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// The seat card with the question of how many: tickets of a standing area, or
/// guests at a table. It has no view.
struct SeatLayerPickerPlacesCard<Choices: View>: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardStyles) private var slots
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.seatLayerPickerWideLayout) private var pickerWide

    let question: SeatLayerPickerPlacesQuestion
    /// The category's own colour; nil for the accent.
    let categoryKey: String?
    /// Every word its button may show, the one it shows now first.
    let answerLabels: [String]
    let identifier: String
    /// Whether an answer is on its way.
    let answering: Bool
    /// Why the last answer was refused.
    let refused: String?
    /// Another way to answer, beside the button.
    var other: SeatLayerPickerCardLook?
    let onStep: (Int) -> Void
    let onAnswer: () -> Void
    /// Leaves the card without an answer, and says whether it is left.
    let onClose: () async -> Bool
    /// The ticket types, between the notes and the number.
    @ViewBuilder let choices: (_ palette: SeatLayerPickerPalette) -> Choices

    var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        let names = SeatLayerPickerSeatCardNames(place: question.kind, title: question.title)
        SeatLayerPickerCardShell(
            palette: palette,
            wide: pickerWide == true,
            overMap: true,
            maxHeight: nil,
            spoken: seatLayerPickerCardSentence(
                names,
                price: question.price ?? question.priceWords,
                strings: style.strings
            ),
            identifier: identifier,
            answerLabels: answerLabels,
            onAnswer: onAnswer,
            onClose: answering ? nil : { await close() },
            look: nil,
            other: other,
            hasView: false
        ) {
            EmptyView()
        } head: { besideClose, width in
            SeatLayerPickerSeatCardHead(
                names: names,
                color: categoryColor ?? palette.accent,
                price: question.price,
                each: question.each,
                priceWords: question.priceWords,
                besideClose: besideClose,
                width: width,
                palette: palette
            )
        } parts: {
            if !question.notes.isEmpty { SeatLayerPickerSeatNotes(rows: question.notes) }
            choices(palette)
            SeatLayerPickerCardCountRow(
                row: question.row,
                identifier: "seatlayer-places",
                palette: palette,
                onStep: answering ? nil : onStep
            )
            if let refused {
                Text(refused)
                    .seatLayerPickerCardText(.noteTitle)
                    .foregroundColor(palette.error)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("seatlayer-prompt-refusal")
            }
        } answer: {
            SeatLayerPickerCardPrimary(
                label: question.answer,
                palette: palette,
                style: slots.primaryButton,
                answering: answering,
                action: answering || !question.possible ? nil : onAnswer
            )
        }
    }

    private var categoryColor: Color? {
        controller.snapshot?.categories.first { $0.key == categoryKey }
            .flatMap { UIColor(slHex: $0.color) }
            .map(Color.init(uiColor:))
    }

    private func close() async -> Bool {
        controller.emitHaptic(.cardCancelled)
        return await onClose()
    }
}

/// Why an answer was refused, in the buyer's words. A screen reader hears it at
/// once.
@MainActor
func seatLayerPickerSayRefusal(
    _ error: Error,
    controller: SeatLayerPickerController,
    strings: SeatLayerPickerStrings
) -> String {
    let failure = (error as? SeatLayerError) ?? .transport(error.localizedDescription)
    controller.record(failure)
    let words = seatLayerPickerErrorWords(
        failure,
        failure: controller.failure(for: failure),
        strings: strings
    )
    let text = [words.message, words.detail].compactMap { $0 }.joined(separator: " ")
    UIAccessibility.post(notification: .announcement, argument: text)
    return text
}
#endif
