#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

// The parts that a ticket has on a card of its own and on the card of its row.

// tokens.json gap: the card's own blends — held ground 7 % accent, held border
// 45 % accent, lock disc 17 pt with a 10 pt glyph.
enum SeatLayerPickerCartCardMetrics {
    static let heldGroundBlend: Double = 0.07
    static let heldBorderBlend: Double = 0.45
    static let markSize: Double = 9
    static let lockDisc: Double = 17
    static let lockGlyph: Double = 10
    /// Between a price and the mark of its offer.
    static let offerGap: Double = 4
    /// The bin on the plate a swipe uncovers: a 16 pt glyph, 14 pt in from the
    /// removing edge.
    static let plateGlyph: Double = 16
    static let plateGlyphInset: Double = 14
}

/// One ticket of the cart, with everything its card says.
struct SeatLayerPickerCartTicket {
    let line: SeatLayerPickerCartLine
    let suite: SeatLayerPickerSuite?
    /// The seat the line stands for, where the page still reports it.
    let seat: SelectedSeat?
    let category: SeatLayerPickerCategory?
    let words: SeatLayerPickerCartCardText
    /// The price in words. A suite has the price the page gives for the whole
    /// of it, and none until the page has said it.
    let amount: String
    let offer: SeatLayerPriceOffer?
    let notes: [SeatLayerSeatNote]
    /// The words of its ×.
    let removeWords: String
    /// What a screen reader says for "Change" on a table that takes a number of
    /// guests; nil for every other ticket.
    let changeLabel: String?
    /// Whether the picker holds other tickets of the cart and not this one: the
    /// buyer chose it after the hold. With a hold of the host's the lock says
    /// which tickets are on it, and the others need no mark.
    let unheld: Bool

    init(
        line: SeatLayerPickerCartLine,
        suite: SeatLayerPickerSuite?,
        snapshot: SeatLayerPickerSnapshot?,
        style: SeatLayerPickerStyleEnvironment
    ) {
        let strings = style.strings
        let selection = snapshot?.selection ?? []
        let seat = line.seatId.flatMap { id in selection.first { $0.id == id } }
            ?? selection.first { $0.label == line.label }
        let category = snapshot?.categories.first { $0.key == line.categoryKey }
        self.line = line
        self.suite = suite
        self.seat = seat
        self.category = category
        unheld = line.held == false && snapshot?.hold.owner != "host"
        // From this line's own seat facts: a runtime that keys its cart lines
        // by row gives every seat of the row the same key, so nothing the lines
        // share may decide it.
        words = seatLayerPickerCartCardText(
            line: line,
            seat: seat,
            suite: suite,
            sectionCode: seatLayerPickerSectionCode(
                snapshot,
                sectionLabel: line.sectionLabel ?? seat?.sectionLabel
            ),
            categoryLabel: category?.label,
            tierChoices: seat?.tiers?.count ?? category?.tiers.count ?? 0,
            strings: strings
        )
        if let suite {
            amount = suite.price.map {
                seatLayerPickerMoney($0, currency: suite.currency ?? line.currency, style: style)
            } ?? ""
        } else {
            amount = seatLayerPickerMoney(line.total, currency: line.currency, style: style)
        }
        offer = snapshot?.priceOffer(of: line)
        // A suite says nothing about one of its seats.
        notes = suite == nil ? seat.map { seatLayerCartNotes(for: $0, strings: strings) } ?? [] : []
        if suite == nil, let seat, seatLayerPickerGuestsCanChange(seat, snapshot: snapshot) {
            changeLabel = strings.text(.changeWord) + ": "
                + ([words.name] + words.facts.map(\.text)).joined(separator: ", ")
        } else {
            changeLabel = nil
        }
        let together = suite == nil ? seat?.soldTogetherCount ?? 1 : 1
        if together > 1 {
            removeWords = strings.text(SeatLayerPickerPluralKeys.removeSeats, count: together)
        } else if line.objectType == "ga" {
            removeWords = strings.text(SeatLayerPickerPluralKeys.removeTickets, count: line.quantity)
        } else {
            removeWords = suite?.removeText ?? strings.text(.removeSeat)
        }
    }

    /// Whether other seats leave the cart with this one.
    private var leavesTogether: Bool { suite == nil && (seat?.soldTogetherCount ?? 1) > 1 }

