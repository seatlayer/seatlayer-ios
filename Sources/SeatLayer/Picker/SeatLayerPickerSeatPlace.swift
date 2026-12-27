import CoreGraphics
import Foundation

/// Where a seat is, in the words a seat card and a cart card print, and where
/// a tablet's card stands beside that seat. Nothing here draws.

/// Joins the facts of one place: "Stalls D · Row D · Seat 6".
let seatLayerPickerFactSeparator = " · "

/// A place in the two halves it is read in.
struct SeatLayerPickerSeatPlace: Equatable {
    /// The section's or the suite's name; empty where the page sent none.
    let section: String
    /// Where in it, fact by fact: "Row D", "Seat 6".
    let facts: [String]

    /// "Row D · Seat 6".
    var place: String { facts.joined(separator: seatLayerPickerFactSeparator) }

    /// The section's name first, then each fact.
    var parts: [String] { (section.isEmpty ? [] : [section]) + facts }

    /// "Stalls D · Row D · Seat 6".
    var sentence: String { parts.joined(separator: seatLayerPickerFactSeparator) }
}

/// `line` in the reading order of the picker's language.
///
/// A line takes its order from its first letter, and in a place that letter is
/// the section's own. The mark in front keeps a section named in Latin letters
/// from turning an Arabic line around, and the other way round. A line whose
/// letters all read one way needs none.
func seatLayerPickerLineInOrder(_ line: String, rightToLeft: Bool) -> String {
    let turns = line.unicodeScalars.contains { letter in
        switch letter.value {
        case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFC: return true
        default: return false
        }
    }
    guard turns else { return line }
    return (rightToLeft ? "\u{200F}" : "\u{200E}") + line
}

/// The place the seat card names.
///
/// A fact the page did not send is left out. A table booked as one says its
/// guests and its name, a whole suite its guests.
func seatLayerPickerSeatPlace(
    _ seat: SelectedSeat,
    suite: SeatLayerPickerSuite? = nil,
    strings: SeatLayerPickerStrings,
    sectionCode: String?
) -> SeatLayerPickerSeatPlace {
    if let suite {
        let guests = seatLayerPickerSuiteGuests(suite, strings: strings)
        return SeatLayerPickerSeatPlace(section: suite.name, facts: guests.isEmpty ? [] : [guests])
    }
    let section = seat.sectionLabel?.trimmingCharacters(in: .whitespaces) ?? ""
    if seatLayerPickerIsWholeTable(seat) {
        let guests = seatLayerPickerTableGuests(seat).map { "\(strings.text(.guestsWord)) \($0)" }
        let table = seatLayerPickerTableTitle(seatLayerPickerTableName(seat), strings: strings)
        return SeatLayerPickerSeatPlace(section: section, facts: [guests, table].compactMap { $0 })
    }
    let row = seatLayerPickerRowLabel(
        seat.rowLabel,
        section: seat.sectionLabel,
        sectionCode: sectionCode
    )
    let number = seatLayerPickerFirstWord(seat.seatNumber, seat.buyerFacingLabel) ?? ""
    let seatWord = seatLayerPickerWordInASentence(seatLayerPickerSeatWord(seat, strings: strings))
    return SeatLayerPickerSeatPlace(
        section: section,
        facts: (row.isEmpty ? [] : [seatLayerPickerNameWithWord(
            seatLayerPickerRowWord(seat, strings: strings), row
        )])
            + ["\(seatWord) \(number)"]
    )
}

/// How many guests a suite is for: the page's own words, or the number of them.
func seatLayerPickerSuiteGuests(
    _ suite: SeatLayerPickerSuite,
    strings: SeatLayerPickerStrings
) -> String {
    if let words = suite.guestsText { return words }
    return suite.guests > 0 ? "\(strings.text(.guestsWord)) \(suite.guests)" : ""
}

/// `word` as a sentence writes it.
///
/// Some languages write the word for a place in capitals, for a heading. Beside
/// a number it takes the case of the words around it.
func seatLayerPickerWordInASentence(_ word: String) -> String {
    guard word.count > 1, word == word.uppercased(), word != word.lowercased() else { return word }
    return String(word.prefix(1)) + word.dropFirst().lowercased()
}

/// How far from the middle of a seat, or of a table that takes `table` of the
/// map, its card stands: `clear` from the chairs.
private func seatLayerPickerSeatGap(
    _ table: CGSize?,
    clear: CGFloat = CGFloat(SeatLayerPickerSizeTokens.confirmCardTopInset)
) -> CGSize {
    let least = CGFloat(SeatLayerPickerSizeTokens.confirmCardWideSeatGap)
    return CGSize(
        width: max(least, (table?.width ?? 0) / 2 + clear),
        height: max(least, (table?.height ?? 0) / 2 + clear)
    )
}

