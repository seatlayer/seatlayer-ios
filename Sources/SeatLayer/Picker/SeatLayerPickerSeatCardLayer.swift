#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The seat card, the glass under it, and the map moving out from beneath both.
///
/// One place so the three cannot drift apart. The card has ONE home, at the foot
/// — in the ready-made layout it is a sheet on the foot of the screen, in one of
/// your own it rests a constant inset above the foot of the map — the veil's
/// hole follows its seats wherever the runtime has panned them to, and the lift
/// is asked for and given back in step with the card arriving and leaving.
///
/// Over the 3D venue only the card is left of the three. The seat is already
/// the picture, so there is nothing to spotlight, and the flat map's pan has
/// nothing to move in the scene.
///
/// Drop it over the map. It draws nothing at all when no card is up.
public struct SeatLayerPickerSeatCardLayer: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardStyles) private var slots
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.seatLayerPickerOwnSheetHeight) private var ownSheetHeight

    /// The band the picker's own chrome stands on above the map.
    private let topInset: Double
    /// The band it stands on below the map.
    private let bottomInset: Double
    private let asksForGuests: Bool
    private let onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)?
    /// How far the foot of the screen is under the foot of the map, for a card
    /// that stands on it. Nil for one that floats over the map.
    private var screenFoot: Double?

    @State private var cardHeight: Double = 0
    @StateObject private var lift = SeatLayerPickerSeatLiftBox()

    /// - Parameters:
    ///   - topInset: how much of the map your own chrome covers at its top.
    ///   - bottomInset: the same at its foot.
    ///   - asksForGuests: whether the card asks how many come to a table that takes
    ///     a number of guests. Set it to false where your layout asks that itself:
    ///     the table stays in `pendingTable` until `confirmTable(_:)`.
    ///   - onAction: hears what the buyer did, once for each seat.
    public init(
        topInset: Double = 0,
        bottomInset: Double = 0,
        asksForGuests: Bool = true,
        onAction: ((SeatLayerPickerConfirmationAction, SelectedSeat) -> Void)? = nil
    ) {
        self.topInset = topInset
        self.bottomInset = bottomInset
        self.asksForGuests = asksForGuests
        self.onAction = onAction
    }

    /// The same layer with its card as a sheet on the foot of the screen, which
    /// is `foot` points under the foot of the map; nil lets it float.
    func onScreenFoot(_ foot: Double?) -> Self {
        var copy = self
        copy.screenFoot = foot
        return copy
    }

    public var body: some View {
        let _ = asksForGuests ? () : presentation.startTables(askedBy: .app)
        let subject = seatLayerPickerCardQuestion(
            presentation: presentation,
            controller: controller,
            options: style.options
        )
        GeometryReader { geometry in
            let home = SeatLayerPickerCardHome(
                area: geometry.size,
                topInset: topInset,
                bottomInset: bottomInset,
                screenFoot: screenFoot
            )
            ZStack(alignment: .topLeading) {
                if let subject {
                    glass(subject, area: geometry.size)
                        .transition(.opacity)
                    card(subject, home: home)
                        .task(id: liftKey(subject: subject, home: home)) {
                            syncLift(subject: subject, home: home)
                        }
                        .seatLayerPickerTellsScene(inVenue ? SeatLayerPickerSceneCover(
                            seatId: subject.seat.id,
                            covered: home.band(cardHeight: cardHeight),
                            mapHeight: Double(geometry.size.height)
                        ) : nil)
                }
                // A tap beside the card reaches the page as well on this
                // platform, unless the page is told first that the map is
                // covered.
                SeatLayerPickerMapCover(key: "seat-card", active: subject != nil)
            }
            .onPreferenceChange(SeatLayerPickerCardHeightKey.self) { height in
                cardHeight = height
            }
            .preference(
                key: SeatLayerPickerCardCoverKey.self,
                value: subject == nil ? 0 : home.cover(cardHeight: cardHeight)
            )
        }
        .animation(
            seatLayerPickerAnimation(.cardEnter, reduceMotion: reduceMotion),
            value: subject?.id
        )
        .seatLayerPickerNamesSeat(of: subject)
        .onChange(of: inVenue) { inVenue in
            // The buyer went to the scene with the card up: the flat map is not
            // under it any more, and goes back to where it was.
            if inVenue { lift.release() }
        }
        .task(id: subject?.seat.id) {
            guard subject == nil else { return }
            await releaseLift()
        }
        .onDisappear {
            // The picker is going away: there is nothing left to pan on.
            lift.forget()
        }
    }

    /// Whether the 3D venue, not the flat map, is under the card.
    private var inVenue: Bool {
        controller.snapshot?.map.isVenue3D == true
    }

    @ViewBuilder
    private func glass(_ subject: SeatLayerPickerCardSubject, area: CGSize) -> some View {
        if inVenue {
            // Nothing is drawn over the scene, and a tap on it still gives the
            // seat back, as on the map.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { dismissByPress(subject) }
                .ignoresSafeArea()
                .accessibilityHidden(true)
        } else {
            let seatPoint = seatLayerPickerSeatPoint(of: subject.seat, controller: controller)
            SeatLayerPickerSpotlight(
                seatPoint: seatPoint,
                anchorDy: lift.anchorDy,
                focus: controller.focusPoint,
                seatId: subject.seat.id,
                light: seatLayerPickerSeatLight(
                    pressed: seatPoint,
                    others: subject.others.compactMap {
                        seatLayerPickerSeatPoint(of: $0, controller: controller)
                    },
                    table: seatLayerPickerIsWholeTable(subject.seat)
                ),
                tint: slots.scrim,
                sheetTop: ownSheetHeight > 0 ? Double(area.height) - ownSheetHeight : nil,
                // Tapping the glass gives the seat back. On this platform the
                // map behind a decision is inert, so the press cannot also
                // reach it — letting it through would select a second seat
                // under the buyer's own finger while they were still answering
                // about the first.
                onPress: { dismissByPress(subject) }
            )
            .frame(width: area.width, height: area.height)
            // The prices over the map stay clear of it.
            .clipped()
        }
    }

    private func card(
        _ subject: SeatLayerPickerCardSubject,
        home: SeatLayerPickerCardHome
    ) -> some View {
        SeatLayerPickerPartHost(.confirmCard) {
            SeatLayerPickerSeatConfirmation(onAction: onAction)
        }
        .environment(\.seatLayerPickerCardPlace, home.place)
        .environment(\.seatLayerPickerCardSubject, subject)
        .background {
            GeometryReader { card in
                Color.clear.preference(
                    key: SeatLayerPickerCardHeightKey.self,
                    value: card.size.height
                )
            }
        }
        .seatLayerPickerFlightOrigin()
        .seatLayerPickerStandsAtFoot(home)
        .transition(seatLayerPickerCardTransition(reduceMotion: reduceMotion))
    }

    // MARK: - The lift

    /// Everything a lift depends on, as one value, so it is asked again when
    /// any of them moves and never asked twice for the same question.
    private func liftKey(
        subject: SeatLayerPickerCardSubject,
        home: SeatLayerPickerCardHome
    ) -> String {
        [
            subject.seat.id,
            String(format: "%.0f", home.area.height),
            String(format: "%.0f", cardHeight),
            String(controller.snapshot?.revision ?? -1),
            presentation.mapMayMove ? "1" : "0",
            inVenue ? "3d" : "map",
        ].joined(separator: "|")
    }

    private func syncLift(subject: SeatLayerPickerCardSubject, home: SeatLayerPickerCardHome) {
        guard cardHeight > 0, !inVenue else { return }
        // The pull-back after an answer runs once the chip has landed, not
        // under it: a map that re-frames while a ticket is still in the air
        // takes the buyer's eye off the thing that has just changed.
        guard presentation.mapMayMove else { return }
        lift.sync(
            seatId: subject.seat.id,
            mapHeight: Double(home.area.height),
            top: topInset,
            bottom: bottomInset,
            sheet: home.band(cardHeight: cardHeight),
            revision: controller.snapshot?.revision ?? -1,
            controller: controller
        )
    }

    /// The question is over: the map goes back where the buyer had it, at a
    /// fixed resting place and only if they have not moved it themselves since.
    ///
    /// A ticket on its way to the cart lands first.
    private func releaseLift() async {
        while !presentation.mapMayMove {
            try? await Task.sleep(nanoseconds: 50 * 1_000_000)
            // Another card is up: its seat keeps the lift, and adds to it.
            guard !Task.isCancelled else { return }
        }
        lift.release()
    }

    private func dismissByPress(_ subject: SeatLayerPickerCardSubject) {
        // A card that says "Added" is on its way out already.
        guard !subject.added else { return }
        controller.emitHaptic(.cardCancelled)
        Task { @MainActor in
            if subject.question == .remove {
                // A stray press on the map must never empty someone's cart.
                presentation.dismissCandidate()
                onAction?(.cancel, subject.seat)
                return
            }
            guard await presentation.cancelPending() else { return }
            presentation.dismissCandidate()
            onAction?(.cancel, subject.seat)
        }
    }
}

