import Foundation

/// The cards of the cart: the seats of one row together, where the first of
/// them stood, and every other ticket on its own.
///
/// The seats of a row stand in the order of their numbers. Those that the host
/// holds and those that it does not stand on two cards.
func seatLayerPickerCartCards<Ticket>(
    _ tickets: [Ticket],
    held: (Ticket) -> Bool = { _ in false },
    words: (Ticket) -> SeatLayerPickerCartCardText
) -> [[Ticket]] {
    var cards: [[(ticket: Ticket, number: String)]] = []
    var rows: [[String]: Int] = [:]
    for ticket in tickets {
        let text = words(ticket)
        guard let row = text.row, let number = text.seatNumber else {
            cards.append([(ticket, "")])
            continue
        }
        let key = [text.name, row.text, held(ticket) ? "held" : ""]
        if let index = rows[key] {
            cards[index].append((ticket, number))
        } else {
            rows[key] = cards.count
            cards.append([(ticket, number)])
        }
    }
    return cards.map { card in
        card.enumerated().sorted { a, b in
            let order = seatLayerPickerSeatOrder(a.element.number, b.element.number)
            return order == .orderedSame ? a.offset < b.offset : order == .orderedAscending
        }.map(\.element.ticket)
    }
}

/// Seat 6 before seat 10, and 10 before 10A.
func seatLayerPickerSeatOrder(_ a: String, _ b: String) -> ComparisonResult {
    let left = seatLayerPickerNumbersAndWords(a)
    let right = seatLayerPickerNumbersAndWords(b)
    for (one, other) in zip(left, right) where one != other {
        if let first = Int(one), let second = Int(other) {
            if first != second { return first < second ? .orderedAscending : .orderedDescending }
        } else {
            return one < other ? .orderedAscending : .orderedDescending
        }
    }
    if left.count == right.count { return .orderedSame }
    return left.count < right.count ? .orderedAscending : .orderedDescending
}

/// "10A" as "10" and "A".
private func seatLayerPickerNumbersAndWords(_ text: String) -> [String] {
    var parts: [String] = []
    var wasDigit = false
    for letter in text {
        let isDigit = ("0"..."9").contains(letter)
        if !parts.isEmpty, isDigit == wasDigit {
            parts[parts.count - 1].append(letter)
        } else {
            parts.append(String(letter))
        }
        wasDigit = isDigit
    }
    return parts
}

/// The seats of a row that cost the same, together, in the order their first
/// seats stand in the row.
func seatLayerPickerCartSets<Ticket>(
    _ tickets: [Ticket],
    price: (Ticket) -> [String]
) -> [[Ticket]] {
    var sets: [[Ticket]] = []
    var places: [[String]: Int] = [:]
    for ticket in tickets {
        let key = price(ticket)
        if let index = places[key] {
            sets[index].append(ticket)
        } else {
            places[key] = sets.count
            sets.append([ticket])
        }
    }
    return sets
}

/// How chips of these widths stand in lines of `room`: the places of each
/// line's chips. A chip wider than the room has a line of its own.
func seatLayerPickerCartChipLines(
    _ widths: [Double],
    gap: Double,
    room: Double
) -> [Range<Int>] {
    var lines: [Range<Int>] = []
    var start = 0
    var used = 0.0
    for (index, width) in widths.enumerated() {
        if index > start, used + gap + width > room {
            lines.append(start..<index)
            start = index
            used = width
        } else {
            used += (index > start ? gap : 0) + width
        }
    }
    if start < widths.count { lines.append(start..<widths.count) }
    return lines
}

/// Where a chip stands: its line, counted from 0, and how far from the line's
/// start.
struct SeatLayerPickerCartChipPlace: Equatable {
    let line: Int
    let start: Double
}

/// The places of chips of `widths` that stand in `lines`, `gap` apart.
func seatLayerPickerCartChipPlaces(
    _ widths: [Double],
    gap: Double,
    lines: [Range<Int>]
) -> [SeatLayerPickerCartChipPlace] {
    lines.enumerated().flatMap { line, chips -> [SeatLayerPickerCartChipPlace] in
        var start = 0.0
        return chips.map { chip in
            defer { start += widths[chip] + gap }
            return SeatLayerPickerCartChipPlace(line: line, start: start)
        }
    }
}
