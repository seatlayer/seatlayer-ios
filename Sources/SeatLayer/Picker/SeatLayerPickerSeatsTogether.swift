import Foundation

// Several seats on one seat card.
//
// The card of a free seat can take the free seats beside it too. The page picks
// them, lights them on the map and names them in every snapshot; the card only
// says how many there are to be.

/// The page's word for a seat card that can ask about more than one seat.
let seatLayerSeatsTogetherCapability = "seats-together-v1"

/// The seats a seat card asks about together: the one the buyer has pressed,
/// and free ones beside it.
///
/// They are chosen on the map while the card asks, and in nobody's cart until
/// the buyer adds them. They can change meanwhile: a seat that another buyer
/// takes leaves them, and the next free one may come in.
public struct SeatLayerSeatsTogether: Sendable, Equatable {
    /// The seat the buyer has pressed.
    public let seatId: String
    /// All of them, the pressed seat too, in the order of their row.
    public let seatIds: [String]
    /// How many there can be: what is free beside the seat at its price, and
    /// what the buyer's limit leaves.
    public let most: Int
    /// Whether these seats are sold together and in no other number, as the
    /// seats that one holder sells on are.
    public let whole: Bool

    public init(seatId: String, seatIds: [String], most: Int, whole: Bool = false) {
        self.seatId = seatId
        self.seatIds = seatIds
        self.most = most
        self.whole = whole
    }

    /// The page's own report, or nil where it reports none.
    init?(_ value: JSONValue?) {
        guard let seatId = value?["seatId"]?.stringValue, !seatId.isEmpty else { return nil }
        let seatIds = (value?["seatIds"]?.arrayValue ?? []).compactMap(\.stringValue)
        guard seatIds.contains(seatId) else { return nil }
        self.init(
            seatId: seatId,
            seatIds: seatIds,
            most: value?["most"]?.intValue ?? seatIds.count,
            whole: value?["whole"]?.boolValue ?? false
        )
    }
}

public extension SeatLayerPickerSnapshot {
    /// The seats a card asks about together with `seat`, that one first and
    /// then the others in the order of their row. Only `seat` where the card
    /// asks about one.
    func seatsTogether(with seat: SelectedSeat) -> [SelectedSeat] {
        guard let together, together.seatId == seat.id else { return [seat] }
        let others = together.seatIds.compactMap { id in
            id == seat.id ? nil : selection.first { $0.id == id }
        }
        return [selection.first { $0.id == seat.id } ?? seat] + others
    }

    /// `seat` as it is in the selection, and after it the others there that are
    /// sold only with it. Only `seat` where no holder sells it.
    func seatsSold(with seat: SelectedSeat) -> [SelectedSeat] {
        guard seat.resale != nil else { return [seat] }
        let now = selection.first { $0.id == seat.id } ?? seat
        return [now] + selection.filter { $0.id != seat.id && now.isSold(with: $0) }
    }
}

extension SelectedSeat {
    /// Whether a holder sells this seat only together with `other`.
    func isSold(with other: SelectedSeat) -> Bool {
        resale?.seatIds.contains(other.id) == true
    }

    /// How many seats leave the cart with this one, itself among them.
    var soldTogetherCount: Int { max(1, resale?.seatIds.count ?? 1) }
}

/// How the row of a card that takes more than one seat stands.
struct SeatLayerPickerTogetherCount: Equatable {
    /// How many seats the card is about.
    let count: Int
    /// How many there can be.
    let most: Int

    /// "Seats together", as the card's row that counts.
    func row(strings: SeatLayerPickerStrings) -> SeatLayerPickerCountRow {
        SeatLayerPickerCountRow(
            title: strings.text(.seatsTogether),
            count: count,
            most: most,
            fewer: strings.text(.fewerSeats),
            more: strings.text(.moreSeats)
        )
    }
}
