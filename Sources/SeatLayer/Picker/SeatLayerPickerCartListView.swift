#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// How tall the cart's cards want to be, before the sheet caps them.
struct SeatLayerPickerCartContentHeightKey: PreferenceKey {
    static var defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// One card of the list: the seats of one row, or one ticket.
private struct SeatLayerPickerCartListCard: Identifiable {
    let seats: [SeatLayerPickerCartSeat]
    /// Whether the seats are on a hold that has been handed to the host.
    let held: Bool
    /// Whether they stand beside a card of held ones, chosen since.
    let since: Bool

    /// A row keeps its card while seats join and leave it.
    var id: String {
        guard let words = seats.first?.ticket.words, let row = words.row else {
            return seats.first?.id ?? ""
        }
        return "row:\(words.name)\u{1f}\(row.text)\(since ? "\u{1f}since" : "")"
    }
}

private struct SeatLayerPickerChangesGuestsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether a seat card stands beside the cart that can ask for the guests of a
    /// table again, as the ready-made one does.
    var seatLayerPickerChangesGuests: Bool {
        get { self[SeatLayerPickerChangesGuestsKey.self] }
        set { self[SeatLayerPickerChangesGuestsKey.self] = newValue }
    }
}

/// One card per row of seats, per other ticket, per whole suite and for the
/// standing tickets of an area that are the same, scrolling inside whatever
/// height the sheet gives it.
public struct SeatLayerPickerCartList: View {
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.seatLayerPickerWideLayout) private var pickerWide
    @Environment(\.seatLayerPickerPanelScrolls) private var panelScrolls
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.seatLayerPickerChangesGuests) private var readyMade
    private let changesGuests: Bool
    /// Lines the buyer has dropped and the runtime has not answered for yet.
    @State private var removing: Set<String> = []
    /// Lines that were already on screen the last time the list was measured.
    @State private var seen: Set<String> = []
    /// Where each newly arrived line sits in the order they land in.
    @State private var arrivals: [String: Int] = [:]

    /// - Parameter changesGuests: whether a table that takes a number of guests
    ///   has "Change" behind them, which opens its seat card again. For a layout
    ///   of your own in which `SeatLayerConfirmCard` stands too. The ready-made
    ///   layout needs no word of it.
    public init(changesGuests: Bool = false) {
        self.changesGuests = changesGuests
    }

    public var body: some View {
        Group {
            if panelScrolls {
                // The whole panel scrolls, and the cards with it.
                cards.accessibilityElement(children: .contain)
            } else {
                // One card on the phone's sheet always fits. In the side panel
                // it scrolls where the parts above leave it little room.
                ScrollView { cards }
                    .scrollDisabledIfPossible(rows.count <= 1 && pickerWide != true)
            }
        }
        .accessibilityIdentifier("seatlayer-cart-list")
        .onAppear { noteArrivals() }
        // The identities the list draws under, not the runtime's keys: a
        // row-keyed chart repeats one key across a row, so a swap inside that
        // row moved no key and no card was ever landed.
        .onChange(of: rows.map(\.id)) { _ in noteArrivals() }
    }

    private var cards: some View {
        // Not lazy. A cart is a handful of cards, so laziness buys nothing
        // — and it cost the second one: the stack materialises rows against
        // the scroll view's visible rect, and the sheet is still growing
        // into its detent when the list is built, so a row below the fold
        // of a box that had not finished opening was never built and never
        // asked for again. Two tickets drew one card and a card-shaped hole.
        let landing = self.landing
        return VStack(spacing: SeatLayerPickerSizeTokens.cartCardGap) {
            ForEach(cardsOfRows) { card in
                if card.seats.count > 1 {
                    SeatLayerPickerCartRowCard(
                        seats: card.seats,
                        held: card.held,
                        removing: removing,
                        arrivals: landing,
                        onRemove: { remove($0) }
                    )
                    .transition(.seatLayerPickerCartPlace)
                } else if let seat = card.seats.first {
                    SeatLayerPickerCartCard(
                        line: seat.ticket.line,
                        held: card.held,
                        removing: removing.contains(seat.id),
                        suite: seat.ticket.suite,
                        onChange: (changesGuests || readyMade)
                            && presentation.mayChangeGuests(held: card.held)
                            ? { presentation.askAboutRemoving($0) }
                            : nil,
                        onRemove: { remove(seat.id) }
                    )
                    .seatLayerPickerArrivalPop(index: landing[seat.id] ?? -1)
                    .transition(.seatLayerPickerCartPlace)
                }
            }
        }
        .animation(closing, value: rows.map(\.id))
        // In the side panel the cards stand in line with its other parts, as
        // far from what stands over them as from each other.
        .padding(.horizontal, pickerWide == true
            ? SeatLayerPickerSizeTokens.widePanelPadX
            : SeatLayerPickerSizeTokens.cartTrayPadX)
        .padding(.top, pickerWide == true
            ? SeatLayerPickerSizeTokens.cartCardGap
            : SeatLayerPickerSizeTokens.cartTrayPadTop)
        .padding(.bottom, SeatLayerPickerSizeTokens.cartTrayPadBottom)
        .background {
            GeometryReader { geometry in
                Color.clear.preference(
                    key: SeatLayerPickerCartContentHeightKey.self,
                    value: geometry.size.height
                )
            }
        }
    }

    /// How the place of a ticket that has gone closes: the cards under it move
    /// up instead of jumping. New ones land by themselves.
    private var closing: Animation? {
        seen.isSubset(of: rows.map(\.id))
            ? nil
            : seatLayerPickerAnimation(.sheet, reduceMotion: reduceMotion)
    }

    /// Where each card stands in the order they land in. New ones are counted
    /// while the list draws them: noted only afterwards, they stood there for a
    /// moment before they came in.
    private var landing: [String: Int] {
        let keys = rows.map(\.id)
        return seen == Set(keys) ? arrivals : seatLayerPickerArrivals(keys: keys, seen: seen)
    }

    /// Notes which cards were new, so that the next redraw knows them.
    ///
    /// The order is taken once, from the list, and kept against the card's own
    /// key: a removal that renumbered the rows would otherwise restart the
    /// arrival of every card below it.
    private func noteArrivals() {
        let keys = rows.map(\.id)
        arrivals = seatLayerPickerArrivals(keys: keys, seen: seen)
        seen = Set(keys)
    }

    /// The cards, each with the identity the list draws it under.
    private var rows: [SeatLayerPickerCartRow] {
        seatLayerPickerCartRows(
            presentation.confirmedCartLines,
            suites: controller.snapshot?.suites ?? []
        )
    }

    /// The cards the list draws: the seats of one row share theirs.
    private var cardsOfRows: [SeatLayerPickerCartListCard] {
        let seats = rows.map { row in
            SeatLayerPickerCartSeat(id: row.id, ticket: SeatLayerPickerCartTicket(
                line: row.line,
                suite: row.suite,
                snapshot: controller.snapshot,
                style: style
            ))
        }
        // A held card is inventory the HOST has already been handed. The picker's
        // own hold is not a lock: those tickets are still the buyer's to change.
        let handed = controller.snapshot?.hold.active == true
            && controller.snapshot?.hold.owner == "host"
        func held(_ seat: SeatLayerPickerCartSeat) -> Bool {
            handed && seat.ticket.line.held != false
        }
        return seatLayerPickerCartCards(seats, held: held) { $0.ticket.words }.map { seats in
            let held = seats.first.map(held) ?? false
            return SeatLayerPickerCartListCard(seats: seats, held: held, since: handed && !held)
        }
    }

    /// Removal is optimistic and silent: the line fades and its × goes inert
    /// in the same frame, and only a failure speaks — through the sheet's own
    /// inline action error. There is no toast and no Undo.
    private func remove(_ id: String) {
        guard !removing.contains(id), let row = rows.first(where: { $0.id == id }) else { return }
        // The cue is the answer to the press, so it fires on the press rather
        // than on the runtime's reply: the card is already fading by then.
        controller.emitHaptic(.ticketRemoved)
        let leaving = rowsLeaving(with: row)
        removing.formUnion(leaving)
        let labels = row.labels
        runPickerAction(controller) {
            defer { removing.subtract(leaving) }
            try await presentation.removeCartLines(labels)
        }
    }

    /// The card of `row`, and those of the seats that are sold only with that one.
    private func rowsLeaving(with row: SeatLayerPickerCartRow) -> Set<String> {
        guard row.suite == nil, let snapshot = controller.snapshot,
              let seat = snapshot.selection.first(where: { $0.label == row.line.label }) else {
            return [row.id]
        }
        let labels = Set(snapshot.seatsSold(with: seat).map(\.label))
        return Set(rows.filter { labels.contains($0.line.label) }.map(\.id)).union([row.id])
    }
}