/// Where a card at the foot stands, and what that leaves of the map.
struct SeatLayerPickerCardHome: Equatable {
    /// The map.
    let area: CGSize
    /// The bands the picker's own chrome stands on, above and below.
    let topInset: Double
    let bottomInset: Double
    /// How far the foot of the screen is under the foot of the map, for a card
    /// that stands on it; nil for one that floats.
    let screenFoot: Double?

    /// What the card is told of its place.
    var place: SeatLayerPickerCardPlace {
        guard let screenFoot else {
            return SeatLayerPickerCardPlace(room: seatLayerPickerCardRoom(
                height: Double(area.height),
                topInset: topInset,
                bottomInset: bottomInset
            ))
        }
        return SeatLayerPickerCardPlace(
            // It has the room of the map and of the cart it covers.
            room: seatLayerPickerCardRoom(
                height: Double(area.height) + screenFoot,
                topInset: topInset,
                restInset: 0
            ),
            docked: true,
            foot: screenFoot
        )
    }

    /// The daylight under the card, from the foot of the map.
    var footInset: Double {
        screenFoot.map { -$0 } ?? bottomInset + seatLayerConfirmCardRestInset
    }

    /// How much of the map a card `cardHeight` tall covers, from its foot.
    func cover(cardHeight: Double) -> Double {
        cardHeight > 0 ? max(0, cardHeight + footInset) : 0
    }

