import Combine
import Foundation

/// The waiting line of an event that lets buyers hold only in their turn.
///
/// The page runs the line and sends what to say about it, in `snapshot.line`
/// and in `picker.line`; the picker draws the words as they are. Everything
/// here is plain values and rules, so it is tested without a screen.

/// The capability under which the page sends its waiting line.
let seatLayerWaitingLineCapability = "waiting-line-v1"

/// The page's report that the line says something else now.
let seatLayerLineEvent = "picker.line"

/// The command a buyer joins the line with.
let seatLayerJoinLineCommand = "picker.joinLine"

/// What the checkout button says while the waiting line speaks through it.
public struct SeatLayerPickerLineButton: Sendable, Equatable {
    /// The words, ready to print, in the page's language.
    public let words: String
    /// How far the buyer has come, 0 to 100, or nil where the page does not say.
    public let fill: Double?
    /// Whether a press joins the line. Otherwise the button cannot be pressed.
    public let joins: Bool

    public init(words: String, fill: Double? = nil, joins: Bool = false) {
        self.words = words
        self.fill = fill
        self.joins = joins
    }
}

/// The box above the cart: what the buyer is waiting for.
public struct SeatLayerPickerLineNote: Sendable, Equatable {
    public let heading: String
    public let sentence: String

    public init(heading: String, sentence: String) {
        self.heading = heading
        self.sentence = sentence
    }
}

/// The buyer's turn, and when it ends.
public struct SeatLayerPickerLineTurn: Sendable, Equatable {
    /// The words before the clock.
    public let words: String
    /// Epoch milliseconds, on this device's clock.
    public let endsAt: Double

    public init(words: String, endsAt: Double) {
        self.words = words
        self.endsAt = endsAt
    }
}

/// What the waiting line says now. A part the page leaves out is nil.
public struct SeatLayerPickerLine: Sendable, Equatable {
    /// In the place of the checkout button's own words. Nil: the button is
    /// the buyer's.
    public let button: SeatLayerPickerLineButton?
    public let note: SeatLayerPickerLineNote?
    public let turn: SeatLayerPickerLineTurn?

    public init(
        button: SeatLayerPickerLineButton? = nil,
        note: SeatLayerPickerLineNote? = nil,
        turn: SeatLayerPickerLineTurn? = nil
    ) {
        self.button = button
        self.note = note
        self.turn = turn
    }
}

/// `value` as a line of text to print, or nil when there is nothing to read
/// in it. The text itself is kept as the page wrote it.
func seatLayerPickerPrintable(_ value: JSONValue?) -> String? {
    guard let text = value?.stringValue,
          !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    return text
}

/// The line as a snapshot or a `picker.line` event carries it. Each part
/// stands on its own: one that cannot be read is left out, never the others.
func decodeSeatLayerPickerLine(_ value: JSONValue?) -> SeatLayerPickerLine? {
    guard let item = value?.objectValue else { return nil }
    return SeatLayerPickerLine(
        button: decodeLineButton(item["button"]),
        note: decodeLineNote(item["note"]),
        turn: decodeLineTurn(item["turn"])
    )
}

private func decodeLineButton(_ value: JSONValue?) -> SeatLayerPickerLineButton? {
    guard let words = seatLayerPickerPrintable(value?["words"]) else { return nil }
    let fill: Double? = value?["fill"]?.doubleValue.flatMap { $0.isFinite ? min(100, max(0, $0)) : nil }
    return SeatLayerPickerLineButton(
        words: words,
        fill: fill,
        joins: value?["joins"]?.boolValue ?? false
    )
}

private func decodeLineNote(_ value: JSONValue?) -> SeatLayerPickerLineNote? {
    let heading = seatLayerPickerPrintable(value?["heading"])
    let sentence = seatLayerPickerPrintable(value?["sentence"])
    guard heading != nil || sentence != nil else { return nil }
    return SeatLayerPickerLineNote(heading: heading ?? "", sentence: sentence ?? "")
}

private func decodeLineTurn(_ value: JSONValue?) -> SeatLayerPickerLineTurn? {
    guard let words = seatLayerPickerPrintable(value?["words"]),
          let endsAt = value?["endsAt"]?.doubleValue,
          endsAt.isFinite, endsAt > 0 else { return nil }
    return SeatLayerPickerLineTurn(words: words, endsAt: endsAt)
}

// MARK: - What the rest of the picker is laid out by

/// The parts of the line the chrome around it depends on.
///
/// The words change every second of a countdown; this changes only when a part
/// appears or goes, or when the button's words need another amount of room.
/// The controller publishes it, so a second of the countdown redraws the three
/// small views that read the line itself and nothing else.
struct SeatLayerPickerLineShape: Sendable, Equatable {
    /// The button's words as its row measures them, or nil without a button.
    var buttonRuler: String?
    var joins = false
    var hasNote = false
    var hasTurn = false

