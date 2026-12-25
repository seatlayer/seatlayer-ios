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

/// The phone's one-seat decision surface.
///
/// A buyer who has just tapped a seat is answering one question — this seat,
/// this price, yes or no — so the card is read top to bottom as that question:
/// where the seat is, what it costs, what it looks like from there, and then
/// the two answers.
///
/// Where it is comes first, in one sentence behind the category's own colour,
/// the colour the seat is painted on the map: `Gallery · Row A · Seat 1`, with
/// the price at the end of the line and the category small under it.
///
/// The same card asks the opposite question over a seat the buyer taps a second
/// time. Deliberately not a separate surface: a buyer taps a seat and expects
/// the thing that seat's tap always produces.
public struct SeatLayerPickerSeatConfirmation: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    private let maxHeight: Double?
    private let onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)?

    /// - Parameter maxHeight: the room a layout gives the card, in points
    ///   (see `seatLayerConfirmCardRoom`). Without it the card takes at most
    ///   72% of the screen. Past the room, the notes and the price choices
    ///   scroll inside the card.
    public init(
        maxHeight: Double? = nil,
        onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)? = nil
    ) {
        self.maxHeight = maxHeight
        self.onAction = onAction
    }

    public var body: some View {
        if let question = seatLayerPickerCardQuestion(
            presentation: presentation,
            controller: controller,
            options: style.options
        ) {
            SeatLayerPickerConfirmationCard(
                seat: question.seat,
                question: question.question,
                maxHeight: maxHeight,
                picture: presentation.seatViewPicture,
                onAction: onAction
            )
            // A card asking about a second seat is a second card: it points at
            // itself from the beginning again rather than inheriting the last
            // one's spent invitation.
            .id("\(question.seat.id):\(question.seat.label):\(question.question.rawValue)")
        }
    }
}

/// The seat a card is standing over, and which of its two questions it asks.
struct SeatLayerPickerCardSubject {
    let seat: SelectedSeat
    let question: SeatLayerPickerCardQuestion
}

/// Which question, if any, the picker is asking right now.
///
/// A seat waiting to be ADDED outranks a retap: the buyer's most recent tap is
/// the one they are waiting on an answer for. A seat nobody can take raises no
/// card at all, and neither does a read-only picker. The card of a suite sold on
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
    let candidate = presentation.candidateSeat
    let subject: SeatLayerPickerCardSubject?
    if let pending = presentation.pendingSeat {
        subject = SeatLayerPickerCardSubject(seat: pending, question: .add)
    } else if let candidate {
        subject = SeatLayerPickerCardSubject(
            seat: candidate,
            question: presentation.cardIntent == .remove ? .remove : .add
        )
    } else {
        subject = nil
    }
    guard let subject else { return nil }
    let snapshot = controller.snapshot
    guard seatLayerPickerMayAskAboutSeat(
        subject.seat,
        holdActive: snapshot?.hold.active ?? false
    ) else { return nil }
    guard seatLayerPickerCategoryIsSelectable(subject.seat, in: snapshot) else { return nil }
    return subject
}

/// The card's height and its body's, from one layout pass, so the part that
/// never scrolls is always one card less its own body.
private struct SeatLayerPickerCardMeasure: Equatable {
    var card: Double = 0
    var body: Double = 0
}

private struct SeatLayerPickerCardMeasureKey: PreferenceKey {
    static var defaultValue = SeatLayerPickerCardMeasure()
    static func reduce(value: inout SeatLayerPickerCardMeasure, nextValue: () -> SeatLayerPickerCardMeasure) {
        let next = nextValue()
        value.card = max(value.card, next.card)
        value.body = max(value.body, next.body)
    }
}

struct SeatLayerPickerConfirmationCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardStyles) private var slots
    @Environment(\.seatLayerOnSeatConfidence) private var onSeatConfidence
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.seatLayerPickerWideLayout) private var pickerWide
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.seatLayerBuyerAssetLoader) private var loader

    let seat: SelectedSeat
    let question: SeatLayerPickerCardQuestion
    /// The room the layout gives the card; 72% of the screen without one.
    let maxHeight: Double?
    /// What the seat sees, for its card in 3D.
    @ObservedObject var picture: SeatLayerPickerSeatViewPicture
    let onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)?

    /// Whether the buyer has found this card yet.
    ///
    /// The invitation exists to say where the answer is. A buyer whose finger
    /// is on the card, or whose focus is on the button, has found it.
    @State private var touched = false
    /// Whether the press has been committed and the button now says `Added`.
    @State private var added = false
    /// How far down the buyer has pushed the card, in points.
    @State private var drag: Double = 0
    /// Whether an answer is already on its way, so a second one is ignored.
    @State private var answering = false
    /// Whether this seat's photograph was named but never arrived.
    ///
    /// Held here rather than inside the strip because the card's DECISION ROW
    /// depends on it: a photograph that fails takes the strip with it and the
    /// 3D button has to appear in its place.
    @State private var photoMissed = false
    /// How tall the card's body wants to be, once it has been laid out.
    @State private var bodyHeight: Double?
    /// The card and its body as last laid out.
    @State private var measure = SeatLayerPickerCardMeasure()
    /// The first note row's height: the least the body ever shows.
    @State private var firstNoteRow: Double?
    @AccessibilityFocusState private var focusOnPrimary: Bool

    var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        SeatLayerPickerCardSurface(palette: palette, style: slots.confirmCard) {
            VStack(spacing: 0) {
                if let viewSource {
                    SeatLayerPickerSeatViewLead(
                        source: viewSource,
                        picture: picture,
                        maxHeight: seatLayerPickerSeatViewMaxHeight(
                            screenHeight: UIScreen.main.bounds.height,
                            cardRoom: room,
                            ticketTypes: tiers.count
                        ),
                        palette: palette,
                        strings: style.strings,
                        onPress: busy ? nil : { inspect(viewSource) }
                    )
                }
                SeatLayerPickerSeatCardHead(
                    place: place,
                    color: category.flatMap { UIColor(slHex: $0.color) }.map(Color.init(uiColor:)),
                    // What a whole suite is stands where a seat's category is
                    // named.
                    categoryName: suite?.kindText ?? category?.label,
                    // Ticket types each carry their own price. One that is
                    // scrolled out of view says nothing, so the line then has
                    // the price of the type that is chosen.
                    price: tiers.count > 1 && !bodyScrolls ? nil : priceText,
                    palette: palette,
                    strings: style.strings
                )
                // The picture is what `View from here` opens, so the strip is
                // drawn full-bleed only where that action AND a real photograph
                // exist. With no photograph there is nothing for a strip to
                // stand in for, so the card spends no height on one and the 3D
                // way in moves into the decision row below.
                if let reference = stripReference {
                    SeatLayerPickerPhotoStrip(
                        reference: reference,
                        palette: palette,
                        strings: style.strings,
                        sightlineMetres: sightlineMetres,
                        onMissed: {
                            photoMissed = true
                            // In 3D the card need not ask for it again.
                            picture.miss(.photograph(reference: reference))
                        },
                        onViewFromSeat: busy ? nil : { inspect(.seatView) },
                        onShow3D: venue3DAvailable && !busy ? { inspect(.venue3D) } : nil
                    )
                }
                // The notes are BANDS, and they sit directly under the line
                // that names the seat: below the tier chooser they read as a
                // footnote to the price list rather than as facts about the
                // seat. So the body owns no padding of its own — the bands
                // reach both edges and the tier chooser carries the card's
                // gutter itself.
                if hasBody {
                    SeatLayerPickerCardScroll(
                        ceiling: bodyCeiling,
                        ground: seatLayerPickerCardGround(slots.confirmCard, palette: palette)
                    ) {
                        VStack(spacing: 0) {
                            SeatLayerPickerSeatNotes(rows: notes, compact: beside)
                            if tiers.count > 1 {
                                tierPicker
                            } else if let guidance = loneTierNote {
                                SeatLayerPickerTierNote(note: guidance, palette: palette)
                                    .padding(.horizontal, SeatLayerPickerSizeTokens.confirmHeadPadX)
                                    .padding(.top, tierTop)
                            }
                        }
                    }
                    .onPreferenceChange(SeatLayerPickerCardBodyHeightKey.self) { measured in
                        guard measured.isFinite, measured > 0 else { return }
                        bodyHeight = measured
                    }
                    .background {
                        GeometryReader { frame in
                            Color.clear.preference(
                                key: SeatLayerPickerCardMeasureKey.self,
                                value: SeatLayerPickerCardMeasure(body: frame.size.height)
                            )
                        }
                    }
                    .onPreferenceChange(SeatLayerPickerFirstNoteRowKey.self) { row in
                        firstNoteRow = row > 0 ? row : nil
                    }
                }
                // A disclosure with nowhere to open stays the teaser it has
                // always been: the headline and the detail ARE the information.
                if immersive, let confidence, onSeatConfidence == nil {
                    SeatLayerPickerConfidenceTeaser(
                        disclosure: confidence,
                        palette: palette,
                        strings: style.strings,
                        onOpen: nil
                    )
                    .padding(.horizontal, 10)
                }
                if inspectionRowVisible {
                    SeatLayerPickerInspectionRow(
                        palette: palette,
                        strings: style.strings,
                        onPassport: passportAction,
                        onViewFromSeat: seatViewInScene && viewSource == nil
                            ? { inspect(.seatView) }
                            : nil
                    )
                    .padding(.horizontal, 10)
                    .padding(.top, hasBody ? SeatLayerPickerSizeTokens.confirmImmersiveInspectGap : 0)
                }
                decisionRow(palette: palette)
            }
            .background {
                GeometryReader { frame in
                    Color.clear.preference(
                        key: SeatLayerPickerCardMeasureKey.self,
                        value: SeatLayerPickerCardMeasure(card: frame.size.height)
                    )
                }
            }
            .onPreferenceChange(SeatLayerPickerCardMeasureKey.self) { measured in
                guard measured.card.isFinite, measured.body.isFinite else { return }
                measure = measured
            }
        }
        .frame(maxWidth: maxWidth)
        .padding(.horizontal, SeatLayerPickerSizeTokens.confirmCardGutter)
        // Pushing the card down is the third answer, and the one a thumb
        // reaches first. It follows the finger exactly as far as the threshold
        // and then goes stiff, so the resistance itself says the card is
        // already far enough to let go of. The follow is direct manipulation
        // rather than decoration, so reduced motion leaves it alone.
        .offset(y: seatLayerPickerCardRubberBand(drag))
        .gesture(
            DragGesture()
                .onChanged { value in
                    guard !busy else { return }
                    touched = true
                    drag = value.translation.height
                }
                .onEnded { value in
                    guard !busy else { return }
                    if seatLayerPickerCardDragDismisses(
                        drag: drag,
                        velocity: value.predictedEndTranslation.height
                            - value.translation.height
                    ) {
                        cancel()
                    } else {
                        withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion)) {
                            drag = 0
                        }
                    }
                }
        )
        .simultaneousGesture(
            // The first press anywhere on the card ends the invitation for
            // good, whether or not it lands on a control.
            TapGesture().onEnded { touched = true }
        )
        .dynamicTypeSize(...seatLayerPickerCardTypeCeiling)
        // A dialog, in every sense the platform has one: it names itself, it
        // owns the focus while it is up, and the map behind it is hidden.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(spokenIdentity)
        .accessibilitySortPriority(100)
        // Both answers, reachable without hunting for the buttons: a rotor
        // action is how a screen-reader buyer says yes or no to a card they
        // have just been read.
        .accessibilityAction(named: Text(primaryLabel)) { answer() }
        .accessibilityAction(named: Text(style.strings.text(.cancel))) { cancel() }
        .accessibilityIdentifier("seatlayer-confirmation")
        .onAppear {
            controller.emitHaptic(.cardArrived)
            // The focus lands on the answer the card exists to collect, not on
            // the way out of it. Drawn order is the other way round.
            focusOnPrimary = true
        }
        .onDisappear {
            // The map is what the buyer came back to.
            UIAccessibility.post(notification: .layoutChanged, argument: nil)
        }
    }

    // MARK: - The decision row

    private func decisionRow(palette: SeatLayerPickerPalette) -> some View {
        SeatLayerPickerCardAnswers(
            closeName: style.strings.text(.cancel),
            onClose: busy ? nil : { cancel() },
            look: look,
            extra: extraLook,
            primaryLabels: [primaryLabel, style.strings.text(.added)],
            height: actionHeight,
            palette: palette,
            closeStyle: slots.secondaryButton
        ) {
            primaryButton(palette: palette)
        }
        .padding(.horizontal, 10)
        .padding(.top, topGap)
        .padding(.bottom, immersive
            ? SeatLayerPickerSizeTokens.confirmImmersiveBodyBottom
            : 10)
    }

    /// The middle of the row. On the map it is the way into the 3D venue, where
    /// no photograph carries that already. In the venue it is the view from the
    /// seat, unless the picture on the card goes there or it stands beside the
    /// passport in the row above.
    private var look: SeatLayerPickerCardLook? {
        if immersive {
            guard seatViewInScene, viewSource == nil, passportAction == nil else { return nil }
            return SeatLayerPickerCardLook(
                symbol: "eye",
                label: style.strings.text(.viewFromHere),
                name: style.strings.text(.viewFromThisSeat),
                action: busy ? nil : { inspect(.seatView) }
            )
        }
        guard venue3DAvailable, stripReference == nil else { return nil }
        return SeatLayerPickerCardLook(
            symbol: "cube",
            label: style.strings.text(.seeItIn3D),
            name: style.strings.text(.seeItIn3D),
            action: busy ? nil : { inspect(.venue3D) }
        )
    }

    /// The tablet's card has room for one more square, the view from the seat,
    /// where no photograph carries it already.
    private var extraLook: SeatLayerPickerCardLook? {
        guard beside, !immersive, seatViewAvailable, stripReference == nil else { return nil }
        return SeatLayerPickerCardLook(
            symbol: "eye",
            label: style.strings.text(.viewFromHere),
            name: style.strings.text(.viewFromHere),
            action: busy ? nil : { inspect(.seatView) }
        )
    }

    private func primaryButton(palette: SeatLayerPickerPalette) -> some View {
        SeatLayerPickerAddSeatButton(
            label: added ? style.strings.text(.added) : primaryLabel,
            palette: palette,
            style: slots.primaryButton,
            destructive: question == .remove,
            added: added,
            invite: seatLayerPickerCardInvites(
                removing: question == .remove,
                touched: touched,
                still: reduceMotion || SeatLayerPickerMotion.capturing
            ),
            onInviteEnd: { touched = true },
            action: busy ? nil : { answer() }
        )
        .accessibilityFocused($focusOnPrimary)
    }

    /// The prices say what the rows are for, so the question over them is only
    /// spoken.
    private var tierPicker: some View {
        SeatLayerPickerTicketTierChoices(
            tiers: tiers,
            fallbackCurrency: seat.currency ?? controller.snapshot?.currency ?? "USD",
            selection: tierSelection,
            enabled: !busy,
            compact: true,
            offers: tierOffers
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(style.strings.text(.ticketType))
        .padding(.horizontal, 10)
        .padding(.top, tierTop)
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

    /// The head and the photograph carry their own air; the last note does not.
    private var tierTop: Double {
        notes.isEmpty && stripReference == nil ? 0 : 10
    }

    // MARK: - What the card is about

    private var immersive: Bool {
        controller.snapshot?.map.buyerView == "venue3d"
    }

    /// Whether this is the tablet's card, which stands beside its seat.
    private var beside: Bool { pickerWide == true }

    private var maxWidth: Double {
        if immersive { return SeatLayerPickerSizeTokens.confirmCardImmersiveMaxWidth }
        return beside
            ? SeatLayerPickerSizeTokens.confirmCardWideMaxWidth
            : SeatLayerPickerSizeTokens.confirmCardMaxWidth
    }

    private var place: SeatLayerPickerSeatPlace {
        seatLayerPickerSeatPlace(
            seat,
            suite: suite,
            strings: style.strings,
            sectionCode: seatLayerPickerSectionCode(
                controller.snapshot,
                sectionLabel: seat.sectionLabel
            ),
            inCart: question == .remove
        )
    }

    private var busy: Bool {
        answering || presentation.actionInFlight
    }

    private var category: SeatLayerPickerCategory? {
        controller.snapshot?.categories.first { $0.key == seat.categoryKey }
    }

    /// The whole suite the seat stands for. The card then shows nothing about
    /// the one seat but its photograph.
    private var suite: SeatLayerPickerSuite? {
        controller.snapshot?.suite(of: seat)
    }

    /// The ticket types to choose from: none for a suite, which has one price.
    private var tiers: [CategoryTier] { suite == nil ? seat.tiers ?? [] : [] }

    /// A lone tier is guidance, never a fieldset: an exclusive choice between
    /// one option is not a choice, and drawing it as one asks for a decision
    /// the buyer cannot make.
    private var loneTierNote: String? {
        guard tiers.count == 1 else { return nil }
        let note = tiers[0].buyerMessage?.trimmingCharacters(in: .whitespaces) ?? ""
        return note.isEmpty ? nil : note
    }

    private var notes: [SeatLayerSeatNote] {
        suite.map(seatLayerPickerSuiteNotes)
            ?? seatLayerSeatNotes(for: seat, strings: style.strings)
    }

    private var hasBody: Bool {
        !notes.isEmpty || tiers.count > 1 || loneTierNote != nil
    }

    private var quote: SeatLayerPickerTierQuote? {
        SeatLayerPickerTiering.quote(
            for: seat,
            preferred: presentation.pendingTierId,
            fallbackCurrency: controller.snapshot?.currency
        )
    }

    private var priceText: String? {
        if let suite {
            // Only ever the price of the whole suite: a seat's own is a part.
            return suite.price.map {
                seatLayerPickerMoney(
                    $0,
                    currency: suite.currency ?? controller.snapshot?.currency ?? "USD",
                    style: style
                )
            }
        }
        guard let quote else { return nil }
        return seatLayerPickerMoney(
            quote.amount,
            currency: quote.currency ?? controller.snapshot?.currency ?? "USD",
            style: style
        )
    }

    private var tierSelection: Binding<String?> {
        Binding(
            get: { presentation.pendingTierId },
            set: { presentation.choosePendingTier($0) }
        )
    }

    /// The photograph is offered only where there IS one: an authored upload
    /// the runtime named on this seat, on a runtime that says it reports them.
    /// A stand-in it could draw for any seat is never offered, and an older
    /// runtime that reports nothing is a card with no strip, not a card with an
    /// empty frame.
    private var photographReference: String? {
        guard !photoMissed,
              seatViewAvailable,
              controller.supportsSeatViewThumbnails,
              let thumb = seat.usableSeatViewThumb else { return nil }
        return thumb.reference
    }

    /// The runtime's own figure, printed only where the photograph carries it.
    private var sightlineMetres: Double? {
        controller.supportsSeatViewThumbnails ? seat.sightlineMetres : nil
    }

    private var confidence: SeatConfidenceDisclosure? {
        guard controller.supportsSeatViewThumbnails,
              let disclosure = seat.seatViewConfidence,
              disclosure.isDisclosed else { return nil }
        return disclosure
    }

    private var seatViewAvailable: Bool { controller.cardOffersSeatView(style.options) }

    private var venue3DAvailable: Bool { controller.cardOffersVenue3D(style.options) }

    /// In the scene the venue is already the picture, so the one place the
    /// buyer has not looked from is the seat itself.
    private var seatViewInScene: Bool { immersive && seatViewAvailable }

    /// The picture the card opens with in 3D, or nil where it has none. The
    /// card's own way to the seat steps back while it is there.
    private var viewSource: SeatLayerPickerSeatViewSource? {
        controller.seatViewSource(
            for: seat,
            options: style.options,
            loader: loader,
            missed: picture.missed
        )
    }

    private var passportAction: (() -> Void)? {
        guard immersive, let confidence, let onSeatConfidence else { return nil }
        return { onSeatConfidence(seat, confidence) }
    }

    /// The two ways further in stand in a row of their own only where a host
    /// can open the passport; the view from the seat alone rides in the answers.
    private var inspectionRowVisible: Bool { passportAction != nil }

    /// The photograph the card draws. The venue is the picture in the scene, so
    /// no strip stands there.
    private var stripReference: String? { immersive ? nil : photographReference }

    private var primaryLabel: String {
        seatLayerPickerCardPrimaryWords(
            seat,
            suite: suite,
            question: question,
            strings: style.strings
        )
    }

    private var actionHeight: Double {
        SeatLayerPickerSizeTokens.confirmActionHeight
            * min(
                SeatLayerPickerTypeScaleTokens.card,
                seatLayerPickerTypeScale(dynamicTypeSize)
            )
    }

    /// The air over the answers. The line that names the seat brings its own.
    private var topGap: Double {
        let teaser = immersive && confidence != nil && onSeatConfidence == nil
        guard hasBody || inspectionRowVisible || stripReference != nil || teaser else { return 0 }
        return immersive ? SeatLayerPickerSizeTokens.confirmImmersiveActionGap : 10
    }

    /// Whether the notes and the ticket types are longer than their room.
    private var bodyScrolls: Bool {
        guard hasBody, let bodyHeight, measure.card > 0 else { return false }
        // Half a point is a rounding of the layout, not a hidden row.
        return bodyHeight > bodyCeiling + 0.5
    }

    private var room: Double {
        maxHeight ?? UIScreen.main.bounds.height * seatLayerConfirmCardMaxHeightShare
    }

    /// How tall the body may be: the card's room less the parts that never
    /// scroll, and at least one note row.
    ///
    /// The room is what the map leaves above the card's rest and below a seat
    /// strip, so the card never covers its seat; a card placed by hand with no
    /// room takes at most 72% of the screen. Until the card has been laid out
    /// once, the parts that never scroll are estimated from their tokens.
    private var bodyCeiling: Double {
        let fixed = measure.card > 0 && measure.body > 0
            ? measure.card - measure.body
            : SeatLayerPickerSizeTokens.confirmIdentityHeight
                + SeatLayerPickerSizeTokens.confirmHeadGapBelow
                + actionHeight
                + 40
        return seatLayerConfirmCardBodyMax(
            room: room,
            fixed: fixed,
            firstNoteRow: firstNoteRow,
            hasNotes: !notes.isEmpty
        )
    }

    /// Everything the card is about, as one sentence: this seat, this category,
    /// this price. The card is a dialog, so it is named by the question it asks.
    private var spokenIdentity: String {
        var parts = place.parts
        if suite == nil, seatLayerPickerTableIdentity(seat, strings: style.strings) == nil {
            // The seat by its full label, as the rest of the picker names it.
            parts.removeLast()
            parts.append(
                "\(seatLayerPickerSeatWord(seat, strings: style.strings)) \(seat.buyerFacingLabel)"
            )
        }
        parts += [
            suite?.kindText ?? category?.label ?? "",
            suite?.placeText ?? "",
            priceText ?? "",
        ].filter { !$0.isEmpty }
        return style.strings.text(
            .seatIdentity,
            replacing: ["parts": parts.joined(separator: ", ")]
        )
    }

    // MARK: - Answering

    private func answer() {
        question == .remove ? remove() : confirm()
    }

    /// Take the seat.
    ///
    /// The facts never wait for the picture: the ticket is in the cart and the
    /// footer's total has already changed by the time the button admits it.
    private func confirm() {
        guard !answering else { return }
        answering = true
        // The tap that put the seat on the map earned the policy's light
        // click; this is a different moment and a heavier one, because it is
        // the press that decides what the buyer is going to pay for.
        controller.emitHaptic(.seatConfirmed)
        Task { @MainActor in
            let accepted = await presentation.confirmPending(tierId: presentation.pendingTierId)
            guard accepted else {
                // The card stays, so the answer must be offerable again.
                answering = false
                withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion)) {
                    drag = 0
                }
                return
            }
            onAction?(.confirm, seat)
            if !reduceMotion {
                added = true
                try? await Task.sleep(
                    nanoseconds: UInt64(SeatLayerPickerMotionDurationTokens.pressSweep) * 1_000_000
                )
                // The chip is launched as the card leaves, and the chip's own
                // landing — never a clock here — releases the count's swell
                // and the map's pull-back. Under reduced motion there is no
                // chip to wait for, so nothing is held back at all.
                presentation.beginCartLanding()
            }
            presentation.dismissCandidate()
        }
    }

    /// Take back a seat the buyer had already added.
    ///
    /// The mirror of `confirm`, and deliberately plainer: there is no sweep to
    /// wait for and nothing to fly to the tray, so the state change and the
    /// card's departure happen on the same press. The removal itself is the
    /// SAME path the cart's own ✕ takes — this only puts a card in front of it.
    private func remove() {
        guard !answering else { return }
        answering = true
        controller.emitHaptic(.ticketRemoved)
        Task { @MainActor in
            do {
                try await presentation.removeCartLine(seat.label)
                onAction?(.remove, seat)
                presentation.dismissCandidate()
            } catch {
                answering = false
                withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion)) {
                    drag = 0
                }
            }
        }
    }

    /// CANCEL MEANS "LEAVE IT AS IT WAS", and what that is depends on which
    /// question was asked. Cancelling an add gives the candidate back;
    /// cancelling a remove keeps the seat the buyer already has. The push down
    /// and the tap outside both land here, so every door out of this card
    /// agrees — a stray press must never empty someone's cart.
    private func cancel() {
        guard !answering else { return }
        answering = true
        // A tick, not an impact: giving a seat back is the buyer changing
        // their mind, and nothing about that is worth a thump.
        controller.emitHaptic(.cardCancelled)
        Task { @MainActor in
            if question == .remove {
                presentation.dismissCandidate()
                onAction?(.cancel, seat)
                return
            }
            let dropped = await presentation.cancelPending()
            guard dropped else {
                answering = false
                withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion)) {
                    drag = 0
                }
                return
            }
            presentation.dismissCandidate()
            onAction?(.cancel, seat)
        }
    }

    /// A photograph opens as it does from `View from here`; for a picture the
    /// scene drew, the scene itself flies to the seat.
    private func inspect(_ source: SeatLayerPickerSeatViewSource) {
        switch source {
        case .photograph: inspect(.seatView)
        case .still: inspect(.venue3D)
        }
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
