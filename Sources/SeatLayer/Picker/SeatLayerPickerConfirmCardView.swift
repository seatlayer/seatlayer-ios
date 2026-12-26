#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// What the card's two answers report back to a host composing it by hand.
public enum SeatLayerPickerConfirmationAction: Sendable, Equatable {
    case confirm
    case cancel
    case remove
    case seatView
    case venue3D
}

/// The card about a seat the buyer has pressed.
///
/// It is read top to bottom as one question: how it looks from there, where the
/// seat is, what it is called and what it costs, what there is to know about
/// it, and then the answer. It can ask about several seats beside each other
/// too, where the page can find them, and how many come to a table that is sold
/// as one. Where a `SeatLayerPickerTablePrompt` stands in the same layout, it
/// leaves such a table to that.
///
/// The same card asks the opposite question over a seat the buyer taps a second
/// time. Deliberately not a separate surface: a buyer taps a seat and expects
/// the thing that seat's tap always produces.
public struct SeatLayerPickerSeatConfirmation: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardSubject) private var given
    private let maxHeight: Double?
    private let asksForGuests: Bool
    private let onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)?

    /// - Parameters:
    ///   - maxHeight: the room a layout of your own gives the card, in points
    ///     (see `seatLayerConfirmCardRoom`). Without it the card takes at most
    ///     72% of the screen. Past the room the view leaves the card first, and
    ///     then its words scroll above its buttons.
    ///   - asksForGuests: whether the card asks how many come to a table that takes
    ///     a number of guests. Set it to false where your layout asks that itself:
    ///     the table stays in `pendingTable` until `confirmTable(_:)`.
    ///   - onAction: hears what the buyer did, once for each seat.
    public init(
        maxHeight: Double? = nil,
        asksForGuests: Bool = true,
        onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)? = nil
    ) {
        self.maxHeight = maxHeight
        self.asksForGuests = asksForGuests
        self.onAction = onAction
    }

    public var body: some View {
        let _ = asksForGuests ? () : presentation.startTables(askedBy: .app)
        // The layer around the card says what it is about, and says it once more
        // while the card goes: an answered card leaves as it was.
        if let subject = given ?? seatLayerPickerCardQuestion(
            presentation: presentation,
            controller: controller,
            options: style.options
        ) {
            SeatLayerPickerConfirmationCard(
                subject: subject,
                maxHeight: maxHeight,
                picture: presentation.seatViewPicture,
                onAction: onAction
            )
            // A card asking about a second seat is a second card.
            .id(subject.id)
            .onAppear { presentation.seatCardStands() }
        }
    }
}

/// What a card asks about, and which of its two questions it asks.
struct SeatLayerPickerCardSubject: Equatable {
    /// The seat the buyer has pressed.
    let seat: SelectedSeat
    let question: SeatLayerPickerCardQuestion
    /// The seats beside it that the card asks about too.
    var others: [SelectedSeat] = []
    /// The whole suite the seat stands for.
    var suite: SeatLayerPickerSuite?
    /// The ticket type chosen on the card; nil for the seat's own.
    var tierId: String?
    /// How many seats beside each other there are and can be; nil where the
    /// card can ask about one alone.
    var together: SeatLayerPickerTogetherCount?
    /// Who comes, where it is a table that takes a number of guests.
    var party: SeatLayerPickerTableParty?
    /// Whether they are in the cart already, and the card only still says so.
    var added = false

    var id: String { "\(seat.id):\(seat.label):\(question.rawValue)" }

    /// Every seat it is about, the pressed one first.
    var seats: [SelectedSeat] { [seat] + others }
}

private struct SeatLayerPickerCardSubjectKey: EnvironmentKey {
    static let defaultValue: SeatLayerPickerCardSubject? = nil
}

extension EnvironmentValues {
    /// What the card in this layer is about.
    var seatLayerPickerCardSubject: SeatLayerPickerCardSubject? {
        get { self[SeatLayerPickerCardSubjectKey.self] }
        set { self[SeatLayerPickerCardSubjectKey.self] = newValue }
    }
}

