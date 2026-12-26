import Foundation

// A table that is sold as one: how many come to it, and the words that ask for
// them. The seat card, the prompt of a table and the cart all use these.

/// The guests of a table that takes a party of any size it has room for.
struct SeatLayerPickerTableParty: Equatable {
    /// The table they come to.
    let label: String
    /// How many come.
    var guests: Int
    let least: Int
    /// The most there can be: what sits at the table, and what the order still
    /// takes.
    let most: Int
    /// How many sit at the table.
    let chairs: Int
    /// How many the cart has the table for; nil while it is not there.
    var had: Int?

    /// Whether the table takes parties of another size. The table decides that,
    /// not what the rest of the order leaves of it: with no room left the buyer
    /// is asked all the same, and reads what the limit is.
    var chooses: Bool { least < chairs }

    /// `step` guests more than now, or fewer where it is below zero.
    func stepped(by step: Int) -> Int { min(max(guests + step, least), most) }
}

/// The number the page is told with the seat of a card: the guests who come to a
/// table, where it lights as many chairs, or else how many seats are asked for.
/// Nil where the card asks about one seat only.
func seatLayerPickerNumberNamed(
    party: SeatLayerPickerTableParty?,
    seats: Int,
    offersMore: Bool
) -> Int? {
    party?.guests ?? (offersMore ? seats : nil)
}

/// Which card asks how many guests come to a table.
enum SeatLayerPickerTableAsker: Sendable, Equatable {
    /// The layout has not said. A table prompt that stands in it asks, and
    /// without one the seat card does.
    case undecided
    /// The seat card, as about any other seat.
    case card
    /// The ready-made prompt, `SeatLayerPickerTablePrompt`.
    case prompt
    /// A part of the app's own. The picker then asks nowhere, also not about a
    /// table that the cart has.
    case app
}

/// Who asks in the ready-made layout.
///
/// A seat card of the app's own knows nothing of the guests, and a table is
/// nothing to buy before they are known: beside that one the prompt asks, and so
/// it does where seats are not confirmed at all.
func seatLayerPickerTableAsker(
    readyMadeSeatCard: Bool,
    confirmSelection: Bool,
    ownTablePrompt: Bool
) -> SeatLayerPickerTableAsker {
    if ownTablePrompt { return .app }
    return readyMadeSeatCard && confirmSelection ? .card : .prompt
}

/// Whether `seat` is a table that is sold as one, to one party.
func seatLayerPickerIsWholeTable(_ seat: SelectedSeat) -> Bool {
    seat.objectType?.rawValue == "table"
        && !(seat.bookingMode?.trimmingCharacters(in: .whitespaces) ?? "").isEmpty
}

/// Whether the buyer says how many come to `seat`.
func seatLayerPickerAsksForParty(_ seat: SelectedSeat) -> Bool {
    seatLayerPickerIsWholeTable(seat)
        && seat.bookingMode?.trimmingCharacters(in: .whitespaces) == "variable"
}

/// The party of `table`, beside the rest of the order.
///
/// - Parameters:
///   - chosen: the number the buyer has set on the card; nil for the table's own.
///   - had: how many the cart has it for; nil while it is not there.
func seatLayerPickerTableParty(
    _ table: SelectedSeat,
    snapshot: SeatLayerPickerSnapshot?,
    chosen: Int? = nil,
    had: Int? = nil
) -> SeatLayerPickerTableParty {
    let least = positive(table.minOccupancy) ?? 1
    let chairs = max(least, positive(table.maxOccupancy) ?? positive(table.capacity) ?? least)
    var most = chairs
    if let snapshot, let limit = positive(snapshot.maxSelection) {
        // The guests it is counted for already make room for themselves.
        let own = snapshot.cartLines.first { $0.label == table.label }?.quantity ?? 0
        let others = max(0, seatLayerPickerTicketsTowardLimit(snapshot) - own)
        most = max(least, min(chairs, limit - others))
    }
    return SeatLayerPickerTableParty(
        label: table.label,
        guests: min(max(chosen ?? had ?? positive(table.quantity) ?? least, least), most),
        least: least,
        most: most,
        chairs: chairs,
        had: had
    )
}

private func positive(_ value: Int?) -> Int? {
    value.flatMap { $0 > 0 ? $0 : nil }
}

/// Whether the guests of `table` can be others than the cart has it for.
func seatLayerPickerGuestsCanChange(
    _ table: SelectedSeat,
    snapshot: SeatLayerPickerSnapshot?
) -> Bool {
    guard seatLayerPickerAsksForParty(table) else { return false }
    return seatLayerPickerTableParty(table, snapshot: snapshot).chooses
}

// MARK: - The words

/// "Table 5" for a table named "5", and for one whose name has the word already.
func seatLayerPickerTableTitle(_ name: String, strings: SeatLayerPickerStrings) -> String {
    seatLayerPickerNameWithWord(
        seatLayerPickerWordInASentence(strings.text(.tableWord)), name
    )
}

/// `name` behind the word for what it names, unless it begins with that word.
func seatLayerPickerNameWithWord(_ word: String, _ name: String) -> String {
    name.lowercased().hasPrefix("\(word.lowercased()) ") ? name : "\(word) \(name)"
}

/// "4 guests".
func seatLayerPickerGuestCount(_ guests: Int, strings: SeatLayerPickerStrings) -> String {
    strings.text(SeatLayerPickerPluralKeys.guestCount, count: guests)
}

