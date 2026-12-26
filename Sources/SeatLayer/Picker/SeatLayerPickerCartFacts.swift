import Foundation

/// What a cart card says: a place, and where in it a ticket is.

/// One fact about a ticket: the word that says what it is, and its value.
/// Either may be empty: "2 tickets" is all word, a bare label all value.
struct SeatLayerPickerCartFact: Equatable {
    let word: String
    let value: String

    init(word: String = "", value: String = "") {
        self.word = word
        self.value = value
    }

    /// How the fact is read out: "Row D".
    var text: String {
        [word, value].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// A cart card's words: its name, and the facts behind it.
struct SeatLayerPickerCartCardText: Equatable {
    /// The section, the suite, the table or the standing area.
    let name: String
    let facts: [SeatLayerPickerCartFact]
    /// A numbered seat's row, "Row D"; nil for everything else.
    var row: SeatLayerPickerCartFact?
    /// A numbered seat's number, "6"; nil for everything else.
    var seatNumber: String?
    /// The ticket type, where the buyer had one to choose.
    var type = ""

    /// "Row D · Seat 6 · Adult".
    var line: String { facts.map(\.text).joined(separator: seatLayerPickerFactSeparator) }
}

/// Works out what the card of `line` says.
///
/// A seat says its row, or its table, and its number, a table that is sold as one
/// its guests, a whole suite the page's own words, a standing area how many tickets it holds. The ticket type
/// follows only where the buyer had one to choose (`tierChoices` of two or
/// more). The category is left out: its colour leads the card. On a chart with
/// no sections it names the card instead.
func seatLayerPickerCartCardText(
    line: SeatLayerPickerCartLine,
    seat: SelectedSeat?,
    suite: SeatLayerPickerSuite?,
    sectionCode: String?,
    categoryLabel: String?,
    tierChoices: Int,
    strings: SeatLayerPickerStrings
) -> SeatLayerPickerCartCardText {
    if let suite {
        let words = [seatLayerPickerSuiteGuests(suite, strings: strings), suite.kindText ?? ""]
        return SeatLayerPickerCartCardText(
            name: suite.name,
            facts: words.filter { !$0.isEmpty }.map { SeatLayerPickerCartFact(word: $0) }
        )
    }

    let label = seatLayerPickerFirstWord(line.displayLabel, line.label) ?? ""
    let section = seatLayerPickerFirstWord(line.sectionLabel, seat?.sectionLabel)
    let row = seatLayerPickerFirstWord(line.rowLabel, seat?.rowLabel)
    let number = seatLayerPickerFirstWord(line.seatNumber, seat?.seatNumber)
    let category = categoryLabel?.trimmingCharacters(in: .whitespaces) ?? ""
    let tier = tierChoices > 1 ? line.tierName?.trimmingCharacters(in: .whitespaces) ?? "" : ""

    let name: String
    var facts: [SeatLayerPickerCartFact]
    var rowFact: SeatLayerPickerCartFact?
    switch line.objectType {
    case "ga":
        name = seatLayerPickerFirstWord(line.displayLabel, line.sectionLabel) ?? label
        facts = [SeatLayerPickerCartFact(word: strings.ticketCount(line.quantity))]
    case "table" where number == nil:
        let table = row ?? seatLayerPickerFirstWord(line.displayLabel, seat?.displayLabel) ?? label
        name = seatLayerPickerTableTitle(table, strings: strings)
        facts = [SeatLayerPickerCartFact(
            word: seatLayerPickerGuestCount(line.quantity, strings: strings)
        )]
    default:
        name = section ?? (category.isEmpty ? label : category)
        facts = []
        let shortRow = seatLayerPickerRowLabel(row, section: section, sectionCode: sectionCode)
        if !shortRow.isEmpty {
            let word = seat.map { seatLayerPickerRowWord($0, strings: strings) }
                ?? seatLayerPickerRowWord(objectType: line.objectType, strings: strings)
            // A table's name may have the word already, and says it once.
            let named = seatLayerPickerNameWithWord(word, shortRow)
            let fact = SeatLayerPickerCartFact(
                word: String(named.prefix(word.count)),
                value: String(named.dropFirst(word.count + 1))
            )
            facts.append(fact)
            if number != nil { rowFact = fact }
        }
        // A label that is not a seat number stands without the word for a seat.
        let place = number ?? label
        if !place.isEmpty, number != nil || place.lowercased() != name.lowercased() {
            let word = seat.map { seatLayerPickerSeatWord($0, strings: strings) }
                ?? strings.text(line.objectType == "booth" ? .placeWord : .seatWord)
            facts.append(SeatLayerPickerCartFact(
                word: number == nil ? "" : seatLayerPickerWordInASentence(word),
                value: place
            ))
        }
    }
    if !tier.isEmpty { facts.append(SeatLayerPickerCartFact(word: tier)) }
    return SeatLayerPickerCartCardText(
        name: name,
        facts: facts,
        row: rowFact,
        seatNumber: rowFact == nil ? nil : number,
        type: tier
    )
}

/// `text` with its spaces kept, so that a line wraps between two facts and
/// never inside a short one.
func seatLayerPickerKeptTogether(_ text: String) -> String {
    text.replacingOccurrences(of: " ", with: "\u{00a0}")
}
