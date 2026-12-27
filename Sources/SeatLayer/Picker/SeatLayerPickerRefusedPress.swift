import Foundation

/// Why a press on the map is given back at once.
enum SeatLayerPickerRefusedPress: Sendable, Equatable {
    /// Sales are closed.
    case salesClosed
    /// The standing area has nothing free, or less than it is sold for.
    case soldOut
    /// The app has the hold, which standing places could only join.
    case onHold(SeatLayerPickerHoldStateNotice)
    /// The order, of at most this many tickets, has no room for what the
    /// standing area is sold for.
    case orderLimit(Int)

    /// What the buyer is told.
    func words(
        _ strings: SeatLayerPickerStrings,
        snapshot: SeatLayerPickerSnapshot? = nil
    ) -> String {
        switch self {
        case .salesClosed: return SeatLayerPickerSalesClosedWords(snapshot, strings: strings).press
        case .soldOut: return strings.text(.soldOutTitle)
        case .onHold(let notice): return strings.text(notice.title)
        case .orderLimit(let limit): return seatLayerPickerLimitWords(limit, strings: strings)
        }
    }
}

/// Why nothing of `area` can be had now, or nil where something can.
func seatLayerPickerAreaRefusal(
    _ area: GAArea,
    snapshot: SeatLayerPickerSnapshot,
    salesClosed: Bool,
    hasHandoff: Bool
) -> SeatLayerPickerRefusedPress? {
    if salesClosed { return .salesClosed }
    let live = seatLayerLiveStandingArea(area, snapshot: snapshot)
    guard seatLayerStandingAmounts(live, snapshot: snapshot, inOrder: false) != nil else {
        return .soldOut
    }
    if snapshot.hold.active, snapshot.hold.owner != "picker" {
        return .onHold(hasHandoff ? .inCheckout : .alreadyHeld)
    }
    return seatLayerStandingAmounts(live, snapshot: snapshot) == nil
        ? .orderLimit(snapshot.maxSelection) : nil
}