    /// What a screen reader says for the ×. Several seats are not named after
    /// one of them.
    var spokenRemoval: String {
        (leavesTogether
            ? [removeWords]
            : [removeWords, words.name, suite == nil ? line.seatNumber ?? "" : ""])
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// What a screen reader says for the ticket.
    var spoken: String {
        // The category is a colour on the card, so it is named here.
        let kind = category?.label ?? ""
        var parts = [words.name]
        if suite == nil, kind.lowercased() != words.name.lowercased() { parts.append(kind) }
        parts += words.facts.map(\.text)
        parts += [suite?.placeText ?? "", offer?.name ?? "", amount]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Opens the photo from the seat. Nil unless the app allows it, the page
    /// can, and the seat has one.
    @MainActor
    func openView(
        controller: SeatLayerPickerController,
        presentation: SeatLayerPickerPresentationModel,
        style: SeatLayerPickerStyleEnvironment
    ) -> (() -> Void)? {
        guard suite == nil, let seat, seat.seatViewThumb != nil,
              style.options.enableSeatView, controller.supportsSeatView,
              controller.snapshot?.capabilities.contains("seatView") == true else { return nil }
        return {
            runPickerAction(controller) {
                _ = try await controller.openSeatView(seat.id)
                presentation.recordSeatViewOpened(seat)
            }
        }
    }

    /// Takes the buyer to the seat on the map. The sheet stays exactly where
    /// they put it.
    @MainActor
    func showOnMap(controller: SeatLayerPickerController) {
        guard let seatId = line.seatId ?? seat?.id else { return }
        Task { @MainActor in
            await controller.frameSeat(seatId, fraction: seatLayerSheetRestoreFraction)
        }
    }
}

/// What a card says, as one run of text: "**Stalls B** · Row **D** · Seat **4**".
///
/// The words are quiet, and the place and the values are in the ink. A text too
/// long for its card wraps between two facts, and nothing is cut.
struct SeatLayerPickerCartText: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The place, or nothing for a seat whose card has named it already.
    var name = ""
    /// The offer that sets the price: its mark stands after the name, or after
    /// the facts where there is none.
    var offer: SeatLayerPriceOffer?
    /// Where in the place.
    var facts: [SeatLayerPickerCartFact] = []
    /// Whether the words are in the ink too, as the heading of a row's card.
    var plain = false
    let palette: SeatLayerPickerPalette

    var body: some View {
        text
            .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartText)
            .foregroundColor(palette.mutedText)
            .monospacedDigit()
            .multilineTextAlignment(.leading)
            .lineSpacing(seatLayerPickerCartLineSpacing)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: SeatLayerPickerSizeTokens.cartLineHeight)
    }

    private var text: Text {
        var line = Text(verbatim: "")
        if !name.isEmpty { line = marked(ink(name)) }
        for (index, fact) in facts.enumerated() {
            if index > 0 || !name.isEmpty { line = line + Text(verbatim: "\u{00a0}· ") }
            if fact.value.isEmpty {
                line = line + (plain ? ink(fact.word) : Text(verbatim: fact.word))
                continue
            }
            if !fact.word.isEmpty {
                let word = seatLayerPickerKeptTogether(fact.word + " ")
                line = line + (plain ? ink(word) : Text(verbatim: word))
            }
            line = line + ink(fact.value)
        }
        return name.isEmpty ? marked(line) : line
    }

    /// `words`, and the mark of the offer behind them.
    private func marked(_ words: Text) -> Text {
        guard let offer, offer.name != nil else { return words }
        return words + mark(of: offer)
    }

    private func ink(_ words: String) -> Text {
        Text(verbatim: words)
            .fontWeight(.seatLayerPickerWeight(SeatLayerPickerTypeTokens.cartValue.weight))
            .foregroundColor(palette.text)
    }

    /// The mark in the line of words, in the middle of its capitals.
    private func mark(of offer: SeatLayerPriceOffer) -> Text {
        let size = CGFloat(SeatLayerPickerSizeTokens.offerMarkSize)
        let capitals = UIFont.systemFont(ofSize: seatLayerPickerCartScaled(
            SeatLayerPickerTypeTokens.cartText.size,
            dynamicTypeSize: dynamicTypeSize
        )).capHeight
        return Text(verbatim: "\u{00a0}")
            + Text(Image(uiImage: seatLayerPickerOfferMarkImage(
                earlyBird: offer.earlyBird,
                ink: palette.accentInk(on: palette.surface),
                palette: palette,
                size: size
            )))
            .baselineOffset((capitals - size) / 2)
    }
}