/// Where a card belongs on a map, so that it stands beside the seat at `seat`.
///
/// Over the seat, or under it where the map has no room above. A card too tall
/// for both stands level with the seat, on the side where the map has more
/// room, so it never covers the seat it asks about. On a map with room for none
/// of them it stands in the middle.
///
/// `table` is what a table takes of the map round `seat`: its card leaves the
/// chairs free as well, where the map has the room for that.
func seatLayerPickerCardBesideSeat(
    card: CGSize,
    map: CGSize,
    seat: CGPoint,
    table: CGSize? = nil
) -> CGPoint {
    let edge = CGFloat(SeatLayerPickerSizeTokens.confirmCardTopInset)
    var tries = [(gap: seatLayerPickerSeatGap(table), edge: edge)]
    if table != nil {
        // A table that fills the map: the card comes nearer to its chairs and to
        // the map's edge, and then only its middle is kept free.
        tries += [
            (gap: seatLayerPickerSeatGap(table, clear: edge / 3), edge: edge / 3),
            (gap: seatLayerPickerSeatGap(nil), edge: edge),
        ]
    }
    return tries.lazy.compactMap {
        seatLayerPickerCardPlace(card: card, map: map, seat: seat, gap: $0.gap, edge: $0.edge)
    }.first
        ?? seatLayerPickerCardInTheMiddle(card: card, map: map)
}

/// The place of a card that leaves `gap` round `seat` and `edge` at the map's own
/// edges free, or nil where the map has none.
private func seatLayerPickerCardPlace(
    card: CGSize,
    map: CGSize,
    seat: CGPoint,
    gap: CGSize,
    edge: CGFloat
) -> CGPoint? {
    let left = max(edge, min(seat.x - card.width / 2, map.width - edge - card.width))
    let above = seat.y - gap.height - card.height
    if above >= edge { return CGPoint(x: left, y: above) }
    let below = seat.y + gap.height
    if below + card.height <= map.height - edge { return CGPoint(x: left, y: below) }
    let side = seat.x <= map.width / 2
        ? seat.x + gap.width
        : seat.x - gap.width - card.width
    guard side >= edge, side + card.width <= map.width - edge else { return nil }
    let level = max(edge, min(seat.y - card.height / 2, map.height - edge - card.height))
    return CGPoint(x: side, y: level)
}

/// How tall that card may be: the larger of the two rooms, over the seat and
/// under it, so a long card scrolls its notes rather than cover the seat.
///
/// Where that room is less than a card can be read in, the card keeps its own
/// height, up to the map's, and stands beside the seat. At the side of a table
/// it has all of that height at once.
func seatLayerPickerCardRoomBesideSeat(
    map: CGSize,
    seat: CGPoint,
    table: CGSize? = nil
) -> Double {
    let gap = seatLayerPickerSeatGap(table)
    let edge = SeatLayerPickerSizeTokens.confirmCardTopInset
    let whole = max(0, Double(map.height) - edge * 2)
    if table != nil {
        let aside = Double(max(seat.x, map.width - seat.x) - gap.width) - edge
        if aside >= SeatLayerPickerSizeTokens.confirmCardWideMaxWidth { return whole }
    }
    let above = Double(seat.y - gap.height) - edge
    let below = Double(map.height - seat.y - gap.height) - edge
    let room = max(above, below)
    if room >= SeatLayerPickerSizeTokens.confirmCardWideMinHeight { return room }
    return table == nil ? whole : seatLayerPickerCardRoomBesideSeat(map: map, seat: seat)
}

/// The middle of a map, for a card whose seat has no reported point.
func seatLayerPickerCardInTheMiddle(card: CGSize, map: CGSize) -> CGPoint {
    CGPoint(
        x: max(0, (map.width - card.width) / 2),
        y: max(0, (map.height - card.height) / 2)
    )
}

/// The least a button of the card keeps free at each side of its words: closer
/// round them before two buttons give up their row.
let seatLayerPickerCardButtonPad: Double = 8

/// How the seat card lays out its row of buttons.
enum SeatLayerPickerGoRow: Equatable {
    /// Beside each other, the way to look this wide and the answer in the rest.
    case beside(lookWidth: Double)
    /// A row of its own for each, the answer at the foot.
    case stacked
}

/// The buttons in `available` points: the card's answer and the way to look,
/// each as wide as its words need.
///
/// The two share what is left over between them. No word is ever cut and none
/// is drawn smaller: where they do not fit beside each other they stack.
func seatLayerPickerGoRow(available: Double, answer: Double, look: Double) -> SeatLayerPickerGoRow {
    let spare = available - SeatLayerPickerSizeTokens.confirmActionGap - answer - look
    return spare < 0 ? .stacked : .beside(lookWidth: look + spare / 2)
}
