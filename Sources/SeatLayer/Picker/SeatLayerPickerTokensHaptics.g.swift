// GENERATED — do not edit.
//
// Source: Design/tokens.json
// Regenerate: node Scripts/generate-picker-tokens.mjs
//
// Which platform haptic each cue fires.
import Foundation

/// Which platform haptic each buyer-facing cue fires.
enum SeatLayerPickerHapticNameTokens {
    /// `selection`
    static let selectionAdded = "selection"
    /// `selection`
    static let sectionFocused = "selection"
    /// `light`
    static let ticketRemoved = "light"
    /// `warning`
    static let holdEnding = "warning"
    /// `medium`
    static let holdCreated = "medium"
    /// `heavy`
    static let holdExpired = "heavy"
    /// `light`
    static let cardArrived = "light"
    /// `medium`
    static let seatConfirmed = "medium"
    /// `selection`
    static let cardCancelled = "selection"

    /// Every cue, keyed by its token name.
    static let all: [String: String] = [
        "selectionAdded": selectionAdded,
        "sectionFocused": sectionFocused,
        "ticketRemoved": ticketRemoved,
        "holdEnding": holdEnding,
        "holdCreated": holdCreated,
        "holdExpired": holdExpired,
        "cardArrived": cardArrived,
        "seatConfirmed": seatConfirmed,
        "cardCancelled": cardCancelled,
    ]

    /// The first snapshot of a session never fires a cue.
    static let firstSnapshotPolicy = "The first snapshot of a session never fires a cue: a resumed focus or hold is not something the buyer just did."
}
