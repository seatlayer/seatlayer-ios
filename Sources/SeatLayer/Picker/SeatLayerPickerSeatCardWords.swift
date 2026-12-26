import Foundation

// What the seat card says: where the seat is and what it is called, the numbers
// of several seats, and what they cost together. Nothing here draws.

/// What a seat card is about, in two lines.
struct SeatLayerPickerSeatCardNames: Equatable {
    /// Where it is: "Stalls D · Standard". May be empty.
    let place: String
    /// What it is: "Row D, seats 3 to 5".
    let title: String
}

/// Where a seat's number stands in a count: 7 for "7", 3 for "C"; nil for one
/// that counts nothing.
private func rank(_ number: String) -> Int? {
    let letters = Array(number.unicodeScalars)
    if !letters.isEmpty, letters.allSatisfy({ (48...57).contains($0.value) }) { return Int(number) }
    guard letters.count == 1, letters[0].properties.isAlphabetic, letters[0].isASCII else { return nil }
    return Int(number.uppercased().unicodeScalars.first?.value ?? 0)
}

/// "3", "3 and 4", "3 to 5", and "1, 3, and 5" where the row counts in twos.
func seatLayerPickerSeatNumbers(
    _ numbers: [String],
    strings: SeatLayerPickerStrings
) -> String {
    let ranked = numbers.map { (number: $0, rank: rank($0)) }
    let counts = ranked.allSatisfy { $0.rank != nil }
    let ordered = counts
        ? ranked.sorted { ($0.rank ?? 0) < ($1.rank ?? 0) }
        : ranked
    let words = ordered.map(\.number)
    guard let first = words.first, let last = words.last, words.count > 1 else {
        return words.first ?? ""
    }
    if words.count == 2 {
        return strings.text(.listPair, replacing: ["first": first, "second": last])
    }
    let steps = zip(ordered, ordered.dropFirst()).map { ($1.rank ?? 0) - ($0.rank ?? 0) }
    if counts, steps.allSatisfy({ $0 == 1 }) {
        return strings.text(.seatRange, replacing: ["from": first, "to": last])
    }
    let list = words.dropFirst().dropLast().reduce(first) { list, number in
        strings.text(.listMiddle, replacing: ["first": list, "second": number])
    }
    return strings.text(.listLast, replacing: ["first": list, "second": last])
}

/// The names on the card about `seats`, the first of which was pressed.
///
/// `category` is the category's name, or nil where the card leaves it out.
func seatLayerPickerSeatCardNames(
    _ seats: [SelectedSeat],
    suite: SeatLayerPickerSuite? = nil,
    category: String? = nil,
    strings: SeatLayerPickerStrings,
    sectionCode: String? = nil,
    inCart: Bool = false
) -> SeatLayerPickerSeatCardNames {
    let kind = category?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard let seat = seats.first else { return SeatLayerPickerSeatCardNames(place: kind, title: "") }
    if let suite {
        let name = suite.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return SeatLayerPickerSeatCardNames(
            place: joined([kind, seatLayerPickerSuiteGuests(suite, strings: strings)]),
            title: name.isEmpty ? seat.buyerFacingLabel : name
        )
    }
    let section = seat.sectionLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    // A ticket in the cart has its type already, where there was one to choose.
    let tiers = inCart ? seat.tiers ?? [] : []
    let bought = tiers.count > 1 ? tiers.first { $0.id == seat.tierId }?.name : nil
    let facts = [
        section,
        sameName(kind, section) ? "" : kind,
        bought?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    ]
    // How many come to a table is a question of the card's own, further down.
    if seatLayerPickerIsWholeTable(seat) {
        return SeatLayerPickerSeatCardNames(
            place: joined(facts),
            title: seatLayerPickerTableTitle(seatLayerPickerTableName(seat), strings: strings)
        )
    }
    return SeatLayerPickerSeatCardNames(
        place: joined(facts),
        title: seatTitle(seats, strings: strings, sectionCode: sectionCode)
    )
}

private func joined(_ facts: [String]) -> String {
    facts.filter { !$0.isEmpty }.joined(separator: seatLayerPickerFactSeparator)
}

