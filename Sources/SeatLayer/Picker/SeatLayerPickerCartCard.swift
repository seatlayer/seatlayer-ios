#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

// A tapped cart card frames its seat at `seatLayerSheetRestoreFraction`,
// declared with the seat lift so the card and the lift agree on one resting place.

// tokens.json gap: the card's own blends — held ground 7 % accent, held border
// 45 % accent, facts ↔ amount gap 8, lock disc 17 pt with a 10 pt glyph.
enum SeatLayerPickerCartCardMetrics {
    static let heldGroundBlend: Double = 0.07
    static let heldBorderBlend: Double = 0.45
    static let markSize: Double = 9
    static let lockDisc: Double = 17
    static let lockGlyph: Double = 10
    static let amountGap: Double = 8
    /// Between the name and the mark of a ticket offer.
    static let offerGap: Double = 4
    /// How far a button's reach is moved up over the card's second line, so
    /// that all of it is inside the card while its glyph stays on the line.
    static let actionLift: Double = max(
        0,
        SeatLayerPickerSizeTokens.minimumHitTarget / 2
            - SeatLayerPickerSizeTokens.cartFactLineHeight / 2
            - SeatLayerPickerSizeTokens.cartCardPadY
    )
    /// The bin on the plate a swipe uncovers: a 16 pt glyph, 14 pt in from the
    /// removing edge.
    static let plateGlyph: Double = 16
    static let plateGlyphInset: Double = 14
    /// How deep the line over the notes is drawn.
    static let noteHairline: Double = 0.6
}

