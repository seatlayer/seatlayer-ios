import Foundation

// Standing tickets of one area that are the same ticket: one kind, one price.
// Nothing tells one from another, so the buyer sees them as one line with their
// number, and they leave the cart together.

/// What `line` has in common with the tickets that are the same as it. Nil for
/// every ticket that has a place of its own.
func seatLayerPickerStandingKey(_ line: SeatLayerPickerCartLine) -> String? {
    guard line.objectType == "ga" else { return nil }
    let area = seatLayerPickerStandingArea(ofPlace: line.label)
        ?? seatLayerPickerFirstWord(line.objectId, line.displayLabel)
        ?? line.label
    return [
        area,
        line.categoryKey,
        line.tierId ?? "",
        String(line.unitPrice),
        line.currency,
        line.held.map { $0 ? "held" : "free" } ?? "",
    ].joined(separator: "\u{1f}")
}

/// The id of the area in the label of one of its places: the page numbers them
/// behind it, `__sl_ga__lawn__3`. Nil for every other label.
private func seatLayerPickerStandingArea(ofPlace label: String) -> String? {
    let lead = "__sl_ga__"
    guard label.hasPrefix(lead) else { return nil }
    let place = label.dropFirst(lead.count)
    guard let gap = place.range(of: "__", options: .backwards),
          gap.lowerBound > place.startIndex,
          !place[gap.upperBound...].contains("_") else { return nil }
    return String(place[..<gap.lowerBound])
}

/// `lines` with the first of the same standing tickets standing for all of
/// them, and for their number.
func seatLayerPickerStandingTogether(
    _ lines: [SeatLayerPickerCartLine]
) -> [SeatLayerPickerCartLine] {
    var places: [String: Int] = [:]
    var together: [SeatLayerPickerCartLine] = []
    for line in lines {
        guard let key = seatLayerPickerStandingKey(line) else {
            together.append(line)
            continue
        }
        if let first = places[key] {
            together[first].quantity += line.quantity
        } else {
            places[key] = together.count
            together.append(line)
        }
    }
    return together
}

/// Every one of `lines` that is the same standing ticket as `line`, with `line`
/// among them. `line` alone for a ticket that has a place of its own.
func seatLayerPickerStandingLike(
    _ line: SeatLayerPickerCartLine,
    in lines: [SeatLayerPickerCartLine]
) -> [SeatLayerPickerCartLine] {
    guard let key = seatLayerPickerStandingKey(line) else { return [line] }
    return lines.filter { seatLayerPickerStandingKey($0) == key }
}
