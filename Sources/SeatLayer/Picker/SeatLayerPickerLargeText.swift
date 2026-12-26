import Foundation

// How the picker's words keep whole where the text is large or the room is
// short. A caller measures the words as it draws them and passes the ruler in.

/// The facts of a place on as many lines as they need.
///
/// A place too long for one line breaks between two facts and never inside
/// one: "Seat" at the end of a line and its number on the next read as two
/// things. Where a single fact is longer than a line, it breaks as it can.
func seatLayerPickerUnbrokenPlace(_ facts: [String], fits: (String) -> Bool) -> String {
    let place = facts.joined(separator: seatLayerPickerFactSeparator)
    guard !fits(place), facts.allSatisfy(fits) else { return place }
    return facts
        .map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }
        .joined(separator: seatLayerPickerFactSeparator)
}

/// Whether two answers stand one over the other: where the widest word of
/// either does not fit its half of `width`. Two words may stand on two lines,
/// but a word broken in the middle cannot be read.
func seatLayerPickerAnswersStack(
    _ labels: [String],
    width: Double,
    gap: Double,
    padding: Double,
    measure: (String) -> Double
) -> Bool {
    let half = (width - gap) / 2 - padding * 2
    return labels
        .flatMap { $0.split(whereSeparator: { $0 == " " || $0 == "\n" }) }
        .contains { measure(String($0)) > half }
}

/// The caption over the 3D scene: the seat, and that this is the view from it.
/// Short of room it leaves those last words out, never the seat.
func seatLayerPickerVenueCaption(
    _ facts: [String],
    view: String,
    fits: (String) -> Bool
) -> String {
    let whole = (facts + [view]).joined(separator: seatLayerPickerFactSeparator)
    return facts.isEmpty || fits(whole) ? whole : seatLayerPickerUnbrokenPlace(facts, fits: fits)
}

/// How wide the one button with a word is drawn in a row of round ones, or nil
/// for its own width. It gives up some of its width before the row scrolls.
///
/// - Parameters:
///   - whole: its own width.
///   - room: the row's width.
///   - others: what the other buttons and the gaps take of it.
func seatLayerPickerWordButtonWidth(whole: Double, room: Double, others: Double) -> Double? {
    let left = room - others
    guard whole > left else { return nil }
    let width = min(whole, max(seatLayerPickerWordButtonLeastWidth, left))
    return width < whole ? width : nil
}

/// How many lines its words take in `room`, on one line `text` wide: a second
/// one where they would have to be drawn too small.
func seatLayerPickerWordButtonLines(text: Double, room: Double) -> Int {
    text * seatLayerPickerWordButtonLeastScale > room ? 2 : 1
}

/// The smallest the words of such a button are drawn.
let seatLayerPickerWordButtonLeastScale: Double = 0.7

/// Under this width a shrunk word is too small to read, and the row scrolls.
let seatLayerPickerWordButtonLeastWidth: Double = 112

/// Whether more of a card's list follows under the part that is drawn.
///
/// - Parameters:
///   - height: the list's own height, nil before it has been laid out.
///   - end: where its last row ends now, from the top of the drawn part.
///   - shown: how much of it is drawn.
func seatLayerPickerCardHasMore(height: Double?, end: Double?, shown: Double) -> Bool {
    guard let height, height > shown + 0.5 else { return false }
    // Half a point is a rounding of the layout, not a hidden row.
    return (end ?? height) > shown + 0.5
}

/// How far up the foot of a card's list the fade reaches: 18 points, and never
/// so much of a very short list that its last row cannot be read.
func seatLayerPickerCardFadeHeight(shown: Double) -> Double {
    min(18, max(0, shown) * 0.3)
}
