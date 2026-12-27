import Foundation

// The card that asks how many: places of a standing area, or guests at a table.
// It is the seat card with another question on it, and these are its words.

/// What the card says and what can be chosen on it.
struct SeatLayerPickerPlacesQuestion: Equatable {
    /// What it is: "General admission". Empty where the title says it.
    let kind: String
    /// What it is called: "Dance Floor".
    let title: String
    /// What stands beside the name: the price of one ticket, or of the whole
    /// party. Nil where the page says none.
    var price: String?
    /// What one of the party costs, over the price of all of them.
    var each: String?
    /// A price that is a line of its own: "€25 per guest".
    var priceWords: String?
    var notes: [SeatLayerSeatNote] = []
    let row: SeatLayerPickerCountRow
    /// The words of its button.
    let answer: String
    /// Whether there is a number to answer with. Without one the card says why,
    /// and its button waits.
    var possible = true
}

/// The number and the ticket type a buyer has set on the card of an area.
struct SeatLayerPickerChosenPlaces: Equatable {
    var count = 1
    var tierId: String?
}

/// The row of a card that counts: tickets, guests, or seats beside each other.
struct SeatLayerPickerCountRow: Equatable {
    /// What is counted: "How many tickets?".
    let title: String
    /// The small line under it: "600 left".
    var detail: String?
    let count: Int
    var least = 1
    let most: Int
    /// What a screen reader hears for its two keys.
    let fewer: String
    let more: String

    var canTakeFewer: Bool { count > least }
    var canTakeMore: Bool { count < most }
    /// Whether the row has its keys; nil for only where there is a number to
    /// choose. Keys that lead nowhere are off.
    var keys: Bool?
    var chooses: Bool { keys ?? (least < most) }
}

extension SeatLayerStandingAmounts {
    /// `value`, or the nearest amount the page accepts.
    func nearest(to value: Int) -> Int { min(max(value, minimum), maximum) }
}

/// The ticket type the card of `area` stands on: the chosen one, or the first.
/// Nil for an area with one price.
func seatLayerPickerAreaTier(_ area: GAArea, chosen: String?) -> CategoryTier? {
    let tiers = area.tiers ?? []
    return tiers.first { $0.id == chosen } ?? tiers.first
}

/// What the card of a standing area says while the buyer has asked for `wanted`
/// tickets of type `tierId`.
///
/// An area that is sold to one party asks for its guests. A party takes all of
/// its places, or as many as its range allows.
func seatLayerPickerAreaQuestion(
    _ area: GAArea,
    wanted: Int,
    tierId: String?,
    snapshot: SeatLayerPickerSnapshot?,
    strings: SeatLayerPickerStrings,
    money: (Double, String) -> String
) -> SeatLayerPickerPlacesQuestion {
    let amounts = seatLayerStandingAmounts(area, snapshot: snapshot)
    let count = amounts?.nearest(to: wanted) ?? 0
    let party = area.bookingMode == "whole" || area.bookingMode == "variable"
    let tier = seatLayerPickerAreaTier(area, chosen: tierId)
    let currency = tier?.currency ?? area.currency ?? snapshot?.currency ?? "USD"
    let one = tier?.price ?? area.price
    let price = one.map { money($0, currency) }
    let total = amounts == nil ? nil : one.map { money($0 * Double(count), currency) }

    let kind = seatLayerPickerFirstWord(area.displayType, nil) ?? strings.text(.generalAdmission)
    let title = seatLayerPickerFirstWord(area.displayLabel, area.label)
    let answer: String
    if party {
        let words = strings.text(area.bookingMode == "whole" ? .bookWholeArea : .bookWord)
        answer = [words, total].compactMap { $0 }.joined(separator: seatLayerPickerFactSeparator)
    } else if let total {
        answer = strings.text(
            SeatLayerPickerPluralKeys.addTicketsFor, count: count, replacing: ["price": total]
        )
    } else {
        answer = strings.text(.addTickets)
    }
    return SeatLayerPickerPlacesQuestion(
        kind: title == nil ? "" : kind,
        title: title ?? kind,
        price: party ? nil : price,
        priceWords: party
            ? price.map { strings.text(.perGuestPrice, replacing: ["price": $0]) }
            : nil,
        notes: seatLayerPickerAreaNotes(area, strings: strings),
        row: SeatLayerPickerCountRow(
            title: strings.text(party ? .numberOfGuests : .howManyTickets),
            detail: seatLayerPickerAreaDetail(
                area, count: count, amounts: amounts, snapshot: snapshot, strings: strings
            ),
            count: count,
            least: amounts?.minimum ?? 0,
            most: amounts?.maximum ?? 0,
            fewer: strings.text(party ? .fewerGuests : .fewerTickets),
            more: strings.text(party ? .moreGuests : .moreTickets)
        ),
        answer: answer,
        possible: amounts != nil
    )
}

/// The small line under the question: how many places are left, until the
/// order's own limit is what stops the buyer. For a party it is the range.
private func seatLayerPickerAreaDetail(
    _ area: GAArea,
    count: Int,
    amounts: SeatLayerStandingAmounts?,
    snapshot: SeatLayerPickerSnapshot?,
    strings: SeatLayerPickerStrings
) -> String? {
    let free = seatLayerStandingPlacesFree(area, snapshot: snapshot)
    let left = free.map { strings.text(.seatsLeft, replacing: ["count": String($0)]) }
    let limit = snapshot.map { seatLayerPickerLimitWords($0.maxSelection, strings: strings) }
    guard let amounts else {
        // Places are free, and the order takes no more of them.
        return free == 0 ? left : limit
    }
    switch area.bookingMode {
    case "whole":
        return nil
    case "variable":
        return strings.text(.chooseMinMaxGuests, replacing: [
            "min": String(amounts.minimum), "max": String(amounts.maximum),
        ])
    default:
        guard count == amounts.maximum, free.map({ $0 > amounts.maximum }) ?? true else { return left }
        return limit ?? left
    }
}

/// What there is to know about a standing area: its wheelchair places and its
/// way in.
func seatLayerPickerAreaNotes(
    _ area: GAArea,
    strings: SeatLayerPickerStrings
) -> [SeatLayerSeatNote] {
    var notes: [SeatLayerSeatNote] = []
    if (area.wheelchairPlaces ?? 0) > 0 {
        notes.append(SeatLayerSeatNote(
            key: "access:wheelchair",
            iconKey: "wheelchair",
            title: strings.accessNeed("wheelchair"),
            tone: .access,
            note: strings.text(
                .seatsLeft, replacing: ["count": String(max(0, area.wheelchairAvailable ?? 0))]
            )
        ))
    }
    if let entrance = seatLayerPickerFirstWord(area.entrance, nil) {
        notes.append(SeatLayerSeatNote(
            key: "place:entrance",
            iconKey: "entrance",
            title: strings.text(.entrance),
            tone: .place,
            note: entrance
        ))
    }
    return notes
}