/// What is added between the lines of a card's words, so that they stand
/// `cartLineHeight` apart.
private let seatLayerPickerCartLineSpacing = max(
    0,
    CGFloat(SeatLayerPickerSizeTokens.cartLineHeight)
        - UIFont.systemFont(ofSize: CGFloat(SeatLayerPickerTypeTokens.cartText.size)).lineHeight
)

/// `size` points as the cart draws them at the buyer's text size.
func seatLayerPickerCartScaled(_ size: Double, dynamicTypeSize: DynamicTypeSize) -> CGFloat {
    UIFontMetrics(forTextStyle: .body).scaledValue(
        for: CGFloat(size),
        compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(
            min(dynamicTypeSize, seatLayerPickerSheetTypeCeiling)
        ))
    )
}

/// How wide `text` draws on one line of a cart card in the weight of its
/// values.
func seatLayerPickerCartTextWidth(
    _ text: String,
    dynamicTypeSize: DynamicTypeSize,
    boldText: Bool
) -> Double {
    let font = UIFont.monospacedDigitSystemFont(
        ofSize: seatLayerPickerCartScaled(
            SeatLayerPickerTypeTokens.cartValue.size,
            dynamicTypeSize: dynamicTypeSize
        ),
        // Bold Text draws a weight one step heavier.
        weight: boldText ? .black : .bold
    )
    return Double((text as NSString).size(withAttributes: [.font: font]).width.rounded(.up))
}

/// The price at the end of a line. It is never cut: what stands before the
/// amount wraps above it.
struct SeatLayerPickerCartAmount: View {
    /// The ticket type of the seats that cost it.
    var lead = ""
    let text: String
    let palette: SeatLayerPickerPalette

    var body: some View {
        Text(verbatim: seatLayerPickerCartAmountWords(lead: lead, text: text))
            .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartAmount)
            .foregroundColor(palette.text)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .frame(minHeight: SeatLayerPickerSizeTokens.cartLineHeight)
    }
}

/// "Child · 2 × €40", with a break only before the amount.
func seatLayerPickerCartAmountWords(lead: String, text: String) -> String {
    let amount = seatLayerPickerKeptTogether(text)
    return lead.isEmpty ? amount : "\(lead)\u{00a0}· \(amount)"
}

/// What stands at the head of a ticket: its category's colour, or the lock of
/// one the server has already set aside.
///
/// A lock is not a colour: a held ticket wears the lock, and the wash is only
/// there so the lock has somewhere to sit.
struct SeatLayerPickerCartMark: View {
    let held: Bool
    let color: String?
    let palette: SeatLayerPickerPalette

    static func width(held: Bool) -> Double {
        held ? SeatLayerPickerCartCardMetrics.lockDisc : SeatLayerPickerCartCardMetrics.markSize
    }

    var body: some View {
        if held {
            ZStack {
                Circle()
                    .fill(palette.accent.opacity(SeatLayerPickerCartCardMetrics.heldBorderBlend))
                    .frame(
                        width: SeatLayerPickerCartCardMetrics.lockDisc,
                        height: SeatLayerPickerCartCardMetrics.lockDisc
                    )
                Image(systemName: "lock.fill")
                    .seatLayerPickerFont(
                        size: SeatLayerPickerCartCardMetrics.lockGlyph,
                        weight: .bold
                    )
                    .foregroundColor(palette.onAccent)
            }
            .accessibilityHidden(true)
        } else {
            SeatLayerPickerCategoryDot(
                color: color.flatMap(UIColor.init(slHex:)).map(Color.init(uiColor:)) ?? palette.accent,
                palette: palette,
                size: SeatLayerPickerCartCardMetrics.markSize
            )
        }
    }
}

