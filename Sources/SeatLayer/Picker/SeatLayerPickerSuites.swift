import Foundation

/// The suite a selected seat or a cart line belongs to.
///
/// An event can sell a section as one suite: all of its seats to one buyer.
/// The page takes and gives back all of them together, so one label or one seat
/// of a suite stands for the whole of it.
public struct SeatLayerPickerSeatSuite: Codable, Sendable, Equatable {
    public var id: String
    /// The suite's name, ready to print.
    public var name: String
    /// How many seats it has.
    public var seats: Int

    public init(id: String, name: String, seats: Int) {
        self.id = id
        self.name = name
        self.seats = seats
    }
}

extension KeyedDecodingContainer {
    /// A suite that cannot be read is left out, and never costs the seat that
    /// carries it.
    func decodeIfPresent(
        _ type: SeatLayerPickerSeatSuite.Type,
        forKey key: Key
    ) throws -> SeatLayerPickerSeatSuite? {
        guard let value = try? decode(JSONValue.self, forKey: key) else { return nil }
        return decodeSeatLayerPickerSeatSuite(value)
    }
}

/// One whole suite that is chosen or held.
///
/// The words arrive from the page in its own language, ready to print. A field
/// the page did not send is nil.
public struct SeatLayerPickerSuite: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    /// How many guests it is for.
    public let guests: Int
    /// "8 guests".
    public let guestsText: String?
    /// "Whole suite": what stands in the place of a ticket type.
    public let kindText: String?
    /// "Rows D–E, seats 1–4", or nil on a plan without rows.
    public let placeText: String?
    /// What the organizer includes, or nil.
    public let includedText: String?
    /// The words of the button that adds the suite.
    public let addText: String?
    /// The words of the button that gives it back.
    public let removeText: String?
    /// The price of the whole suite, or nil while the page has not said it.
    /// The lines of a suite each carry a part: never print one of those.
    public let price: Double?
    public let currency: String?
    public let labels: [String]
    public let seatIds: [String]

    init(
        id: String,
        name: String,
        guests: Int,
        guestsText: String? = nil,
        kindText: String? = nil,
        placeText: String? = nil,
        includedText: String? = nil,
        addText: String? = nil,
        removeText: String? = nil,
        price: Double? = nil,
        currency: String? = nil,
        labels: [String] = [],
        seatIds: [String] = []
    ) {
        self.id = id
        self.name = name
        self.guests = guests
        self.guestsText = guestsText
        self.kindText = kindText
        self.placeText = placeText
        self.includedText = includedText
        self.addText = addText
        self.removeText = removeText
        self.price = price
        self.currency = currency
        self.labels = labels
        self.seatIds = seatIds
    }

    /// "8 guests · Whole suite".
    public var detail: String {
        [guestsText, kindText].compactMap { $0 }.joined(separator: " · ")
    }
}

public extension SeatLayerPickerCartLine {
    /// The id of the suite this line is a part of, or nil for a ticket of its
    /// own. Lines that share it are one suite: draw them as one, with the price
    /// of `SeatLayerPickerSnapshot.suite(of:)`.
    var suiteId: String? { suite?.id }
}

public extension SeatLayerPickerSnapshot {
    /// The suite `seat` stands for, or nil for a seat sold on its own.
    ///
    /// For a moment after a suite is chosen the page can still leave it out of
    /// `suites`. The answer then has the name and the number of guests, and no
    /// price; the next snapshot has the rest.
    func suite(of seat: SelectedSeat) -> SeatLayerPickerSuite? {
        seatLayerPickerSuite(seat.suite, in: suites)
    }

    /// The suite `line` is a part of, or nil for a ticket of its own.
    func suite(of line: SeatLayerPickerCartLine) -> SeatLayerPickerSuite? {
        seatLayerPickerSuite(line.suite, in: suites)
    }
}

func seatLayerPickerSuite(
    _ named: SeatLayerPickerSeatSuite?,
    in suites: [SeatLayerPickerSuite]
) -> SeatLayerPickerSuite? {
    guard let named else { return nil }
    return suites.first { $0.id == named.id }
        ?? SeatLayerPickerSuite(id: named.id, name: named.name, guests: named.seats)
}