/// The row that asks for the guests of a table.
///
/// It says how many sit there, until the order's own limit is what stops the
/// buyer.
func seatLayerPickerGuestRow(
    _ party: SeatLayerPickerTableParty,
    snapshot: SeatLayerPickerSnapshot?,
    strings: SeatLayerPickerStrings
) -> SeatLayerPickerCountRow {
    let limited = party.guests == party.most && party.most < party.chairs
    return SeatLayerPickerCountRow(
        title: strings.text(.guestsWord),
        detail: limited
            ? seatLayerPickerLimitWords(snapshot?.maxSelection ?? party.most, strings: strings)
            : party.least == party.chairs ? nil : strings.text(.atThisTable, replacing: [
                "min": String(party.least), "max": String(party.chairs),
            ]),
        count: party.guests,
        least: party.least,
        most: party.most,
        fewer: strings.text(.fewerGuests),
        more: strings.text(.moreGuests),
        keys: party.chooses
    )
}

/// What the seat card says about a table that is sold as one.
enum SeatLayerPickerTablePart: Equatable {
    /// How many come. Without keys the number stands as it is.
    case guests(SeatLayerPickerCountRow)
    /// Nobody else sits there. It has as many guests as chairs.
    case whole(guests: Int)
}

/// The part of the card for `table`. `party` is nil where the number cannot be
/// changed: the table is sold whole, or the sale has ended.
func seatLayerPickerTablePart(
    _ table: SelectedSeat,
    party: SeatLayerPickerTableParty?,
    snapshot: SeatLayerPickerSnapshot?,
    strings: SeatLayerPickerStrings
) -> SeatLayerPickerTablePart {
    if let party, party.chooses {
        return .guests(seatLayerPickerGuestRow(party, snapshot: snapshot, strings: strings))
    }
    let guests = party?.guests ?? seatLayerPickerGuests(of: table)
    guard seatLayerPickerGuestsCanChange(table, snapshot: snapshot) else {
        return .whole(guests: guests)
    }
    return .guests(SeatLayerPickerCountRow(
        title: strings.text(.guestsWord),
        count: guests,
        most: guests,
        fewer: strings.text(.fewerGuests),
        more: strings.text(.moreGuests),
        keys: false
    ))
}

/// The button of a card about a table that is sold as one.
///
/// `party` is nil for one that is sold whole. In the cart, such a table can
/// only leave it again.
func seatLayerPickerTableAnswer(
    _ party: SeatLayerPickerTableParty?,
    inCart: Bool,
    strings: SeatLayerPickerStrings
) -> String {
    guard let party, party.chooses else {
        return strings.text(inCart ? .removeTable : .addTable)
    }
    return seatLayerPickerPartyAnswer(party, strings: strings)
}

/// "Add table for 4", and for a table that the cart has, "Keep 4 guests" or
/// "Change to 5 guests".
private func seatLayerPickerPartyAnswer(
    _ party: SeatLayerPickerTableParty,
    strings: SeatLayerPickerStrings
) -> String {
    guard let had = party.had else {
        return strings.text(.addTableFor, replacing: ["count": String(party.guests)])
    }
    return strings.text(
        party.guests == had ? .keepGuests : .changeGuests,
        replacing: ["guests": seatLayerPickerGuestCount(party.guests, strings: strings)]
    )
}

/// The button's words now, and then every other that it can come to show while
/// the buyer counts, so that the card has room for each of them from the start.
func seatLayerPickerTableAnswers(
    _ party: SeatLayerPickerTableParty?,
    inCart: Bool,
    strings: SeatLayerPickerStrings
) -> [String] {
    let now = seatLayerPickerTableAnswer(party, inCart: inCart, strings: strings)
    guard let party, party.chooses else { return [now] }
    return [now] + seatLayerPickerPartyAnswers(party, strings: strings).filter { $0 != now }
}

/// What the button says for the longest numbers. The last one is the longest, and
/// where the cart has the table for that many, the one before it says the other
/// of its two words.
func seatLayerPickerPartyAnswers(
    _ party: SeatLayerPickerTableParty,
    strings: SeatLayerPickerStrings
) -> [String] {
    [party.most, max(party.least, party.most - 1), party.had].compactMap { $0 }.map { guests in
        var other = party
        other.guests = guests
        return seatLayerPickerPartyAnswer(other, strings: strings)
    }
}

/// What the prompt of a table says: the seat card's question, on a card of its
/// own. `category` is its category's name.
func seatLayerPickerTableQuestion(
    _ table: SelectedSeat,
    party: SeatLayerPickerTableParty,
    category: String?,
    snapshot: SeatLayerPickerSnapshot?,
    strings: SeatLayerPickerStrings,
    money: (Double, String) -> String
) -> SeatLayerPickerPlacesQuestion {
    let price = seatLayerPickerSeatCardPrice(
        [table],
        suite: nil,
        tierId: nil,
        guests: party.guests,
        fallbackCurrency: snapshot?.currency
    )
    return SeatLayerPickerPlacesQuestion(
        kind: category?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
        title: seatLayerPickerTableTitle(seatLayerPickerTableName(table), strings: strings),
        price: price.map { money($0.total, $0.currency) },
        each: price.flatMap { price in
            price.each.map {
                strings.text(.priceEach, replacing: ["price": money($0, price.currency)])
            }
        },
        notes: seatLayerSeatNotes(for: table, strings: strings),
        row: seatLayerPickerGuestRow(party, snapshot: snapshot, strings: strings),
        answer: seatLayerPickerPartyAnswer(party, strings: strings)
    )
}