/// One ticket, on its own card, or one whole suite.
///
/// Two lines: the section behind its category's colour, then where in it the
/// ticket is, with the price and the ×. Neither line is ever cut; a longer one
/// wraps. The same card on every width.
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
        let text = self.text
        HStack(alignment: .firstTextBaseline, spacing: SeatLayerPickerSizeTokens.cartCardMarkGap) {
            mark(palette: palette)
                .seatLayerPickerCentredOnFirstLine(textSize: seatLayerPickerCardScaled(
                    SeatLayerPickerTypeTokens.cartCardName.size,
                    dynamicTypeSize: dynamicTypeSize
                ))
            VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.cartCardLineGap) {
                nameLine(text.name, palette: palette)
                secondLine(text.facts, palette: palette)
                if let place = suite?.placeText {
                    Text(place)
                        .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartCardPosition)
                        .foregroundColor(palette.mutedText)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, reservedForActions)
                }
                // A suite says nothing about one of its seats.
                if suite == nil { notes(palette: palette) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, SeatLayerPickerSizeTokens.cartCardPadX)
        .padding(.vertical, SeatLayerPickerSizeTokens.cartCardPadY)
        .frame(
            minHeight: SeatLayerPickerSizeTokens.cartCardMinHeight,
            alignment: .center
        )
        .background(ground(palette: palette))
        .clipShape(RoundedRectangle(cornerRadius: SeatLayerPickerSizeTokens.cartCardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: SeatLayerPickerSizeTokens.cartCardRadius)
                .stroke(border(palette: palette), lineWidth: 1)
        }
        .opacity(removing ? SeatLayerPickerOpacityTokens.removing : 1)
        .contentShape(Rectangle())
        .onTapGesture { frameThisSeat() }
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
        .accessibilityLabel(spokenIdentity(text))
        .accessibilityAction(named: Text(removeActionName)) { onRemove() }
        .accessibilityIdentifier("seatlayer-cart-card")
    }

    /// Whether this card may be pushed out of the list at all.
    ///
    /// A held card never is: those seats belong to a hold the host owns, and
    /// the card says so with a lock. Nor is one already on its way out.
    private var swipeable: Bool {
        !held && !removing
    }

    /// What VoiceOver offers as the card's own action, so the rotor reaches
    /// the removal without hunting for the ×.
    private var removeActionName: String {
        if leavesTogether {
            return style.strings.text(
                SeatLayerPickerPluralKeys.removeSeats,
                count: seat?.soldTogetherCount ?? 1
            )
        }
        return suite?.removeText ?? style.strings.text(.removeSeat)
    }

    /// Whether other seats leave the cart with this one.
    private var leavesTogether: Bool {
        suite == nil && (seat?.soldTogetherCount ?? 1) > 1
    }

    // MARK: - Words

    /// What this card says, worked out once from THIS line's own seat facts:
    /// a runtime that keys its cart lines by row gives every seat of the row
    /// the same key, so nothing the lines share may decide it.
    private var text: SeatLayerPickerCartCardText {
        let seat = self.seat
        return seatLayerPickerCartCardText(
            line: line,
            seat: seat,
            suite: suite,
            sectionCode: seatLayerPickerSectionCode(
                controller.snapshot,
                sectionLabel: line.sectionLabel ?? seat?.sectionLabel
            ),
            categoryLabel: category?.label,
            tierChoices: seat?.tiers?.count ?? category?.tiers.count ?? 0,
            strings: style.strings
        )
    }

    /// The section, and the mark of the ticket offer that sets the price.
    private func nameLine(_ name: String, palette: SeatLayerPickerPalette) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SeatLayerPickerCartCardMetrics.offerGap) {
            Text(name)
                .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartCardName)
                .foregroundColor(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: SeatLayerPickerSizeTokens.cartNameLineHeight)
            if let offer, offer.name != nil {
                SeatLayerPickerOfferMark(
                    earlyBird: offer.earlyBird,
                    ink: palette.accentInk(on: ground(palette: palette)),
                    palette: palette
                )
                .seatLayerPickerCentredOnFirstLine(textSize: seatLayerPickerCardScaled(
                    SeatLayerPickerTypeTokens.cartCardName.size,
                    dynamicTypeSize: dynamicTypeSize
                ))
            }
        }
        .padding(.trailing, SeatLayerPickerSizeTokens.cartCardPadX)
    }

    private var offer: SeatLayerPriceOffer? { controller.snapshot?.priceOffer(of: line) }

    /// Where the ticket is, what it costs, and the buttons at the end of the
    /// line. The words are quiet and the values in the ink; a line too long for
    /// the card wraps between two facts.
    private func secondLine(
        _ facts: [SeatLayerPickerCartFact],
        palette: SeatLayerPickerPalette
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            factsText(facts, palette: palette)
                .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartCardPosition)
                .foregroundColor(palette.mutedText)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(amount)
                .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartCardAmount)
                .foregroundColor(palette.text)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, SeatLayerPickerCartCardMetrics.amountGap)
        }
        .frame(minHeight: SeatLayerPickerSizeTokens.cartFactLineHeight)
        .padding(.trailing, reservedForActions)
        .overlay(alignment: .trailing) {
            HStack(spacing: 0) {
                eyeButton(palette: palette)
                removeButton(palette: palette)
            }
            .offset(y: -SeatLayerPickerCartCardMetrics.actionLift)
        }
    }

    private func factsText(
        _ facts: [SeatLayerPickerCartFact],
        palette: SeatLayerPickerPalette
    ) -> Text {
        var line = Text(verbatim: "")
        for (index, fact) in facts.enumerated() {
            if index > 0 { line = line + Text(verbatim: "\u{00a0}· ") }
            if fact.value.isEmpty {
                line = line + Text(verbatim: fact.word)
                continue
            }
            if !fact.word.isEmpty {
                line = line + Text(verbatim: seatLayerPickerKeptTogether(fact.word + " "))
            }
            line = line + Text(verbatim: fact.value)
                .fontWeight(Font.Weight.seatLayerPickerWeight(SeatLayerPickerTypeTokens.cartCardValue.weight))
                .foregroundColor(palette.text)
        }
        return line
    }

    /// The width the buttons take at the end of the second line.
    private var reservedForActions: Double {
        SeatLayerPickerSizeTokens.minimumHitTarget * (offersSeatView ? 2 : 1)
    }

    private var category: SeatLayerPickerCategory? {
        controller.snapshot?.categories.first { $0.key == line.categoryKey }
    }

    /// The ticket's price. A suite has the price the page gives for the whole
    /// of it, and none until the page has said it.
    private var amount: String {
        if let suite {
            return suite.price.map {
                seatLayerPickerMoney($0, currency: suite.currency ?? line.currency, style: style)
            } ?? ""
        }
        return seatLayerPickerMoney(line.total, currency: line.currency, style: style)
    }

    private func spokenIdentity(_ text: SeatLayerPickerCartCardText) -> String {
        // The category is a colour on the card, so it is named here.
        let kind = category?.label ?? ""
        var parts = [text.name]
        if suite == nil, kind.lowercased() != text.name.lowercased() { parts.append(kind) }
        parts += text.facts.map(\.text)
        parts += [suite?.placeText ?? "", offer?.name ?? "", amount]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The seat this line stands for, where the runtime still reports it.
    private var seat: SelectedSeat? {
        let selection = controller.snapshot?.selection ?? []
        if let seatId = line.seatId, let match = selection.first(where: { $0.id == seatId }) {
            return match
        }
        return selection.first { $0.label == line.label }
    }

    /// The words a seat's own attributes earn, said once, on the card.
    @ViewBuilder
    private func notes(palette: SeatLayerPickerPalette) -> some View {
        let rows = seat.map { seatLayerCartNotes(for: $0, strings: style.strings) } ?? []
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.cartNoteGap) {
                Rectangle()
                    .fill(palette.divider.opacity(SeatLayerPickerCartCardMetrics.noteHairline))
                    .frame(height: 1)
                    .padding(.bottom, SeatLayerPickerSizeTokens.cartNoteGap)
                ForEach(rows, id: \.key) { row in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.title)
                            .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartNoteTitle)
                            .foregroundColor(noteInk(row.tone, palette: palette))
                        if let note = row.note {
                            Text(note)
                                .seatLayerPickerFont(SeatLayerPickerTypeTokens.cartNoteText)
                                .foregroundColor(palette.mutedText)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(
                        row.note.map { "\(row.title): \($0)" } ?? row.title
                    )
                }
            }
            .padding(.top, SeatLayerPickerSizeTokens.cartNotePadTop)
            .padding(.trailing, SeatLayerPickerSizeTokens.cartCardPadX)
        }
    }

    private func noteInk(
        _ tone: SeatLayerSeatNoteTone,
        palette: SeatLayerPickerPalette
    ) -> Color {
        switch tone {
        case .warn: return palette.warnText
        case .premium: return palette.premiumText
        case .access, .note, .place: return palette.text
        }
    }

    // MARK: - Marks and grounds

    /// A lock is not a colour: a held ticket wears the lock, and the wash is
    /// only there so the lock has somewhere to sit.
    @ViewBuilder
    private func mark(palette: SeatLayerPickerPalette) -> some View {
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
                color: categoryInk(fallback: palette.accent),
                palette: palette,
                size: SeatLayerPickerCartCardMetrics.markSize
            )
        }
    }

    private func ground(palette: SeatLayerPickerPalette) -> Color {
        held
            ? palette.surface.seatLayerPickerBlended(
                with: palette.accent,
                amount: SeatLayerPickerCartCardMetrics.heldGroundBlend
            )
            : palette.surface
    }

    private func border(palette: SeatLayerPickerPalette) -> Color {
        held
            ? palette.divider.seatLayerPickerBlended(
                with: palette.accent,
                amount: SeatLayerPickerCartCardMetrics.heldBorderBlend
            )
            : palette.divider
    }

    private func categoryInk(fallback: Color) -> Color {
        guard let raw = category?.color, let color = UIColor(slHex: raw) else { return fallback }
        return Color(uiColor: color)
    }

    // MARK: - Controls

    /// The eye is withheld unless the host allows it, the runtime advertises
    /// it, and this seat actually has a photograph behind it.
    @ViewBuilder
    private func eyeButton(palette: SeatLayerPickerPalette) -> some View {
        if offersSeatView, let seat {
            Button {
                runPickerAction(controller) {
                    _ = try await controller.openSeatView(seat.id)
                    presentation.recordSeatViewOpened(seat)
                }
            } label: {
                Image(systemName: "eye")
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.cartActionIconSize * 0.8,
                        weight: .semibold
                    )
                    .offset(y: SeatLayerPickerCartCardMetrics.actionLift)
                    .frame(
                        width: SeatLayerPickerSizeTokens.minimumHitTarget,
                        height: SeatLayerPickerSizeTokens.minimumHitTarget
                    )
            }
            .buttonStyle(.plain)
            .foregroundColor(palette.mutedText)
            .accessibilityLabel(style.strings.text(.viewFromHere))
            .accessibilityIdentifier("seatlayer-cart-card-view")
        }
    }

    private var offersSeatView: Bool {
        guard suite == nil, let seat else { return false }
        return canOpenSeatView(seat)
    }

    private func canOpenSeatView(_ seat: SelectedSeat) -> Bool {
        style.options.enableSeatView
            && controller.supportsSeatView
            && controller.snapshot?.capabilities.contains("seatView") == true
            && seat.seatViewThumb != nil
    }

    /// A line keeps its × while the host owns the hold: the ticket is still
    /// the buyer's to drop, and the refusal belongs to the command, not to a
    /// control that quietly disappears.
    private func removeButton(palette: SeatLayerPickerPalette) -> some View {
        Button(action: onRemove) {
            Image(systemName: "xmark")
                // The symbol fills its size, where the size is that of the box
                // a glyph is drawn in.
                .seatLayerPickerFont(
                    size: SeatLayerPickerSizeTokens.cartActionIconSize * 0.72,
                    weight: .semibold
                )
                .offset(y: SeatLayerPickerCartCardMetrics.actionLift)
                .frame(
                    width: SeatLayerPickerSizeTokens.minimumHitTarget,
                    height: SeatLayerPickerSizeTokens.minimumHitTarget
                )
        }
        .buttonStyle(.plain)
        .foregroundColor(palette.mutedText)
        .disabled(removing)
        .accessibilityLabel(
            // Several seats are not named after one of them.
            (leavesTogether
                ? [removeActionName]
                : [removeActionName, text.name, suite == nil ? line.seatNumber ?? "" : ""])
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        )
        .accessibilityIdentifier("seatlayer-cart-card-remove")
    }

    /// Tapping the card takes the buyer to the seat on the map. The sheet
    /// stays exactly where they put it.
    private func frameThisSeat() {
        guard let seatId = line.seatId ?? seat?.id else { return }
        Task { @MainActor in
            await controller.frameSeat(seatId, fraction: seatLayerSheetRestoreFraction)
        }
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