// MARK: - Decoding

/// `{ id, name, seats }`, on a seat or a line. Without an id or a name there is
/// no suite to draw.
func decodeSeatLayerPickerSeatSuite(_ value: JSONValue?) -> SeatLayerPickerSeatSuite? {
    guard let item = value?.objectValue,
          let id = seatLayerPickerPrintable(item["id"]),
          let name = seatLayerPickerPrintable(item["name"]) else { return nil }
    return SeatLayerPickerSeatSuite(id: id, name: name, seats: wholeNumber(item["seats"]) ?? 0)
}

/// The suite of one cart line, which names it by `suiteId` and can describe it
/// in `suite`. A line with the id alone is named by its section: the section
/// is what is sold.
func decodeSeatLayerPickerLineSuite(
    _ item: [String: JSONValue],
    label: String
) -> SeatLayerPickerSeatSuite? {
    let described = decodeSeatLayerPickerSeatSuite(item["suite"])
    guard let id = seatLayerPickerPrintable(item["suiteId"]) else { return described }
    return SeatLayerPickerSeatSuite(
        id: id,
        name: described?.name ?? seatLayerPickerPrintable(item["sectionLabel"]) ?? label,
        seats: described?.seats ?? 0
    )
}

/// `snapshot.suites`. An entry without an id or a name is left out, and so is
/// one that repeats an id.
func decodeSeatLayerPickerSuites(_ value: JSONValue?) -> [SeatLayerPickerSuite] {
    var seen = Set<String>()
    return (value?.arrayValue ?? []).compactMap { entry in
        guard let item = entry.objectValue,
              let id = seatLayerPickerPrintable(item["id"]),
              let name = seatLayerPickerPrintable(item["name"]),
              seen.insert(id).inserted else { return nil }
        let labels = (item["labels"]?.arrayValue ?? []).compactMap { seatLayerPickerPrintable($0) }
        let seatIds = (item["seatIds"]?.arrayValue ?? []).compactMap { seatLayerPickerPrintable($0) }
        let price = item["price"]?.doubleValue.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        return SeatLayerPickerSuite(
            id: id,
            name: name,
            guests: wholeNumber(item["guests"]) ?? max(labels.count, seatIds.count),
            guestsText: seatLayerPickerPrintable(item["guestsText"]),
            kindText: seatLayerPickerPrintable(item["kindText"]),
            placeText: seatLayerPickerPrintable(item["placeText"]),
            includedText: seatLayerPickerPrintable(item["includedText"]),
            addText: seatLayerPickerPrintable(item["addText"]),
            removeText: seatLayerPickerPrintable(item["removeText"]),
            price: price,
            currency: seatLayerPickerPrintable(item["currency"]),
            labels: labels,
            seatIds: seatIds
        )
    }
}

private func wholeNumber(_ value: JSONValue?) -> Int? {
    guard let number = value?.doubleValue,
          let whole = Int(exactly: number),
          whole >= 0 else { return nil }
    return whole
}

/// The lines with the suite of the seat they stand for, where the page named it
/// on the seat alone.
func seatLayerPickerLinesNamingSuites(
    _ lines: [SeatLayerPickerCartLine],
    selection: [SelectedSeat]
) -> [SeatLayerPickerCartLine] {
    var suites: [String: SeatLayerPickerSeatSuite] = [:]
    for seat in selection { if let suite = seat.suite { suites[seat.label] = suite } }
    guard !suites.isEmpty else { return lines }
    return lines.map { line in
        guard line.suite == nil, let suite = suites[line.label] else { return line }
        var named = line
        named.suite = suite
        return named
    }
}

// MARK: - One suite, one question