/// Which question, if any, the picker is asking right now.
///
/// A card that says "Added" stays until it has said so. After it, a seat
/// waiting to be ADDED outranks a retap: the buyer's most recent tap is the one
/// they are waiting on an answer for. A seat nobody can take raises no card at
/// all, and neither does a read-only picker. The card of a suite sold on
/// request stands in the same place, so while it is up no seat's card is.
@MainActor
func seatLayerPickerCardQuestion(
    presentation: SeatLayerPickerPresentationModel,
    controller: SeatLayerPickerController,
    options: SeatLayerPickerOptions
) -> SeatLayerPickerCardSubject? {
    guard !options.readOnly else { return nil }
    // The panorama is the seat's own view: it answers the same question this
    // card asks, so the card stands down for it. The 3D venue does not — the
    // buyer is still looking at a seat from outside it.
    guard controller.seatView?.hasContent != true else { return nil }
    guard controller.suiteRequest == nil else { return nil }
    let snapshot = controller.snapshot
    let offersMore = options.seatCard.showSeatsTogether
    if let receipt = presentation.receipt, let seat = receipt.seats.first {
        return SeatLayerPickerCardSubject(
            seat: seat,
            question: .add,
            others: Array(receipt.seats.dropFirst()),
            suite: snapshot?.suite(of: seat),
            together: offersMore && receipt.most > 1
                ? SeatLayerPickerTogetherCount(count: receipt.seats.count, most: receipt.most)
                : nil,
            party: receipt.party,
            added: true
        )
    }
    let seat: SelectedSeat
    var question = SeatLayerPickerCardQuestion.add
    if let pending = presentation.pendingSeat ?? presentation.tableForSeatCard {
        seat = pending
    } else if let candidate = presentation.candidateSeat {
        seat = candidate
        if presentation.cardIntent == .remove { question = .remove }
    } else {
        return nil
    }
    guard seatLayerPickerMayAskAboutSeat(
        seat,
        holdActive: snapshot?.hold.active ?? false
    ) else { return nil }
    guard seatLayerPickerCategoryIsSelectable(seat, in: snapshot) else { return nil }
    guard question == .add else {
        let leaving = snapshot?.seatsSold(with: seat) ?? [seat]
        return SeatLayerPickerCardSubject(
            seat: leaving.first ?? seat,
            question: .remove,
            others: Array(leaving.dropFirst()),
            suite: snapshot?.suite(of: seat),
            party: presentation.tableParty(of: seat, inCart: true)
        )
    }
    let seats = presentation.seatsAskedAbout(with: seat)
    let together = offersMore ? presentation.together(on: seat) : nil
    return SeatLayerPickerCardSubject(
        seat: seats.first ?? seat,
        question: .add,
        others: Array(seats.dropFirst()),
        suite: snapshot?.suite(of: seat),
        tierId: presentation.pendingTierId,
        together: together.flatMap { together in
            together.most > 1
                ? SeatLayerPickerTogetherCount(
                    count: presentation.askedSeats ?? seats.count,
                    most: together.most
                )
                : nil
        },
        party: presentation.tableParty(of: seat)
    )
}