    init() {}

    init(_ line: SeatLayerPickerLine?) {
        buttonRuler = line?.button.map { seatLayerPickerLineRuler($0.words) }
        joins = line?.button?.joins ?? false
        hasNote = line?.note != nil
        hasTurn = line?.turn != nil
    }

    var hasButton: Bool { buttonRuler != nil }

    /// Whether the line speaks for the event. While it does, nothing else on
    /// the picker says that sales are closed: the sale has not opened yet, and
    /// the button or the note says when it does.
    var speaks: Bool { hasButton || hasNote }
}

/// The words with every digit as "0", the widest one: a countdown is measured
/// once, and the button keeps its width while the seconds run.
func seatLayerPickerLineRuler(_ words: String) -> String {
    String(words.map { $0.isASCII && $0.isNumber ? "0" : $0 })
}

/// The one pill of the header.
enum SeatLayerPickerHeaderPill: Equatable {
    case nothing
    case salesClosed
    /// The hold's clock, to these epoch milliseconds.
    case hold(expiresAt: Double)
    /// The buyer's turn, read from the line itself.
    case turn
}

/// Which pill the header wears: never two. A hold's own clock comes before the
/// turn's, and a turn before the word that sales are closed, which an older
/// snapshot can still say at the moment the sale opens.
func seatLayerPickerHeaderPill(
    _ snapshot: SeatLayerPickerSnapshot?,
    line: SeatLayerPickerLineShape,
    showsClock: Bool
) -> SeatLayerPickerHeaderPill {
    guard let snapshot else { return .nothing }
    let held = snapshot.hold.active
    if snapshot.event.salesClosed, !line.speaks, held || !line.hasTurn { return .salesClosed }
    guard showsClock else { return .nothing }
    if held {
        guard let expiresAt = snapshot.hold.expiresAt else { return .nothing }
        return .hold(expiresAt: expiresAt)
    }
    return line.hasTurn ? .turn : .nothing
}

// MARK: - The line itself

/// What the waiting line says now, for the views that draw it.
///
/// Its own small observable, so a countdown redraws the button, the note and
/// the pill and nothing around them. Observe `controller.waitingLine` to draw
/// the line yourself; the controller does not publish its changes.
@MainActor
public final class SeatLayerPickerWaitingLine: ObservableObject {
    /// Nil on an event without a line.
    @Published public private(set) var line: SeatLayerPickerLine?

    nonisolated init() {}

    /// The page said `next`: the last thing heard is what stands.
    func hear(_ next: SeatLayerPickerLine?) {
        guard next != line else { return }
        line = next
    }
}

@MainActor
extension SeatLayerPickerController {
    /// What the waiting line says now, or nil on an event without one. It can
    /// change every second; observe `waitingLine` to follow it.
    public var line: SeatLayerPickerLine? { waitingLine.line }

    /// Whether the open page runs a waiting line a buyer can join.
    public var supportsWaitingLine: Bool {
        supports(capability: seatLayerWaitingLineCapability, command: seatLayerJoinLineCommand)
    }

    /// Whether the picker says that sales are closed. While the line speaks it
    /// does not: the sale has not opened yet.
    var saysSalesClosed: Bool {
        snapshot?.event.salesClosed == true && !lineShape.speaks
    }

    /// Joins the waiting line, and answers whether the buyer is in it.
    ///
    /// Sent once a press: a second call while the first waits for its answer
    /// does nothing and returns false. Call it when `line?.button?.joins` is
    /// true.
    @discardableResult
    public func joinLine() async throws -> Bool {
        guard !joiningLine else { return false }
        joiningLine = true
        defer { joiningLine = false }
        let answer = try await enqueue { _ in try await self.send(seatLayerJoinLineCommand) }
        return answer["joined"]?.boolValue ?? false
    }

    /// A `picker.line` from the mounted runtime, on one that names
    /// `waiting-line-v1`. One without a line to read changes nothing.
    func accept(line payload: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner),
              supports(capability: seatLayerWaitingLineCapability),
              let line = payload?["line"],
              line.isNull || line.objectValue != nil else { return }
        hear(line: decodeSeatLayerPickerLine(line))
    }

    /// The line as the newest snapshot carries it. A page without the
    /// capability has none.
    func acceptLine(of snapshot: SeatLayerPickerSnapshot) {
        hear(line: supports(capability: seatLayerWaitingLineCapability) ? snapshot.line : nil)
    }

    func hear(line: SeatLayerPickerLine?) {
        waitingLine.hear(line)
        let shape = SeatLayerPickerLineShape(line)
        if shape != lineShape { lineShape = shape }
    }
}