    /// The band the map is framed over: what the card covers, and a little
    /// daylight. A card no taller than the cart it stands on covers no more
    /// than that did. 0 where it would leave no band at all.
    func band(cardHeight: Double) -> Double {
        let band = seatLayerConfirmSheetBand(
            cardTop: Double(area.height) - cover(cardHeight: cardHeight),
            area: area,
            topInset: topInset
        )
        return band == 0 ? 0 : max(bottomInset, band)
    }
}

extension View {
    /// Puts a card at its home. Its foot is what stands still: one that gets
    /// taller or lower does so at its top.
    func seatLayerPickerStandsAtFoot(_ home: SeatLayerPickerCardHome) -> some View {
        frame(
            width: home.area.width,
            height: max(0, home.area.height - CGFloat(home.footInset)),
            alignment: .bottom
        )
    }
}

/// How a card comes and goes: in from a little under its place, and back there.
/// The same distance however tall the card is.
func seatLayerPickerCardTransition(reduceMotion: Bool) -> AnyTransition {
    let shift = AnyTransition.opacity.combined(with: .offset(y: 14))
    return .asymmetric(
        insertion: shift.animation(
            seatLayerPickerAnimation(.cardEnter, reduceMotion: reduceMotion)
        ),
        removal: shift.animation(
            seatLayerPickerAnimation(.exit, reduceMotion: reduceMotion, curve: .easeExit)
        )
    )
}

extension View {
    /// Names the card's seat to the page while the card asks, and clears it when
    /// the question is over.
    ///
    /// The page rings that seat and pales its neighbours, and with
    /// `seat-focus-point-v1` reports where it is on every camera frame. With
    /// `seats-together-v1` it also says which free seats beside it could come
    /// along.
    func seatLayerPickerNamesSeat(of subject: SeatLayerPickerCardSubject?) -> some View {
        modifier(SeatLayerPickerSeatNaming(subject: subject))
    }
}

