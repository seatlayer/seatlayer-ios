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
    sectionCode: String?,
    inCart: Bool = false
) -> SeatLayerPickerSeatPlace {
    if let suite {
        let guests = seatLayerPickerSuiteGuests(suite, strings: strings)
        return SeatLayerPickerSeatPlace(section: suite.name, facts: guests.isEmpty ? [] : [guests])
    }
    let section = seat.sectionLabel?.trimmingCharacters(in: .whitespaces) ?? ""
    if let table = seatLayerPickerTableIdentity(seat, strings: strings, inCart: inCart) {
        return SeatLayerPickerSeatPlace(
            section: section,
            facts: table.map { "\($0.word) \($0.value)" }
        )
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
        facts: (row.isEmpty ? [] : ["\(seatLayerPickerRowWord(seat, strings: strings)) \(row)"])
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

/// Where a card belongs on a map, so that it stands beside the seat at `seat`.
///
/// Over the seat, or under it where the map has no room above. A card too tall
/// for both stands level with the seat, on the side where the map has more
/// room, so it never covers the seat it asks about. On a map with room for none
/// of them it stands in the middle.
func seatLayerPickerCardBesideSeat(card: CGSize, map: CGSize, seat: CGPoint) -> CGPoint {
    let gap = CGFloat(SeatLayerPickerSizeTokens.confirmCardWideSeatGap)
    let edge = CGFloat(SeatLayerPickerSizeTokens.confirmCardTopInset)
    let left = max(edge, min(seat.x - card.width / 2, map.width - edge - card.width))
    let above = seat.y - gap - card.height
    if above >= edge { return CGPoint(x: left, y: above) }
    let below = seat.y + gap
    if below + card.height <= map.height - edge { return CGPoint(x: left, y: below) }
    // The card is measured with the gutter that keeps a phone's card off the
    // screen's edges. Beside a seat it is air, and part of the gap.
    let air = CGFloat(SeatLayerPickerSizeTokens.confirmCardGutter)
    let side = seat.x <= map.width / 2
        ? seat.x + gap - air
        : seat.x - gap + air - card.width
    guard side + air >= edge, side + card.width - air <= map.width - edge else {
        return seatLayerPickerCardInTheMiddle(card: card, map: map)
    }
    let level = max(edge, min(seat.y - card.height / 2, map.height - edge - card.height))
    return CGPoint(x: side, y: level)
}

/// How tall that card may be: the larger of the two rooms, over the seat and
/// under it, so a long card scrolls its notes rather than cover the seat.
///
/// Where that room is less than a card can be read in, the card keeps its own
/// height, up to the map's, and stands beside the seat.
func seatLayerPickerCardRoomBesideSeat(map: CGSize, seat: CGPoint) -> Double {
    let gap = SeatLayerPickerSizeTokens.confirmCardWideSeatGap
    let edge = SeatLayerPickerSizeTokens.confirmCardTopInset
    let above = Double(seat.y) - gap - edge
    let below = Double(map.height) - edge - Double(seat.y) - gap
    let room = max(above, below)
    return room >= SeatLayerPickerSizeTokens.confirmCardWideMinHeight
        ? room
        : max(0, Double(map.height) - edge * 2)
}

/// The middle of a map, for a card whose seat has no reported point.
func seatLayerPickerCardInTheMiddle(card: CGSize, map: CGSize) -> CGPoint {
    CGPoint(
        x: max(0, (map.width - card.width) / 2),
        y: max(0, (map.height - card.height) / 2)
    )
}

/// How the seat card lays out its one row of answers.
struct SeatLayerPickerAnswerRow: Equatable {
    /// The primary answer on top at full width, the others under it.
    let stacked: Bool
    /// Whether the middle button draws its words beside its glyph.
    let words: Bool
}

/// The answer row in `available` points.
///
/// The primary answer takes what the others leave. The middle button (`look`
/// wide with its words, nil for none) keeps its words while the primary answer
/// still draws at full size beside them. Then it is its glyph alone, and the
/// primary answer's word may shrink to 70%. Where even that does not fit, the
/// answers stack. `squares` is what the square buttons and their gaps take, and
/// `square` one more of them. Widths are at the size the card draws them.
func seatLayerPickerAnswerRow(
    available: Double,
    squares: Double,
    square: Double,
    look: Double?,
    primary: Double
) -> SeatLayerPickerAnswerRow {
    let word = primary.rounded(.up)
    let room = available - squares
    let least = word * seatLayerPickerPrimaryMinimumScale + seatLayerPickerPrimaryChrome
    guard let look else { return SeatLayerPickerAnswerRow(stacked: room < least, words: false) }
    if room - look - seatLayerPickerAnswerGap >= word + seatLayerPickerPrimaryChrome {
        return SeatLayerPickerAnswerRow(stacked: false, words: true)
    }
    if room - square - seatLayerPickerAnswerGap >= least {
        return SeatLayerPickerAnswerRow(stacked: false, words: false)
    }
    return SeatLayerPickerAnswerRow(stacked: true, words: room >= look)
}