/// The seat the next seat card asks about: the one tapped last, or for a suite
/// the first of its seats, because the page selects all of them on one tap.
///
/// A table that takes a number of guests is one of them only where the seat card
/// asks for that number (`tables`). A suite with an answered seat is answered.
///
/// Several seats on one card (`together`) are one question, asked of the
/// pressed one. The others are never asked about on their own: once that seat
/// is answered for, so are they.
func seatLayerPickerNextQuestion(
    in selection: [SelectedSeat],
    answered: Set<String>,
    together: SeatLayerSeatsTogether? = nil,
    tables: Bool = false
) -> SelectedSeat? {
    var waiting = selection.filter { seat in
        guard tables || !seatLayerPickerAsksForParty(seat),
              SeatLayerPickerProjections.seatIdentity(seat) != nil else { return false }
        return !seatLayerPickerIsAnswered(seat, in: selection, answered: answered)
    }
    if let together {
        if let pressed = waiting.first(where: { $0.id == together.seatId }) { return pressed }
        waiting.removeAll { together.seatIds.contains($0.id) }
    }
    guard let last = waiting.last, let suite = last.suite else { return waiting.last }
    return waiting.first { $0.suite?.id == suite.id }
}

/// Whether the buyer has answered for `seat`, or for one of those it stands for.
func seatLayerPickerIsAnswered(
    _ seat: SelectedSeat,
    in selection: [SelectedSeat],
    answered: Set<String>
) -> Bool {
    seatLayerPickerSeats(with: seat, in: selection).contains { member in
        SeatLayerPickerProjections.seatIdentity(member).map { answered.contains($0) } ?? false
    }
}

/// `seat` and every selected seat that it stands for: those of its suite, and
/// those that are sold only with it.
func seatLayerPickerSeats(
    with seat: SelectedSeat,
    in selection: [SelectedSeat]
) -> [SelectedSeat] {
    guard let suite = seat.suite else {
        return [seat] + selection.filter { $0.id != seat.id && seat.isSold(with: $0) }
    }
    return [seat] + selection.filter { $0.suite?.id == suite.id }
}

// MARK: - The cart

/// What the cart holds, with each suite at the price the page gave for it.
///
/// - Parameter pageTotal: the page's own total, given only when `lines` is the
///   page's whole cart. It is what the cart costs while the page has not said a
///   suite's price yet. Without it the total has no currency, and is not
///   printed.
func seatLayerPickerCartTotals(
    _ lines: [SeatLayerPickerCartLine],
    suites: [SeatLayerPickerSuite],
    pageTotal: Double? = nil
) -> SeatLayerPickerCartTotals {
    let plain = SeatLayerPickerProjections.totals(lines)
    let chosen = seatLayerPickerOneLinePerSuite(lines).filter { $0.suite != nil }
    guard !chosen.isEmpty else { return plain }

    let others = lines.filter { $0.suite == nil }
    var total = SeatLayerPickerProjections.totals(others).total
    var currencies = Set(others.map(\.currency))
    var priced = true
    for line in chosen {
        let suite = seatLayerPickerSuite(line.suite, in: suites)
        currencies.insert(suite?.currency ?? line.currency)
        if let price = suite?.price { total += price } else { priced = false }
    }
    currencies = currencies.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    if !priced, let pageTotal { total = pageTotal }
    let known = priced || pageTotal != nil
    return SeatLayerPickerCartTotals(
        quantity: plain.quantity,
        total: total,
        currency: known && currencies.count == 1 ? currencies.first : nil,
        hasMixedCurrencies: currencies.count > 1
    )
}

/// `lines` with only the first line of each suite. One removal for any line of
/// a suite gives back all of it, so a command per line would ask for seats that
/// are gone.
func seatLayerPickerOneLinePerSuite(
    _ lines: [SeatLayerPickerCartLine]
) -> [SeatLayerPickerCartLine] {
    var seen = Set<String>()
    return lines.filter { line in line.suiteId.map { seen.insert($0).inserted } ?? true }
}

/// How many tickets `lines` are, with a suite as one.
func seatLayerPickerTicketsWithSuitesAsOne(_ lines: [SeatLayerPickerCartLine]) -> Int {
    seatLayerPickerOneLinePerSuite(lines).reduce(0) { sum, line in
        sum + (line.suite == nil ? max(1, line.quantity) : 1)
    }
}

/// How much of `maxSelection` the cart uses up: its tickets, with a suite as
/// one, as the page counts them.
func seatLayerPickerTicketsTowardLimit(_ snapshot: SeatLayerPickerSnapshot) -> Int {
    let parts = snapshot.cartLines.filter { $0.suite != nil }
    let seats = parts.reduce(0) { $0 + max(0, $1.quantity) }
    return max(0, snapshot.ticketCount - seats + seatLayerPickerOneLinePerSuite(parts).count)
}