extension AnyTransition {
    /// A card or a chip that leaves fades where it stood, under the next one,
    /// which moves over its place.
    static var seatLayerPickerCartPlace: AnyTransition {
        .asymmetric(insertion: .identity, removal: .opacity)
    }

    /// A line has no ground to cover what it moves over, so the one that leaves
    /// is cut off where the next one has got to.
    static var seatLayerPickerCartLine: AnyTransition {
        .asymmetric(
            insertion: .identity,
            removal: .opacity.combined(with: .modifier(
                active: SeatLayerPickerCartLinePlace(room: 0),
                identity: SeatLayerPickerCartLinePlace(room: 1)
            ))
        )
    }
}

/// The part of a line's height that is left of its place.
private struct SeatLayerPickerCartLinePlace: ViewModifier {
    let room: Double

    func body(content: Content) -> some View {
        content.clipShape(Place(room: room))
    }

    private struct Place: Shape {
        var room: Double

        var animatableData: Double {
            get { room }
            set { room = newValue }
        }

        func path(in rect: CGRect) -> Path {
            // At rest nothing is cut, what reaches past the line included.
            guard room < 1 else { return Path(rect.insetBy(dx: -rect.width, dy: -rect.height)) }
            return Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * room))
        }
    }
}

extension View {
    /// Locks a scroll view that has nothing to scroll, so a one-card cart does
    /// not bounce under the finger that is dragging the sheet.
    @ViewBuilder
    func scrollDisabledIfPossible(_ disabled: Bool) -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDisabled(disabled)
        } else {
            self
        }
    }
}
#endif
