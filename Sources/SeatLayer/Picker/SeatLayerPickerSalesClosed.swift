import Foundation

/// Whether sales have closed while the buyer looks on. An event that opens with
/// its sales closed says so in its header, and has not just closed.
func seatLayerPickerSalesJustClosed(before: Bool?, now: Bool?) -> Bool {
    before == false && now == true
}

/// What the picker says about an event whose tickets can not be bought now: one
/// reason, in the same words in every place.
struct SeatLayerPickerSalesClosedWords: Sendable, Equatable {
    /// The cart's own line, and the statement's bold one.
    let title: String
    /// The line under it; empty when there is nothing to add.
    let sentence: String
    /// The header's short words.
    let pill: String
    /// The checkout button's words, while it can not be pressed.
    let button: String
    /// Said once, when the sale closes while the picker is open.
    let toast: String
    /// Said about a press that is given back. The sale may have closed long before it.
    let press: String

    /// Reads the reason from the event.
    ///
    /// - Parameters:
    ///   - state: `salesState` of the event. Nil, and a word this SDK does not
    ///     know, say only that sales are closed.
    ///   - venueSelling: whether the box office sells on.
    ///   - held: the number of tickets the buyer holds.
    init(
        state: String?,
        venueSelling: Bool = false,
        held: Int = 0,
        strings: SeatLayerPickerStrings
    ) {
        switch state {
        case "setup", "testable":
            title = strings.text(.salesNotOpenPill)
            sentence = strings.text(.salesNotOpenCopy)
            pill = title
            button = title
            toast = sentence
            press = sentence
        case "paused", "live":
            title = strings.text(.salesCloseTitle)
            sentence = held > 0
                ? strings.text(SeatLayerPickerPluralKeys.salesCloseHeld, count: held)
                : venueSelling ? strings.text(.salesCloseVenue) : ""
            pill = strings.text(.salesClosedPill)
            button = strings.text(.salesClosedCta)
            toast = strings.text(.salesCloseSwitch)
            press = strings.text(.salesCloseTap)
        case seatLayerPickerEventEnded:
            title = strings.text(.eventEndedTitle)
            // The event's own date stands under the title and says when.
            sentence = ""
            pill = title
            button = strings.text(.salesClosedCta)
            toast = strings.text(.eventEndedToast)
            press = toast
        default:
            title = strings.text(.salesClosed)
            sentence = strings.text(.salesClosedCopy)
            pill = strings.text(.salesClosedPill)
            button = strings.text(.salesClosedCta)
            toast = strings.text(.salesClosedToast)
            press = toast
        }
    }

    /// The words for the event of a snapshot. `tickets` counts only while the
    /// buyer holds them.
    init(
        _ snapshot: SeatLayerPickerSnapshot?,
        tickets: Int = 0,
        strings: SeatLayerPickerStrings
    ) {
        self.init(
            state: snapshot?.event.salesState,
            venueSelling: snapshot?.event.venueSelling ?? false,
            held: snapshot?.hold.active == true ? tickets : 0,
            strings: strings
        )
    }
}

/// The `salesState` of an event that is over.
let seatLayerPickerEventEnded = "ended"

/// Whether there is nothing left to buy or to pay for: the cart row says so and
/// offers no button. Seats held before online sales closed can still be paid
/// for; after the event they can not. An event whose waiting line speaks has
/// not opened yet.
func seatLayerPickerClosedForThisBuyer(
    _ snapshot: SeatLayerPickerSnapshot?,
    lineSpeaks: Bool = false
) -> Bool {
    guard let snapshot, snapshot.event.salesClosed, !lineSpeaks else { return false }
    return !snapshot.hold.active || snapshot.event.salesState == seatLayerPickerEventEnded
}