private func sameName(_ a: String, _ b: String) -> Bool {
    a.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        == b.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
}

private func seatTitle(
    _ seats: [SelectedSeat],
    strings: SeatLayerPickerStrings,
    sectionCode: String?
) -> String {
    let seat = seats[0]
    let own = seat.seatNumber?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if seat.objectType?.rawValue == "booth" || own.isEmpty {
        return seat.displayLabel ?? seat.rowLabel ?? seat.label
    }
    let several = seats.count > 1
    let numbers = several
        ? seatLayerPickerSeatNumbers(
            seats.map { one in
                let number = one.seatNumber?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return number.isEmpty ? one.buyerFacingLabel : number
            },
            strings: strings
        )
        : own
    let row = seatLayerPickerRowLabel(
        seat.rowLabel,
        section: seat.sectionLabel,
        sectionCode: sectionCode
    )
    guard !row.isEmpty else {
        return several
            ? strings.text(.seatsAlone, replacing: ["seats": numbers])
            : strings.text(.seatAlone, replacing: ["seat": numbers])
    }
    // The sentence has the word for a row in it. A box, a bench, a table or a
    // chart's own word stands in its place.
    let word = seatLayerPickerRowWord(seat, strings: strings)
    let place = seatLayerPickerNameWithWord(word, row)
    let sentence = several
        ? strings.text(.rowSeats, replacing: ["row": row, "seats": numbers])
        : strings.text(.rowSeat, replacing: ["row": row, "seat": numbers])
    if sameName(word, strings.text(.rowWord))
        || (place != row && sentence.lowercased().contains(word.lowercased())) {
        return sentence
    }
    return several
        ? strings.text(.placeSeats, replacing: ["place": place, "seats": numbers])
        : strings.text(.placeSeat, replacing: ["place": place, "seat": numbers])
}

/// Everything a card is about, as the one sentence that names it to a screen
/// reader: this seat, there, at this price.
func seatLayerPickerCardSentence(
    _ names: SeatLayerPickerSeatCardNames,
    price: String?,
    strings: SeatLayerPickerStrings
) -> String {
    let parts = [names.title, names.place, price ?? ""].filter { !$0.isEmpty }
    return strings.text(.seatIdentity, replacing: ["parts": parts.joined(separator: ", ")])
}

/// What the seats of a card cost.
struct SeatLayerPickerSeatCardPrice: Equatable {
    /// All of them together, or the whole suite.
    let total: Double
    /// One of several, where they all cost the same.
    let each: Double?
    let currency: String
}

/// What `seats` cost together with the ticket type `tierId`, or nil where the
/// page has not said what one of them costs: a part of a sum is no price.
///
/// A whole suite has one price of its own; what its seats carry are parts.
///
/// - Parameter guests: how many the buyer has said come to a table; nil for the
///   table's own number.
func seatLayerPickerSeatCardPrice(
    _ seats: [SelectedSeat],
    suite: SeatLayerPickerSuite?,
    tierId: String?,
    guests: Int? = nil,
    fallbackCurrency: String?
) -> SeatLayerPickerSeatCardPrice? {
    let fallback = fallbackCurrency ?? "USD"
    if let suite {
        return suite.price.map {
            SeatLayerPickerSeatCardPrice(total: $0, each: nil, currency: suite.currency ?? fallback)
        }
    }
    // A table that is sold as one costs its price for each guest, as in the cart.
    let places = seats.flatMap {
        Array(repeating: $0, count: max(1, guests ?? seatLayerPickerGuests(of: $0)))
    }
    let quotes = places.compactMap {
        SeatLayerPickerTiering.quote(for: $0, preferred: tierId, fallbackCurrency: fallbackCurrency)
    }
    guard let first = quotes.first, quotes.count == places.count else { return nil }
    return SeatLayerPickerSeatCardPrice(
        total: quotes.reduce(0) { $0 + $1.amount },
        each: quotes.count > 1 && quotes.allSatisfy { $0.amount == first.amount } ? first.amount : nil,
        currency: first.currency ?? fallback
    )
}
