import Foundation

/// Your own words for the seat card about `seat`: one line or two, or nil for
/// none. The first is the one read at a glance.
public typealias SeatLayerSeatCardText = @Sendable (
    _ seat: SelectedSeat,
    _ question: SeatLayerPickerCardQuestion
) throws -> [String]?

/// What the seat card shows, and your own words on it.
///
/// Everything the card knows is on by default.
public struct SeatLayerSeatCardOptions: Sendable, Equatable {
    /// Whether the card says what the seat costs.
    public var showPrice: Bool
    /// Whether the card names the seat's category, with its colour.
    public var showCategory: Bool
    /// Whether the card opens with the view from the seat.
    public var showView: Bool
    /// Whether the buyer can take the free seats beside this one with it.
    public var showSeatsTogether: Bool
    /// Whether the card names the way in to the seat.
    public var showEntrance: Bool
    /// Your own words, in a box of their own.
    ///
    /// Two lines are drawn, each of at most 160 letters. The card goes without
    /// them where this throws.
    public var text: SeatLayerSeatCardText? {
        didSet { textIdentity = text == nil ? nil : UUID() }
    }

    /// Stands for `text` when two options are compared: closures can not be.
    private var textIdentity: UUID?

    public init(
        showPrice: Bool = true,
        showCategory: Bool = true,
        showView: Bool = true,
        showSeatsTogether: Bool = true,
        showEntrance: Bool = true,
        text: SeatLayerSeatCardText? = nil
    ) {
        self.showPrice = showPrice
        self.showCategory = showCategory
        self.showView = showView
        self.showSeatsTogether = showSeatsTogether
        self.showEntrance = showEntrance
        self.text = text
        textIdentity = text == nil ? nil : UUID()
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.textIdentity == rhs.textIdentity
            && lhs.showPrice == rhs.showPrice
            && lhs.showCategory == rhs.showCategory
            && lhs.showView == rhs.showView
            && lhs.showSeatsTogether == rhs.showSeatsTogether
            && lhs.showEntrance == rhs.showEntrance
    }

    /// The app's words on the card about `seat`, cut to what the card has room
    /// for. A function that throws is a card without them.
    func words(for seat: SelectedSeat, question: SeatLayerPickerCardQuestion) -> [String] {
        guard let text else { return [] }
        do {
            return seatLayerPickerOwnWords(try text(seat, question))
        } catch {
            #if DEBUG
            print("[SeatLayer] `seatCard.text` failed; the seat card goes without it. \(error)")
            #endif
            return []
        }
    }
}

/// How many lines of an app's own words the card draws, and how many letters
/// of each.
private let ownLines = 2
private let ownLetters = 160

/// An app's own words for the card: two lines at most, cut where they are
/// longer than the card has room for.
func seatLayerPickerOwnWords(_ said: [String]?) -> [String] {
    (said ?? [])
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .prefix(ownLines)
        .map { line in
            guard line.count > ownLetters else { return line }
            var kept = String(line.prefix(ownLetters - 1))
            while kept.last?.isWhitespace == true { kept.removeLast() }
            return kept + "…"
        }
}
