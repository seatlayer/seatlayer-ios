#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// Compact confirmation-card spelling used by the canonical builder matrix.
public struct SeatLayerConfirmCard: View {
    private let asksForGuests: Bool
    private let onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)?

    /// - Parameters:
    ///   - asksForGuests: whether the card asks how many come to a table that takes
    ///     a number of guests. Set it to false where your layout asks that itself:
    ///     the table stays in `pendingTable` until `confirmTable(_:)`.
    ///   - onAction: hears what the buyer did, once for each seat.
    public init(
        asksForGuests: Bool = true,
        onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)? = nil
    ) {
        self.asksForGuests = asksForGuests
        self.onAction = onAction
    }

    public var body: some View {
        SeatLayerPickerSeatConfirmation(asksForGuests: asksForGuests, onAction: onAction)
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

    @State private var chosen = SeatLayerPickerChosenPlaces()
    /// What the card said when its button was pressed. It says that until it is
    /// gone: the places it asks for are no longer free by then.
    @State private var sent: SeatLayerPickerPlacesQuestion?
    @State private var refused: String?

    var body: some View {
        let area = seatLayerLiveStandingArea(asked, snapshot: controller.snapshot)
        let question = sent ?? seatLayerPickerAreaQuestion(
            area,
            wanted: chosen.count,
            tierId: chosen.tierId,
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
                chosen.count = (amounts?.nearest(to: chosen.count) ?? chosen.count) + step
            },
            onAnswer: { hold(question, area: area) },
            onClose: { close() }
        ) { palette in
            ticketTypes(of: area, palette: palette)
        }
        .onAppear {
            if asks, let kept = controller.chosenPlaces { chosen = kept }
        }
        .onChange(of: chosen) { if asks { controller.chosenPlaces = $0 } }
    }

    /// Whether the open question is about this area.
    private var asks: Bool { controller.generalAdmissionCandidate?.id == asked.id }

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
                    get: { seatLayerPickerAreaTier(area, chosen: chosen.tierId)?.id },
                    set: { chosen.tierId = $0 }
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
                    tierId: seatLayerPickerAreaTier(area, chosen: chosen.tierId)?.id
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

/// The card of a table that takes a number of guests: the seat card with
/// "Guests" on it, and without a view.
///
/// The ready-made seat card asks this itself. This card is for a layout with a
/// seat card of its own, and for a picker that does not confirm seats. While it
/// stands in a layout, `SeatLayerConfirmCard` leaves the table to it.
///
/// The page has to be able to carry a guest count: one that cannot is not asked
/// for it, and the card stays away.
public struct SeatLayerPickerTablePrompt: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    private let suppliedTable: SelectedSeat?
    /// Lives as long as this view stands in the layout, with a table or without.
    @StateObject private var mark = SeatLayerPickerTablePromptMark()

    public init(table: SelectedSeat? = nil) {
        suppliedTable = table
    }

    public var body: some View {
        let _ = presentation.tablePromptStands(mark)
        if presentation.mayAskPrompt,
           controller.takesTableQuantity,
           let table = suppliedTable ?? presentation.pendingTable {
            SeatLayerPickerTableCard(table: table, inCart: presentation.isAnswered(table))
                // A card about a second table is a second card.
                .id(table.label)
        }
    }
}

private final class SeatLayerPickerTablePromptMark: ObservableObject {}

private struct SeatLayerPickerTableCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style

    let table: SelectedSeat

    /// Whether the cart had the table when the card came up. A card that has been
    /// answered goes with the words it had, and by then the cart has the table.
    @State private var inCart: Bool
    @State private var chosen: Int?
    /// What the card said when it was answered, until it is gone.
    @State private var sent: SeatLayerPickerPlacesQuestion?
    @State private var refused: String?

    init(table: SelectedSeat, inCart: Bool) {
        self.table = table
        _inCart = State(initialValue: inCart)
    }

    var body: some View {
        let party = self.party
        let question = sent ?? seatLayerPickerTableQuestion(
            table,
            party: party,
            category: controller.snapshot?.categories.first { $0.key == table.categoryKey }?.label,
            snapshot: controller.snapshot,
            strings: style.strings,
            money: { seatLayerPickerMoney($0, currency: $1, style: style) }
        )
        SeatLayerPickerPlacesCard(
            question: question,
            categoryKey: table.categoryKey,
            answerLabels: [question.answer] + seatLayerPickerPartyAnswers(
                party, strings: style.strings
            ),
            identifier: "seatlayer-table-prompt",
            answering: sent != nil,
            refused: refused,
            other: inCart ? removal(of: question) : nil,
            onStep: { chosen = self.party.stepped(by: $0) },
            onAnswer: { answer(question) },
            onClose: { await close() }
        ) { _ in
            EmptyView()
        }
    }

    private var party: SeatLayerPickerTableParty {
        seatLayerPickerTableParty(
            table,
            snapshot: controller.snapshot,
            chosen: chosen,
            had: inCart ? presentation.guestsInCart(of: table) : nil
        )
    }

    private func removal(of question: SeatLayerPickerPlacesQuestion) -> SeatLayerPickerCardLook {
        let words = style.strings.text(.removeTable)
        return SeatLayerPickerCardLook(
            symbol: nil,
            label: words,
            name: words,
            identifier: "seatlayer-table-prompt-remove",
            action: sent == nil ? { remove(question) } : nil
        )
    }

    private func answer(_ question: SeatLayerPickerPlacesQuestion) {
        controller.emitHaptic(.seatConfirmed)
        send(question) {
            try await presentation.takeTable(table, guests: question.row.count)
        }
    }

    private func remove(_ question: SeatLayerPickerPlacesQuestion) {
        controller.emitHaptic(.ticketRemoved)
        send(question) {
            try await presentation.removeCartLine(table.label)
            presentation.dismissCandidate()
        }
    }

    private func send(
        _ question: SeatLayerPickerPlacesQuestion,
        _ command: @escaping @MainActor () async throws -> Void
    ) {
        guard sent == nil else { return }
        sent = question
        refused = nil
        Task { @MainActor in
            do {
                try await command()
                // The card that goes says what it said. One that a layout of the
                // app's own keeps asks again.
                try? await Task.sleep(
                    nanoseconds: UInt64(SeatLayerPickerMotionDurationTokens.exit) * 2_000_000
                )
                inCart = presentation.isAnswered(table)
            } catch {
                // The card stays, and says why where the buyer is looking.
                refused = seatLayerPickerSayRefusal(
                    error, controller: controller, strings: style.strings
                )
            }
            sent = nil
        }
    }

    /// Gives back a table that waits for its guests. One that the cart has stays
    /// as it is.
    private func close() async -> Bool {
        guard inCart else { return await presentation.giveBackTable() }
        presentation.dismissCandidate()
        return false
    }
}
#endif