/// One of a ticket's buttons: the glyph stays small, the target does not.
struct SeatLayerPickerCartAction: View {
    let symbol: String
    let size: Double
    let label: String
    let identifier: String
    let palette: SeatLayerPickerPalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .seatLayerPickerFont(size: size, weight: .semibold)
                .frame(
                    width: SeatLayerPickerSizeTokens.minimumHitTarget,
                    height: SeatLayerPickerSizeTokens.minimumHitTarget
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(palette.mutedText)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

extension SeatLayerPickerCartAction {
    /// The × of a ticket. The symbol fills its size, where `box` is that of the
    /// box a glyph is drawn in.
    static func remove(
        _ ticket: SeatLayerPickerCartTicket,
        box: Double = SeatLayerPickerSizeTokens.cartActionIconSize,
        palette: SeatLayerPickerPalette,
        action: @escaping () -> Void
    ) -> SeatLayerPickerCartAction {
        SeatLayerPickerCartAction(
            symbol: "xmark",
            size: box * 0.72,
            label: ticket.spokenRemoval,
            identifier: "seatlayer-cart-card-remove",
            palette: palette,
            action: action
        )
    }

    /// The eye that opens the view from a seat.
    static func view(
        _ words: String,
        palette: SeatLayerPickerPalette,
        action: @escaping () -> Void
    ) -> SeatLayerPickerCartAction {
        SeatLayerPickerCartAction(
            symbol: "eye",
            size: SeatLayerPickerSizeTokens.cartActionIconSize * 0.8,
            label: words,
            identifier: "seatlayer-cart-card-view",
            palette: palette,
            action: action
        )
    }
}

/// "Change", behind the guests of a table: a small outlined button in the middle
/// of a whole touch target.
struct SeatLayerPickerCartChange: View {
    let words: String
    let label: String
    let palette: SeatLayerPickerPalette
    let action: () -> Void

    /// The room beside it, which takes a press as well.
    private static let reach: Double = 7

    var body: some View {
        Button(action: action) {
            Text(words)
                .seatLayerPickerFont(
                    size: SeatLayerPickerTypeTokens.cartText.size - 1,
                    weight: .semibold
                )
                .foregroundColor(palette.text)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .overlay { Capsule().strokeBorder(palette.divider, lineWidth: 1) }
                .padding(.horizontal, Self.reach)
                .frame(minHeight: SeatLayerPickerSizeTokens.minimumHitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(label)
        .accessibilityIdentifier("seatlayer-cart-card-change")
    }
}

/// The words a seat's own attributes earn, said once, under its line.
struct SeatLayerPickerCartNotes: View {
    let notes: [SeatLayerSeatNote]
    /// Whether a hairline parts them from the line above.
    var divided = true
    let palette: SeatLayerPickerPalette

    var body: some View {
        VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.cartNoteGap) {
            if divided {
                Rectangle()
                    .fill(palette.divider)
                    .frame(height: 1)
                    .padding(.bottom, SeatLayerPickerSizeTokens.cartNoteGap)
            }
            ForEach(notes, id: \.key) { row in
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title)
                        .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartNoteTitle)
                        .foregroundColor(ink(row.tone))
                    if let note = row.note {
                        Text(note)
                            .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartNoteText)
                            .foregroundColor(palette.mutedText)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(row.note.map { "\(row.title): \($0)" } ?? row.title)
            }
        }
    }

    private func ink(_ tone: SeatLayerSeatNoteTone) -> Color {
        switch tone {
        case .warn: return palette.warnText
        case .premium: return palette.premiumText
        case .access, .note, .place: return palette.text
        }
    }
}

extension View {
    /// The box of a cart card. A held one has a wash of the accent and a warmer
    /// border. A dashed one is a ticket that nobody keeps for the buyer yet.
    func seatLayerPickerCartCardBox(
        held: Bool,
        dashed: Bool = false,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: SeatLayerPickerSizeTokens.cartCardRadius)
        let ground = held
            ? palette.surface.seatLayerPickerBlended(
                with: palette.accent,
                amount: SeatLayerPickerCartCardMetrics.heldGroundBlend
            )
            : palette.surface
        let border = held
            ? palette.divider.seatLayerPickerBlended(
                with: palette.accent,
                amount: SeatLayerPickerCartCardMetrics.heldBorderBlend
            )
            : palette.divider
        return background(ground)
            .clipShape(shape)
            .overlay {
                if dashed {
                    SeatLayerPickerDashedOutline(
                        radius: SeatLayerPickerSizeTokens.cartCardRadius,
                        color: palette.mutedText
                    )
                } else {
                    shape.stroke(border, lineWidth: 1)
                }
            }
    }

    /// Centres this mark on the first line of a cart card's words, in a stack
    /// aligned on the first baseline.
    func seatLayerPickerCentredOnCartLine(_ dynamicTypeSize: DynamicTypeSize) -> some View {
        seatLayerPickerCentredOnFirstLine(textSize: seatLayerPickerCartScaled(
            SeatLayerPickerTypeTokens.cartText.size,
            dynamicTypeSize: dynamicTypeSize
        ))
    }
}
#endif
