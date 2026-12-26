#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// A ticket under the identity the list draws it with.
struct SeatLayerPickerCartSeat: Identifiable {
    let id: String
    let ticket: SeatLayerPickerCartTicket

    /// What the seats beside one price have in common.
    var price: [String] {
        [ticket.amount, ticket.words.type, ticket.offer?.name ?? ""]
    }
}

/// The seats of one row on one card.
///
///     215 · Row 28                         4 × €80
///     ( • 5 × ) ( • 6 × ) ( • 10 × ) ( • 11 × )
///
///     215 · Row 28 · 3 seats
///     ( • 5 × ) ( • 6 × )                  2 × €80
///     ( • 12 × )                               €60
///
/// The heading says the section and the row once, and each seat is its number
/// with a × of its own. Where a seat has more to say, a note or a view to open,
/// the row lists its seats one under the other instead, each with its price.
struct SeatLayerPickerCartRowCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight

    /// The seats of the row, in their order, each with its identity in the list.
    let seats: [SeatLayerPickerCartSeat]
    let held: Bool
    /// The seats the buyer has dropped and the page has not answered for yet.
    let removing: Set<String>
    /// Where each new seat stands in the order they land in.
    let arrivals: [String: Int]
    let onRemove: (String) -> Void

    /// How wide the card is behind its leading padding. Chips are put in lines by hand, because a layout
    /// that wraps needs iOS 16.
    @State private var width: Double = 0

    /// How far a chip's touch target reaches past the chip, on every side.
    static let overhang = (SeatLayerPickerSizeTokens.minimumHitTarget
        - SeatLayerPickerSizeTokens.cartChipHeight) / 2

    private typealias Seat = SeatLayerPickerCartSeat

    var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        let listed = seats.contains { !$0.ticket.notes.isEmpty || open($0.ticket) != nil }
        let sets = listed ? [] : seatLayerPickerCartSets(seats, price: \.price)
        let count = style.strings.text(SeatLayerPickerPluralKeys.seatsFree, count: seats.count)
        VStack(alignment: .leading, spacing: 0) {
            // Beside the chips and not around them: lines of chips made for a
            // wide card would hold the card at that width.
            GeometryReader { geometry in
                Color.clear.preference(
                    key: SeatLayerPickerCartRowWidthKey.self,
                    value: Double(geometry.size.width)
                )
            }
            .frame(height: 0)
            heading(
                count: count,
                // "4 × €80" beside the row has counted its seats already.
                set: sets.count == 1 && seats.first?.ticket.amount.isEmpty == false ? sets.first : nil,
                palette: palette
            )
            .padding(.bottom, SeatLayerPickerSizeTokens.cartRowGap)
            if listed {
                ForEach(seats, id: \.id) { seat in
                    self.line(of: seat, palette: palette)
                        .seatLayerPickerArrivalPop(index: arrivals[seat.id] ?? -1)
                        .transition(.seatLayerPickerCartLine)
                }
            } else {
                // A set stays the same one when its first seat leaves.
                ForEach(sets, id: \.first?.price) { set in
                    chips(of: set, priced: sets.count > 1, palette: palette)
                }
                // The row of targets is taller than the chips by the overhang
                // on each side, and the card ends as far under the chips as it
                // starts above its heading.
                Color.clear.frame(
                    height: SeatLayerPickerSizeTokens.cartRowPadY - Self.overhang
                )
            }
        }
        .padding(.leading, SeatLayerPickerSizeTokens.cartCardPadX)
        .padding(.top, SeatLayerPickerSizeTokens.cartRowPadY)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onPreferenceChange(SeatLayerPickerCartRowWidthKey.self) { width = $0 }
        .seatLayerPickerCartCardBox(held: held, palette: palette)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("seatlayer-cart-row")
    }

    /// The room inside the card's padding, or a small phone's until the card
    /// has been measured.
    private var room: Double {
        (width > 0 ? width : 284) - SeatLayerPickerSizeTokens.cartCardPadX
    }

    private func open(_ ticket: SeatLayerPickerCartTicket) -> (() -> Void)? {
        ticket.openView(controller: controller, presentation: presentation, style: style)
    }

    // MARK: - The heading

    @ViewBuilder
    private func heading(
        count: String,
        set: [Seat]?,
        palette: SeatLayerPickerPalette
    ) -> some View {
        if let words = seats.first?.ticket.words {
            let row = words.row.map { [$0] } ?? []
            ended(by: set, alignment: .top, palette: palette) {
                SeatLayerPickerCartText(
                    name: words.name,
                    facts: row + (set == nil ? [SeatLayerPickerCartFact(word: count)] : []),
                    plain: true,
                    palette: palette
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.trailing, SeatLayerPickerSizeTokens.cartCardPadX)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([words.name, words.row?.text ?? "", count]
                .filter { !$0.isEmpty }
                .joined(separator: ", "))
        }
    }

    // MARK: - The price

    /// `content`, with the price of `set` at the end of its line. A price longer
    /// than half of the line stands under it, at the end of a line of its own.
    @ViewBuilder
    private func ended<Content: View>(
        by set: [Seat]?,
        alignment: VerticalAlignment = .center,
        palette: SeatLayerPickerPalette,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if let set, !priceIsLong(set) {
            HStack(alignment: alignment, spacing: SeatLayerPickerSizeTokens.cartCardMarkGap) {
                content()
                price(of: set, palette: palette)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                content()
                if let set {
                    price(of: set, palette: palette)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }

    private func priceIsLong(_ set: [Seat]) -> Bool {
        priceWidth(of: set) > room / 2
    }

    /// "4 × €80", with the ticket type before it and the offer's mark behind.
    @ViewBuilder
    private func price(of set: [Seat], palette: SeatLayerPickerPalette) -> some View {
        if let first = set.first?.ticket {
            let words = priceWords(of: set)
            HStack(spacing: SeatLayerPickerCartCardMetrics.offerGap) {
                SeatLayerPickerCartAmount(lead: words.lead, text: words.text, palette: palette)
                    // One longer than a whole line wraps after the ticket type.
                    .fixedSize(horizontal: priceWidth(of: set) < room, vertical: true)
                if let offer = first.offer, offer.name != nil {
                    SeatLayerPickerOfferMark(
                        earlyBird: offer.earlyBird,
                        ink: palette.accentInk(on: palette.surface),
                        palette: palette
                    )
                }
            }
        }
    }

    private var markWidth: Double {
        SeatLayerPickerCartCardMetrics.offerGap + SeatLayerPickerSizeTokens.offerMarkSize
    }

    private func priceWords(of set: [Seat]) -> (lead: String, text: String) {
        guard let first = set.first?.ticket else { return ("", "") }
        let counted = set.count > 1 && first.line.total > 0 && !first.amount.isEmpty
        return (first.words.type, counted ? "\(set.count) × \(first.amount)" : first.amount)
    }

    private func priceWidth(of set: [Seat]) -> Double {
        let words = priceWords(of: set)
        let text = seatLayerPickerCartTextWidth(
            seatLayerPickerCartAmountWords(lead: words.lead, text: words.text),
            dynamicTypeSize: dynamicTypeSize,
            boldText: legibilityWeight == .bold
        )
        return text + (set.first?.ticket.offer?.name == nil ? 0 : markWidth)
    }

    // MARK: - The seats as chips

    private func chips(
        of set: [Seat],
        priced: Bool,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let gap = SeatLayerPickerSizeTokens.cartChipGap - Self.overhang
        let beside = priced && !priceIsLong(set)
            ? priceWidth(of: set) + SeatLayerPickerSizeTokens.cartCardMarkGap
            : 0
        let widths = set.map { chipWidth(of: $0.ticket) }
        let lines = seatLayerPickerCartChipLines(
            widths,
            gap: gap,
            // The last target's overhang may stand over what follows it.
            room: room - beside + Self.overhang
        )
        let places = seatLayerPickerCartChipPlaces(widths, gap: gap, lines: lines)
        return ended(by: priced ? set : nil, palette: palette) {
            // Each chip at its place in one stack, not in a stack for each line:
            // a chip that goes to the line before stays the same view and moves
            // there.
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(set, places).enumerated()), id: \.element.0.id) { index, chip in
                    self.chip(of: chip.0, palette: palette)
                        .seatLayerPickerArrivalPop(index: arrivals[chip.0.id] ?? -1)
                        .offset(
                            x: chip.1.start,
                            y: Double(chip.1.line) * SeatLayerPickerSizeTokens.minimumHitTarget
                        )
                        .accessibilitySortPriority(-Double(index))
                        .transition(.seatLayerPickerCartPlace)
                }
            }
            // As wide as what it has, so that a last target's overhang does not
            // move the price.
            .frame(
                width: max(0, room - beside),
                height: Double(lines.count) * SeatLayerPickerSizeTokens.minimumHitTarget,
                alignment: .topLeading
            )
            .accessibilityElement(children: .contain)
        }
        .padding(.trailing, SeatLayerPickerSizeTokens.cartCardPadX)
    }

    /// How wide the chip of `ticket` is, its touch target included.
    private func chipWidth(of ticket: SeatLayerPickerCartTicket) -> Double {
        max(
            SeatLayerPickerSizeTokens.cartChipMinWidth + Self.overhang,
            SeatLayerPickerCartChipMetrics.padX
                + SeatLayerPickerCartMark.width(held: held)
                + SeatLayerPickerCartChipMetrics.markGap
                + seatLayerPickerCartTextWidth(
                    ticket.words.seatNumber ?? "",
                    dynamicTypeSize: dynamicTypeSize,
                    boldText: legibilityWeight == .bold
                )
                + SeatLayerPickerSizeTokens.minimumHitTarget
        )
    }

    /// One seat as a chip: its colour, its number and its ×.
    ///
    /// The chip is lower than a touch target, and the target reaches past it on
    /// every side. The number's half is wide enough for a finger as well, so
    /// that a press meant for the number does not land on the ×.
    private func chip(of seat: Seat, palette: SeatLayerPickerPalette) -> some View {
        let ticket = seat.ticket
        return HStack(spacing: 0) {
            HStack(spacing: SeatLayerPickerCartChipMetrics.markGap) {
                SeatLayerPickerCartMark(held: held, color: ticket.category?.color, palette: palette)
                SeatLayerPickerCartText(name: ticket.words.seatNumber ?? "", palette: palette)
                    .fixedSize()
            }
            .padding(.leading, SeatLayerPickerCartChipMetrics.padX)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { ticket.showOnMap(controller: controller) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ticket.spoken)
            .accessibilityIdentifier("seatlayer-cart-seat")
            SeatLayerPickerCartAction.remove(
                ticket,
                box: SeatLayerPickerSizeTokens.cartChipIconSize,
                palette: palette
            ) { onRemove(seat.id) }
                .disabled(removing.contains(seat.id))
        }
        .frame(width: chipWidth(of: ticket), height: SeatLayerPickerSizeTokens.minimumHitTarget)
        .background(alignment: .leading) {
            Group {
                if ticket.unheld {
                    SeatLayerPickerDashedOutline(
                        radius: SeatLayerPickerSizeTokens.cartChipHeight / 2,
                        color: palette.mutedText
                    )
                } else {
                    Capsule().strokeBorder(palette.divider, lineWidth: 1)
                }
            }
            .background(Capsule().fill(palette.surface))
            .frame(height: SeatLayerPickerSizeTokens.cartChipHeight)
            .padding(.trailing, Self.overhang)
        }
        .modifier(SeatLayerPickerCartLeaving(removing: removing.contains(seat.id)))
    }

    // MARK: - The seats as lines

    /// One seat as a line of its row's card, under a hairline: its number, its
    /// price and its buttons, and what the organizer said about it.
    private func line(of seat: Seat, palette: SeatLayerPickerPalette) -> some View {
        let ticket = seat.ticket
        // Over and under the words: with a line of them the seat is as high as
        // a touch target.
        let padY = (SeatLayerPickerSizeTokens.minimumHitTarget
            - SeatLayerPickerSizeTokens.cartLineHeight) / 2
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if ticket.unheld {
                    SeatLayerPickerDashedLine(color: palette.mutedText)
                } else {
                    Rectangle().fill(palette.divider)
                }
            }
            .frame(height: 1)
            .padding(.trailing, SeatLayerPickerSizeTokens.cartCardPadX)
            HStack(alignment: .top, spacing: 0) {
                HStack(
                    alignment: .firstTextBaseline,
                    spacing: SeatLayerPickerSizeTokens.cartCardMarkGap
                ) {
                    SeatLayerPickerCartMark(held: held, color: ticket.category?.color, palette: palette)
                        .seatLayerPickerCentredOnCartLine(dynamicTypeSize)
                    VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.cartNoteGap) {
                        SeatLayerPickerCartText(
                            offer: ticket.offer,
                            facts: Array(ticket.words.facts.dropFirst()),
                            palette: palette
                        )
                        .accessibilityLabel(ticket.spoken)
                        if !ticket.notes.isEmpty {
                            SeatLayerPickerCartNotes(
                                notes: ticket.notes,
                                divided: false,
                                palette: palette
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SeatLayerPickerCartAmount(text: ticket.amount, palette: palette)
                        .fixedSize()
                        .accessibilityHidden(true)
                }
                .padding(.vertical, padY)
                .contentShape(Rectangle())
                .onTapGesture { ticket.showOnMap(controller: controller) }
                // Beside the seat's number, whatever stands under it.
                if let open = open(ticket) {
                    SeatLayerPickerCartAction.view(
                        style.strings.text(.viewFromHere),
                        palette: palette,
                        action: open
                    )
                }
                SeatLayerPickerCartAction.remove(ticket, palette: palette) { onRemove(seat.id) }
                    .disabled(removing.contains(seat.id))
            }
        }
        .modifier(SeatLayerPickerCartLeaving(removing: removing.contains(seat.id)))
    }
}

private enum SeatLayerPickerCartChipMetrics {
    static let padX: Double = 11
    static let markGap: Double = 6
}

/// How wide a row's card is behind its leading padding.
private struct SeatLayerPickerCartRowWidthKey: PreferenceKey {
    static var defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// The look of a seat on its way out of the cart.
private struct SeatLayerPickerCartLeaving: ViewModifier {
    let removing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(removing ? SeatLayerPickerOpacityTokens.removing : 1)
            .animation(
                seatLayerPickerAnimation(.crossfade, reduceMotion: reduceMotion),
                value: removing
            )
    }
}
#endif