/// What the card says, and what a press on it does.
struct SeatLayerPickerConfirmationCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardStyles) private var slots
    @Environment(\.seatLayerOnSeatConfidence) private var onSeatConfidence
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.seatLayerPickerWideLayout) private var pickerWide
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.seatLayerBuyerAssetLoader) private var loader

    let subject: SeatLayerPickerCardSubject
    /// The room a layout of the app's own gives the card.
    let maxHeight: Double?
    /// What the seat sees.
    @ObservedObject var picture: SeatLayerPickerSeatViewPicture
    let onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)?

    /// Whether an answer is already on its way, so a second one is ignored: a
    /// push and a press can land in the same frame.
    @State private var answering = false

    var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        let source = viewSource
        SeatLayerPickerCardShell(
            palette: palette,
            wide: pickerWide == true,
            overMap: !immersive,
            maxHeight: maxHeight,
            spoken: seatLayerPickerCardSentence(
                names,
                price: price.map { money($0.total, $0.currency) },
                strings: style.strings
            ),
            identifier: "seatlayer-confirmation",
            answerLabels: answerLabels,
            onAnswer: answer,
            onClose: busy ? nil : { await cancel() },
            look: look,
            other: removeTable,
            hasView: source != nil
        ) {
            if let source { view(from: source, palette: palette) }
        } head: { besideClose, width in
            SeatLayerPickerSeatCardHead(
                names: names,
                color: shows.showCategory ? categoryColor ?? palette.accent : nil,
                price: price.map { money($0.total, $0.currency) },
                each: eachPrice,
                besideClose: besideClose,
                width: width,
                palette: palette
            )
        } parts: {
            parts(palette: palette)
        } answer: {
            SeatLayerPickerCardPrimary(
                label: added ? style.strings.text(.added) : primaryLabel,
                palette: palette,
                style: slots.primaryButton,
                quiet: removing && !changesGuests,
                added: added && !reduceMotion,
                answering: answering,
                action: busy ? nil : { answer() }
            )
        }
    }

    // MARK: - The view and the way to look

    private func view(
        from source: SeatLayerPickerSeatViewSource,
        palette: SeatLayerPickerPalette
    ) -> some View {
        SeatLayerPickerSeatViewLead(
            source: source,
            picture: picture,
            palette: palette,
            strings: style.strings,
            sightlineMetres: source.isPhotograph ? seat.sightlineMetres : nil,
            look: look,
            pillStyle: slots.pill,
            onPress: busy ? nil : { inspect(source.isPhotograph ? .seatView : .venue3D) }
        )
    }

    /// The picture the card opens with, or nil for a card without one.
    private var viewSource: SeatLayerPickerSeatViewSource? {
        controller.seatViewSource(
            for: seat,
            options: style.options,
            loader: loader,
            missed: picture.missed
        )
    }

    /// The one way to look first: around the seat in 3D, or the view from it.
    private var look: SeatLayerPickerCardLook? {
        let strings = style.strings
        if controller.cardOffersVenue3D(style.options), !controller.isSeated(at: seat) {
            return SeatLayerPickerCardLook(
                symbol: "cube",
                label: strings.text(.lookAround),
                name: strings.text(.lookAround),
                action: busy ? nil : { inspect(.venue3D) }
            )
        }
        // On the phone's map the view is offered only where the venue has a
        // photograph of it.
        guard controller.cardOffersSeatView(style.options),
              immersive || pickerWide == true || hasPhotograph else { return nil }
        return SeatLayerPickerCardLook(
            symbol: "eye",
            label: strings.text(.viewFromHere),
            name: strings.text(.viewFromThisSeat),
            action: busy ? nil : { inspect(.seatView) }
        )
    }

    /// The way out of the cart for a table whose guests the card asks about.
    private var removeTable: SeatLayerPickerCardLook? {
        guard changesGuests else { return nil }
        let words = style.strings.text(.removeTable)
        return SeatLayerPickerCardLook(
            symbol: nil,
            label: words,
            name: words,
            identifier: "seatlayer-confirmation-remove-table",
            action: busy ? nil : { remove() }
        )
    }

    private var hasPhotograph: Bool {
        controller.supportsSeatViewThumbnails && seat.usableSeatViewThumb != nil
    }

    // MARK: - What it says under the first lines

    @ViewBuilder
    private func parts(palette: SeatLayerPickerPalette) -> some View {
        let notes = notes
        if !notes.isEmpty { SeatLayerPickerSeatNotes(rows: notes) }
        if tiers.count > 1 {
            tierPicker(palette: palette)
        } else if let guidance = loneTierGuidance {
            Text(guidance)
                .seatLayerPickerCardText(.noteDetail)
                .foregroundColor(palette.mutedText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let confidence, let headline = confidence.headline {
            SeatLayerPickerCardBox(
                words: headline,
                detail: confidence.modeledTarget ?? confidence.reality,
                palette: palette,
                // Without an app to open it the passport is a sentence, and no
                // button.
                trailing: onSeatConfidence == nil ? nil : style.strings.text(.passport),
                action: onSeatConfidence.map { open in { open(seat, confidence) } }
            )
            .accessibilityIdentifier("seatlayer-confirmation-passport")
        }
        let own = shows.words(for: seat, question: subject.question)
        if let title = own.first {
            SeatLayerPickerCardBox(
                words: title,
                detail: own.dropFirst().first,
                palette: palette
            )
            .accessibilityIdentifier("seatlayer-confirmation-own-words")
        }
        if isTable { tablePart(palette: palette) }
        if let count = subject.together {
            SeatLayerPickerCardCountRow(
                row: count.row(strings: style.strings),
                identifier: "seatlayer-confirmation",
                palette: palette,
                onStep: busy ? nil : { presentation.stepSeatsTogether(seat, by: $0) }
            )
        }
    }

    /// How many come to a table, or that one that is sold whole is nobody else's.
    @ViewBuilder
    private func tablePart(palette: SeatLayerPickerPalette) -> some View {
        switch seatLayerPickerTablePart(
            seat, party: party, snapshot: controller.snapshot, strings: style.strings
        ) {
        case .guests(let row):
            SeatLayerPickerCardCountRow(
                row: row,
                identifier: "seatlayer-places",
                palette: palette,
                onStep: busy ? nil : {
                    presentation.stepGuests(of: seat, by: $0, inCart: removing)
                }
            )
        case .whole(let guests):
            SeatLayerPickerCardBox(
                words: style.strings.text(.wholeTable),
                detail: style.strings.text(.wholeTableNote, replacing: [
                    "guests": seatLayerPickerGuestCount(guests, strings: style.strings),
                ]),
                palette: palette
            )
            .accessibilityIdentifier("seatlayer-confirmation-whole-table")
        }
    }

    /// The prices say what the rows are for, so the question over them is only
    /// spoken.
    private func tierPicker(palette: SeatLayerPickerPalette) -> some View {
        SeatLayerPickerTicketTierChoices(
            tiers: tiers,
            fallbackCurrency: seat.currency ?? controller.snapshot?.currency ?? "USD",
            selection: tierSelection,
            enabled: !busy,
            offers: tierOffers,
            showPrice: shows.showPrice
        )
        .painted(palette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(style.strings.text(.ticketType))
    }

    /// The seat's own ticket types do not say which of them an offer sets; the
    /// event's categories do.
    private var tierOffers: [String: SeatLayerPriceOffer] {
        guard let snapshot = controller.snapshot else { return [:] }
        var offers: [String: SeatLayerPriceOffer] = [:]
        for tier in tiers {
            offers[tier.id] = snapshot.priceOffer(of: seat.categoryKey, tierId: tier.id)
        }
        return offers
    }

    /// The type the buyer has chosen on this card.
    private var tierSelection: Binding<String?> {
        let own = seat.tierId ?? tiers.first?.id
        guard !added else { return .constant(own) }
        return Binding(
            get: { subject.tierId ?? own },
            set: { presentation.choosePendingTier($0) }
        )
    }

    // MARK: - What the card is about

    private var shows: SeatLayerSeatCardOptions { style.options.seatCard }

    private var removing: Bool { subject.question == .remove }

    private var added: Bool { subject.added }

    /// Whether it is a table that is sold as one.
    private var isTable: Bool { suite == nil && seatLayerPickerIsWholeTable(seat) }

    /// Who comes to it, where the buyer says how many.
    private var party: SeatLayerPickerTableParty? { subject.party }

    /// Whether the card is about a table in the cart whose guests can be others.
    private var changesGuests: Bool { removing && isTable && party?.chooses == true }

    /// Every seat the card asks about, the pressed one first.
    private var seats: [SelectedSeat] { subject.seats }

    private var seat: SelectedSeat { subject.seat }

    private var immersive: Bool { controller.snapshot?.map.isVenue3D == true }

    private var busy: Bool { answering || added || presentation.actionInFlight }

    private var category: SeatLayerPickerCategory? {
        controller.snapshot?.categories.first { $0.key == seat.categoryKey }
    }

    private var categoryColor: Color? {
        category.flatMap { UIColor(slHex: $0.color) }.map(Color.init(uiColor:))
    }

    /// The whole suite the seat stands for. The card then shows nothing about
    /// the one seat but its photograph.
    private var suite: SeatLayerPickerSuite? { subject.suite }

    /// The ticket types to choose from: none for a suite, which has one price.
    private var tiers: [CategoryTier] { suite == nil && !removing ? seat.tiers ?? [] : [] }

    /// One type alone is no choice: only what it has to say for itself is said.
    private var loneTierGuidance: String? {
        guard tiers.count == 1 else { return nil }
        return SeatLayerPickerTiering.guidance(
            for: tiers[0],
            companionFallback: style.strings.text(.tierCompanionGuidance)
        )
    }

    private var notes: [SeatLayerSeatNote] {
        if let suite { return seatLayerPickerSuiteNotes(suite) }
        let resale = seatLayerResaleNote(for: seat, count: seats.count, strings: style.strings)
        return [resale].compactMap { $0 } + seatLayerSeatNotes(
            for: seat,
            strings: style.strings,
            showEntrance: shows.showEntrance
        )
    }

    private var names: SeatLayerPickerSeatCardNames {
        seatLayerPickerSeatCardNames(
            seats,
            suite: suite,
            // What a whole suite is stands where a seat's category is named.
            category: shows.showCategory ? suite?.kindText ?? category?.label : nil,
            strings: style.strings,
            sectionCode: seatLayerPickerSectionCode(
                controller.snapshot,
                sectionLabel: seat.sectionLabel
            ),
            inCart: removing
        )
    }

    private var price: SeatLayerPickerSeatCardPrice? {
        guard shows.showPrice else { return nil }
        return seatLayerPickerSeatCardPrice(
            seats,
            suite: suite,
            tierId: subject.tierId,
            guests: party?.guests,
            fallbackCurrency: controller.snapshot?.currency
        )
    }

    private var eachPrice: String? {
        price.flatMap { price in
            price.each.map {
                style.strings.text(.priceEach, replacing: ["price": money($0, price.currency)])
            }
        }
    }

    private func money(_ amount: Double, _ currency: String) -> String {
        seatLayerPickerMoney(amount, currency: currency, style: style)
    }

    /// How the view was made. Only in the scene, where there is a model on the
    /// screen to be honest about.
    private var confidence: SeatConfidenceDisclosure? {
        guard immersive, controller.supportsSeatViewThumbnails,
              let disclosure = seat.seatViewConfidence,
              disclosure.isDisclosed else { return nil }
        return disclosure
    }

    private var primaryLabel: String { answerLabels[0] }

    /// The words of the button now, and then every other that it can come to show
    /// on this card.
    private var answerLabels: [String] {
        let strings = style.strings
        let now: [String]
        if seats.count > 1 {
            now = [strings.text(
                removing ? SeatLayerPickerPluralKeys.removeSeats : SeatLayerPickerPluralKeys.addSeats,
                count: seats.count
            )]
        } else if isTable {
            now = seatLayerPickerTableAnswers(party, inCart: removing, strings: strings)
        } else {
            now = [seatLayerPickerCardPrimaryWords(
                seat,
                suite: suite,
                question: subject.question,
                strings: strings
            )]
        }
        return now + [strings.text(.added)]
    }

    // MARK: - Answering

    private func answer() {
        guard !busy else { return }
        if changesGuests {
            keepGuests()
        } else if removing {
            remove()
        } else {
            confirm()
        }
    }

    /// Take the seat, and with it every other the card asks about.
    ///
    /// The facts never wait for the picture: the tickets are in the cart and the
    /// footer's total has already changed by the time the button admits it.
    private func confirm() {
        answering = true
        // The tap that put the seat on the map earned the policy's light
        // click; this is a different moment and a heavier one, because it is
        // the press that decides what the buyer is going to pay for.
        controller.emitHaptic(.seatConfirmed)
        // Under reduced motion there is no sweep to watch and no ticket to
        // follow: the card goes at once.
        let shown = !reduceMotion
        Task { @MainActor in
            guard let taken = await presentation.addPending(
                tierId: presentation.pendingTierId,
                keepsReceipt: shown
            ) else {
                // The card stays, so the answer must be offerable again.
                answering = false
                return
            }
            taken.forEach { onAction?(.confirm, $0) }
            if shown {
                try? await Task.sleep(
                    nanoseconds: UInt64(SeatLayerPickerMotionDurationTokens.pressSweep) * 1_000_000
                )
                // The chip is launched as the card leaves, and the chip's own
                // landing — never a clock here — releases the count's swell
                // and the map's pull-back.
                presentation.endReceipt(
                    label: taken.count > 1 ? style.strings.ticketCount(taken.count) : nil
                )
            }
            presentation.dismissCandidate()
        }
    }

    /// Leave a table in the cart with the number of guests on the card. It is
    /// neither a new ticket nor one that goes, so the app hears of neither.
    private func keepGuests() {
        answering = true
        controller.emitHaptic(.seatConfirmed)
        Task { @MainActor in
            if await !presentation.keepGuests(of: seat) { answering = false }
        }
    }

    /// Take back a seat the buyer had already added.
    ///
    /// The mirror of `confirm`, and deliberately plainer: there is no sweep to
    /// wait for and nothing to fly to the tray, so the state change and the
    /// card's departure happen on the same press. The removal itself is the
    /// SAME path the cart's own ✕ takes — this only puts a card in front of it.
    private func remove() {
        answering = true
        let leaving = seats
        controller.emitHaptic(.ticketRemoved)
        Task { @MainActor in
            guard await presentation.takeOut(seat) else {
                answering = false
                return
            }
            leaving.forEach { onAction?(.remove, $0) }
            presentation.dismissCandidate()
        }
    }

    /// CANCEL MEANS "LEAVE IT AS IT WAS", and what that is depends on which
    /// question was asked. Cancelling an add gives the pressed seat back, and
    /// the page gives back those beside it; cancelling a remove keeps the seat
    /// the buyer already has. The push down and the tap outside both do the
    /// same, so every door out of this card agrees — a stray press must never
    /// empty someone's cart.
    private func cancel() async -> Bool {
        guard !busy else { return true }
        answering = true
        // A tick, not an impact: giving a seat back is the buyer changing
        // their mind, and nothing about that is worth a thump.
        controller.emitHaptic(.cardCancelled)
        if !removing {
            guard await presentation.cancelPending() else {
                answering = false
                return false
            }
        }
        presentation.dismissCandidate()
        onAction?(.cancel, seat)
        return true
    }

    private func inspect(_ action: SeatLayerPickerConfirmationAction) {
        Task { @MainActor in
            do {
                switch action {
                case .seatView:
                    _ = try await controller.openSeatView(seat.id)
                case .venue3D:
                    _ = try await controller.setBuyerView("venue3d", flyToSeatId: seat.id)
                default:
                    return
                }
                // The card stays put until the runtime has actually mounted
                // the immersive surface: removing it first lets the tail of the
                // same tap reach the web view and select a seat underneath.
                presentation.recordSeatViewOpened(seat)
                onAction?(action, seat)
            } catch let error as SeatLayerError {
                controller.record(error)
            } catch {
                controller.record(.transport(error.localizedDescription))
            }
        }
    }
}

/// The card's Dynamic Type ceiling, as `type.scaleClamp.card` names it.
///
/// The card is the one surface where a clipped word is a decision the buyer
/// cannot make, so it scales further than the rails above it — and still stops,
/// because a decision row that fills the screen has nowhere to put the map the
/// question is about.
var seatLayerPickerCardTypeCeiling: DynamicTypeSize {
    seatLayerPickerTypeCeiling(SeatLayerPickerTypeScaleTokens.card)
}

/// The rails' Dynamic Type ceiling, as `type.scaleClamp.rail` names it: the
/// price legend, the level buttons, Map | 3D and the "Test mode" badge.
var seatLayerPickerRailTypeCeiling: DynamicTypeSize {
    seatLayerPickerTypeCeiling(SeatLayerPickerTypeScaleTokens.rail)
}

/// How much a rail's text has grown at `size`, after the rails' ceiling. The
/// heights around that text grow by the same factor, and never shrink below
/// their design size.
func seatLayerPickerRailScale(_ size: DynamicTypeSize) -> Double {
    max(1, seatLayerPickerTypeScale(min(size, seatLayerPickerRailTypeCeiling)))
}

/// The largest Dynamic Type size whose growth stays inside `clamp`.
func seatLayerPickerTypeCeiling(_ clamp: Double) -> DynamicTypeSize {
    let ordered: [DynamicTypeSize] = [
        .xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge,
        .accessibility1, .accessibility2, .accessibility3, .accessibility4,
        .accessibility5,
    ]
    var ceiling = DynamicTypeSize.large
    for size in ordered where seatLayerPickerTypeScale(size) <= clamp {
        ceiling = size
    }
    return ceiling
}

/// How much bigger than the design size `size` draws text.
///
/// The platform's own body ramp, named here so the card's clamp is the token's
/// number rather than a size the SDK happens to like.
func seatLayerPickerTypeScale(_ size: DynamicTypeSize) -> Double {
    switch size {
    case .xSmall: return 0.82
    case .small: return 0.88
    case .medium: return 0.94
    case .large: return 1.0
    case .xLarge: return 1.12
    case .xxLarge: return 1.24
    case .xxxLarge: return 1.35
    case .accessibility1: return 1.6
    case .accessibility2: return 1.9
    case .accessibility3: return 2.35
    case .accessibility4: return 2.76
    case .accessibility5: return 3.12
    @unknown default: return 1.0
    }
}
#endif