private struct SeatLayerPickerSeatNaming: ViewModifier {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    let subject: SeatLayerPickerCardSubject?

    /// The question the page was told of last.
    @State private var told: Question?

    /// What the page is told: the seat, and how many are asked for.
    private struct Question: Equatable {
        let id: String
        let seatId: String
        let guests: Int?
        let count: Int?

        /// Another number of seats is the same question: the row that counts
        /// tells the page of it. Another number of guests is told here.
        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.id == rhs.id && lhs.guests == rhs.guests
        }
    }

    func body(content: Content) -> some View {
        content
            // The question comes with the change: `subject` is still the one
            // from before it here.
            .onChange(of: question) { ask($0) }
            .onAppear { if let question { ask(question) } }
    }

    /// A card that says "Added" asks nothing.
    private var question: Question? {
        guard let subject, !subject.added else { return nil }
        return Question(
            id: subject.id,
            seatId: subject.seat.id,
            guests: subject.party?.guests,
            // One seat for a card that opens. A card that is back after the
            // view from its seat asks for those it had.
            count: seatLayerPickerNumberNamed(
                party: subject.party,
                seats: subject.seats.count,
                offersMore: subject.question == .add && style.options.seatCard.showSeatsTogether
            )
        )
    }

    private func ask(_ question: Question?) {
        // The points heard for the seat stay good while its card is up.
        if let question, question.id != told?.id { controller.focusPoint.focus(question.seatId) }
        told = question
        Task { await controller.setSelectionFocus(question?.seatId, count: question?.count) }
    }
}

/// How much of the map a card at its foot covers, for what has to stand above
/// it.
struct SeatLayerPickerCardCoverKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// Holds the lift across rebuilds, and republishes the pan the chrome draws
/// against.
///
/// The pan carries no revision — it is camera only — so nothing else on this
/// side hears about it, and the spotlight's hole would keep the place the seat
/// had before the map moved.
@MainActor
final class SeatLayerPickerSeatLiftBox: ObservableObject {
    @Published private(set) var anchorDy: Double = 0
    private var engine: SeatLayerPickerSeatLift?

    nonisolated init() {}

    func sync(
        seatId: String,
        mapHeight: Double,
        top: Double,
        bottom: Double,
        sheet: Double,
        revision: Int,
        controller: SeatLayerPickerController
    ) {
        let lift = engine ?? make(controller: controller)
        lift.sync(
            seatId: seatId,
            mapHeight: mapHeight,
            top: top,
            bottom: bottom,
            sheet: sheet,
            revision: revision
        )
    }

    func release() {
        engine?.release()
        engine = nil
        anchorDy = 0
    }

    func forget() {
        engine?.forget()
        engine = nil
        anchorDy = 0
    }

    private func make(controller: SeatLayerPickerController) -> SeatLayerPickerSeatLift {
        let lift = SeatLayerPickerSeatLift(
            onChanged: { [weak self] in
                guard let self else { return }
                self.anchorDy = self.engine?.anchorDy ?? 0
            },
            frame: { [weak controller] seatId, fraction, gestures in
                await controller?.frameSeat(seatId, fraction: fraction, gestures: gestures)
            }
        )
        engine = lift
        return lift
    }
}

/// The capability that carries `selection[].screenPoint`.
public let seatLayerScreenPointCapability = "seat-screen-point-v1"

struct SeatLayerPickerCardHeightKey: PreferenceKey {
    static var defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// Whether a seat card, or the card of a suite sold on request, is standing over
/// the map right now.
///
/// The rest of the chrome reads this rather than a seat: the sheet hides its
/// handle, the anchors dim and go inert, and the footer's action greys out
/// while a buyer is answering one question.
@MainActor
public func seatLayerPickerCardIsUp(
    presentation: SeatLayerPickerPresentationModel,
    controller: SeatLayerPickerController,
    options: SeatLayerPickerOptions
) -> Bool {
    seatLayerPickerAskedSuite(controller, options: options) != nil
        || seatLayerPickerCardQuestion(
            presentation: presentation,
            controller: controller,
            options: options
        ) != nil
}
#endif
