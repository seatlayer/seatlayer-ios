#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// Compact confirmation-card spelling used by the canonical builder matrix.
public struct SeatLayerConfirmCard: View {
    private let onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)?

    public init(
        onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)? = nil
    ) {
        self.onAction = onAction
    }

    public var body: some View {
        SeatLayerPickerSeatConfirmation(onAction: onAction)
    }
}

/// The card of a standing area the buyer has pressed: the seat card with "How
/// many tickets?" on it.
///
/// It says what the area is, what one ticket costs, how many are left, and lets
/// the buyer choose a ticket type and a number. An area that is sold to one
/// party asks for its guests instead.
public struct SeatLayerPickerGeneralAdmissionPrompt: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    private let suppliedArea: GAArea?

    public init(area: GAArea? = nil) {
        suppliedArea = area
    }

    public var body: some View {
        if presentation.mayAskPrompt,
           let area = suppliedArea ?? controller.generalAdmissionCandidate {
            SeatLayerPickerAreaCard(asked: area)
                // A card about a second area is a second card.
                .id(area.id)
        }
    }
}

private struct SeatLayerPickerAreaCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style

    /// The area as it was pressed.
    let asked: GAArea

    @State private var wanted = 1
    @State private var tierId: String?
    /// What the card said when its button was pressed. It says that until it is
    /// gone: the places it asks for are no longer free by then.
    @State private var sent: SeatLayerPickerPlacesQuestion?
    @State private var refused: String?

    var body: some View {
        let area = seatLayerLiveStandingArea(asked, snapshot: controller.snapshot)
        let question = sent ?? seatLayerPickerAreaQuestion(
            area,
            wanted: wanted,
            tierId: tierId,
            snapshot: controller.snapshot,
            strings: style.strings,
            money: { seatLayerPickerMoney($0, currency: $1, style: style) }
        )
        SeatLayerPickerPlacesCard(
            question: question,
            categoryKey: area.categoryKey,
            answerLabels: [question.answer],
            identifier: "seatlayer-ga-prompt",
            answering: sent != nil,
            refused: refused,
            onStep: { step in
                let amounts = seatLayerStandingAmounts(area, snapshot: controller.snapshot)
                wanted = (amounts?.nearest(to: wanted) ?? wanted) + step
            },
            onAnswer: { hold(question, area: area) },
            onClose: { close() }
        ) { palette in
            ticketTypes(of: area, palette: palette)
        }
    }

    /// The types to choose from. One alone is no choice: only what it has to say
    /// for itself is said.
    @ViewBuilder
    private func ticketTypes(of area: GAArea, palette: SeatLayerPickerPalette) -> some View {
        let tiers = area.tiers ?? []
        if tiers.count > 1 {
            SeatLayerPickerTicketTierChoices(
                tiers: tiers,
                fallbackCurrency: area.currency ?? controller.snapshot?.currency ?? "USD",
                selection: Binding(
                    get: { seatLayerPickerAreaTier(area, chosen: tierId)?.id },
                    set: { tierId = $0 }
                ),
                enabled: sent == nil,
                offers: offers(of: area)
            )
            .painted(palette)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(style.strings.text(.ticketType))
        } else if let tier = tiers.first, let guidance = SeatLayerPickerTiering.guidance(
            for: tier,
            companionFallback: style.strings.text(.tierCompanionGuidance)
        ) {
            Text(guidance)
                .seatLayerPickerCardText(.noteDetail)
                .foregroundColor(palette.mutedText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The offer that sets a type's price, by the type's id.
    private func offers(of area: GAArea) -> [String: SeatLayerPriceOffer] {
        guard let snapshot = controller.snapshot, let category = area.categoryKey else { return [:] }
        var offers: [String: SeatLayerPriceOffer] = [:]
        for tier in area.tiers ?? [] {
            offers[tier.id] = snapshot.priceOffer(of: category, tierId: tier.id)
        }
        return offers
    }

    private func hold(_ question: SeatLayerPickerPlacesQuestion, area: GAArea) {
        guard sent == nil, question.possible else { return }
        sent = question
        refused = nil
        controller.emitHaptic(.seatConfirmed)
        Task { @MainActor in
            do {
                try await presentation.takePlaces(
                    in: area,
                    quantity: question.row.count,
                    tierId: seatLayerPickerAreaTier(area, chosen: tierId)?.id
                )
                // The card that goes says what it said. One that a layout of the
                // app's own keeps asks again.
                try? await Task.sleep(
                    nanoseconds: UInt64(SeatLayerPickerMotionDurationTokens.exit) * 2_000_000
                )
            } catch {
                // The card stays, and says why where the buyer is looking.
                refused = seatLayerPickerSayRefusal(
                    error, controller: controller, strings: style.strings
                )
            }
            sent = nil
        }
    }

    private func close() -> Bool {
        let open = controller.generalAdmissionCandidate != nil
        controller.dismissGeneralAdmissionCandidate()
        return open
    }
}

/// Guest-count decision for a variable-capacity table.
///
/// The same bottom-sheet shape as the general-admission prompt, gated on
/// `table-quantity-v1`: a runtime that cannot carry a guest count is not asked
/// for one, and the prompt is withheld rather than degraded.
public struct SeatLayerPickerTablePrompt: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    private let suppliedTable: SelectedSeat?
    @State private var quantity = 1
    @State private var busy = false

    public init(table: SelectedSeat? = nil) {
        suppliedTable = table
    }

    public var body: some View {
        if presentation.canMutateInventory,
           supportsTableQuantity,
           let table = suppliedTable ?? presentation.pendingTable {
            let palette = resolveSeatLayerPickerPalette(
                style: style,
                colorScheme: colorScheme,
                snapshot: controller.snapshot
            )
            let range = bounds(for: table)
            SeatLayerPickerPromptSheet(surface: palette.surface) {
                VStack(alignment: .leading, spacing: 14) {
                    head(table, palette: palette)
                    summary(table, palette: palette)
                    Text(style.strings.text(.numberOfGuests))
                        .seatLayerPickerFont(size: 12, weight: .bold)
                        .foregroundColor(palette.mutedText)
                    stepper(range: range, palette: palette)
                    Text(style.strings.text(
                        .chooseMinMaxGuests,
                        replacing: [
                            "min": String(range.lowerBound),
                            "max": String(range.upperBound),
                        ]
                    ))
                    .seatLayerPickerFont(size: 12, weight: .medium)
                    .foregroundColor(palette.mutedText)
                    actions(table, palette: palette)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: SeatLayerPickerSizeTokens.confirmCardMaxWidth)
            .id(table.id)
            .onAppear { quantity = min(max(quantity, range.lowerBound), range.upperBound) }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityLabel(style.strings.text(.chooseTableGuests))
            .accessibilityIdentifier("seatlayer-table-prompt")
        }
    }

    @ViewBuilder
    private func head(
        _ table: SelectedSeat,
        palette: SeatLayerPickerPalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(style.strings.text(.chooseTableGuests)
                .uppercased(with: style.strings.resolvedLocale))
                .seatLayerPickerFont(size: 11, weight: .bold)
                .modifier(SeatLayerPickerLetterSpacing(amount: 0.6))
                .foregroundColor(palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            Text(table.buyerFacingLabel)
                .seatLayerPickerFont(size: 19, weight: .heavy)
                .foregroundColor(palette.text)
            Text(style.strings.text(.chooseGuestsCopy))
                .seatLayerPickerFont(size: 13, weight: .semibold)
                .foregroundColor(palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// What the buyer is choosing for, at a glance.
    @ViewBuilder
    private func summary(
        _ table: SelectedSeat,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let cells = seatLayerPickerTablePromptCells(table, guests: quantity, strings: style.strings)
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { item in
                cell(key: item.element.word, value: item.element.value, palette: palette)
            }
        }
        .padding(.vertical, 8)
        .background(palette.background)
        .clipShape(RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.button))
    }

    private func cell(
        key: String,
        value: String,
        palette: SeatLayerPickerPalette
    ) -> some View {
        VStack(spacing: 2) {
            Text(key)
                .seatLayerPickerFont(size: 10, weight: .semibold)
                .foregroundColor(palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            Text(value)
                .seatLayerPickerFont(size: 14, weight: .heavy)
                .foregroundColor(palette.text)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
    }

    /// A wide stepper, not the platform's: the figure is the point of the
    /// prompt and has to be readable from arm's length.
    private func stepper(
        range: ClosedRange<Int>,
        palette: SeatLayerPickerPalette
    ) -> some View {
        HStack(spacing: 16) {
            stepButton(
                "minus",
                label: style.strings.text(.fewerGuests),
                enabled: quantity > range.lowerBound,
                palette: palette
            ) { quantity -= 1 }
            Text("\(quantity)")
                .seatLayerPickerFont(size: 24, weight: .heavy, design: .rounded)
                .foregroundColor(palette.text)
                .monospacedDigit()
                .frame(maxWidth: .infinity)
            stepButton(
                "plus",
                label: style.strings.text(.moreGuests),
                enabled: quantity < range.upperBound,
                palette: palette
            ) { quantity += 1 }
        }
        .frame(minHeight: SeatLayerPickerSizeTokens.bestSeatsStepperWidth)
    }

    private func stepButton(
        _ symbol: String,
        label: String,
        enabled: Bool,
        palette: SeatLayerPickerPalette,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .seatLayerPickerFont(size: 15, weight: .bold)
                .foregroundColor(palette.text)
                .frame(
                    width: SeatLayerPickerSizeTokens.minimumHitTarget,
                    height: SeatLayerPickerSizeTokens.minimumHitTarget
                )
                .background(palette.background)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled || busy)
        .accessibilityLabel(label)
    }

    private func actions(
        _ table: SelectedSeat,
        palette: SeatLayerPickerPalette
    ) -> some View {
        SeatLayerPickerPromptAnswers(
            dismissTitle: style.strings.text(.removeWord),
            confirmTitle: style.strings.text(alreadySeated(table) ? .updateTable : .selectTable),
            confirmEnabled: !busy,
            waiting: false,
            palette: palette,
            dismiss: { Task { @MainActor in _ = await presentation.cancelTable() } },
            confirm: { commit(table) }
        )
    }

    private func commit(_ table: SelectedSeat) {
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                _ = try await presentation.setTableQuantity(
                    label: table.label,
                    quantity: quantity
                )
                presentation.confirmTable(table)
            } catch let error as SeatLayerError { controller.record(error) }
            catch { controller.record(.transport(error.localizedDescription)) }
        }
    }

    /// A table already carrying guests is being changed, not chosen.
    private func alreadySeated(_ table: SelectedSeat) -> Bool {
        (table.quantity ?? 0) > 0
    }

    private var supportsTableQuantity: Bool {
        controller.supports(capability: "table-quantity-v1")
            && controller.supports(command: "picker.setTableQuantity")
    }

    private func bounds(for table: SelectedSeat) -> ClosedRange<Int> {
        let minimum = max(1, table.minOccupancy ?? table.quantity ?? 1)
        let maximum = max(minimum, table.maxOccupancy ?? table.capacity ?? minimum)
        return minimum...maximum
    }
}
#endif