/// One card of the cart list, under the identity the list draws it with.
struct SeatLayerPickerCartRow: Equatable {
    let id: String
    /// The ticket, the first line of the suite, or the first of the same
    /// standing tickets with the number of all of them.
    let line: SeatLayerPickerCartLine
    /// The suite the card stands for, or nil for one ticket.
    let suite: SeatLayerPickerSuite?
    /// The lines that leave the cart with the card's ×. One line of a suite
    /// gives back all of it.
    let labels: [String]
}

/// The cards of the cart: one per ticket, one per suite where its first line
/// stood, and one for the standing tickets of an area that are the same.
///
/// The card of standing tickets keeps its identity while their number changes.
func seatLayerPickerCartRows(
    _ lines: [SeatLayerPickerCartLine],
    suites: [SeatLayerPickerSuite]
) -> [SeatLayerPickerCartRow] {
    var seen = Set<String>()
    let together = seatLayerPickerStandingTogether(lines)
    return zip(seatLayerPickerCartRowIdentities(together), together).compactMap { identity, line in
        if let suite = seatLayerPickerSuite(line.suite, in: suites) {
            guard seen.insert(suite.id).inserted else { return nil }
            return SeatLayerPickerCartRow(
                id: "suite:\(suite.id)", line: line, suite: suite, labels: [line.label]
            )
        }
        return SeatLayerPickerCartRow(
            id: seatLayerPickerStandingKey(line).map { "standing:\($0)" } ?? identity,
            line: line,
            suite: nil,
            labels: seatLayerPickerStandingLike(line, in: lines).map(\.label)
        )
    }
}

/// The name of its suite for each chosen or held seat of one, by the seat's
/// label.
func seatLayerPickerSuiteNames(in snapshot: SeatLayerPickerSnapshot?) -> [String: String] {
    guard let snapshot else { return [:] }
    var names: [String: String] = [:]
    for line in snapshot.cartLines { names[line.label] = line.suite?.name }
    for seat in snapshot.selection { names[seat.label] = seat.suite?.name ?? names[seat.label] }
    return names
}

/// `labels` with a suite's name once in the place of its seats.
func seatLayerPickerNamesWithSuites(_ labels: [String], suites: [String: String]) -> [String] {
    var seen = Set<String>()
    return labels.compactMap { label in
        guard let suite = suites[label] else { return label }
        return seen.insert(suite).inserted ? suite : nil
    }
}

/// What was booked, by name: each ticket's label, a suite's name once, and the
/// standing tickets of an area that are the same once with their number,
/// "Dance Floor × 3".
func seatLayerPickerBookedNames(_ lines: [SeatLayerPickerCartLine]) -> [String] {
    seatLayerPickerStandingTogether(seatLayerPickerOneLinePerSuite(lines)).map { line in
        if let suite = line.suite { return suite.name }
        let name = seatLayerPickerFirstWord(line.displayLabel, line.label) ?? line.label
        return line.objectType == "ga" && line.quantity > 1 ? "\(name) × \(line.quantity)" : name
    }
}

// MARK: - The seat card

/// Where the suite is and what it includes, as the card's note bands. They
/// carry no icon.
func seatLayerPickerSuiteNotes(_ suite: SeatLayerPickerSuite) -> [SeatLayerSeatNote] {
    [("suite-place", suite.placeText), ("suite-included", suite.includedText)]
        .compactMap { key, text in
            text.map { SeatLayerSeatNote(key: key, iconKey: "", title: $0, tone: .note) }
        }
}

/// The words of the card's first answer: the page's own for a suite.
func seatLayerPickerCardPrimaryWords(
    _ seat: SelectedSeat,
    suite: SeatLayerPickerSuite?,
    question: SeatLayerPickerCardQuestion,
    strings: SeatLayerPickerStrings
) -> String {
    (question == .remove ? suite?.removeText : suite?.addText)
        ?? strings.text(seatLayerPickerCardPrimaryKey(seat, question: question))
}
