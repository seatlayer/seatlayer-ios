import Combine
import Foundation

/// What the page asks the picker to say for a moment, and the order's limit
/// said when a tap runs into it. Both end up in the picker's one toast.

/// The page's message to show for a moment.
let seatLayerNoticeEvent = "picker.notice"

/// A message from the page to show for a moment ("It’s your turn"), in the
/// page's language.
public struct SeatLayerPickerNotice: Sendable, Equatable {
    public let message: String
    /// Neutral, success or warning.
    public let tone: SeatLayerPickerToastTone

    public init(message: String, tone: SeatLayerPickerToastTone = .neutral) {
        self.message = message
        self.tone = tone
    }
}

/// The notice a `picker.notice` payload carries, or nil when it says nothing.
/// A tone the picker does not know is a plain fact.
func decodeSeatLayerPickerNotice(_ payload: JSONValue?) -> SeatLayerPickerNotice? {
    guard let message = seatLayerPickerPrintable(payload?["message"]) else { return nil }
    let tone: SeatLayerPickerToastTone
    switch payload?["tone"]?.stringValue {
    case "success": tone = .success
    case "warning": tone = .warning
    default: tone = .neutral
    }
    return SeatLayerPickerNotice(message: message, tone: tone)
}

/// The most tickets one order may have, from a `selection.limit` payload.
func decodeSeatLayerSelectionLimit(_ payload: JSONValue?) -> Int? {
    guard let limit = payload?["maxSelection"]?.doubleValue,
          let whole = Int(exactly: limit), whole > 0 else { return nil }
    return whole
}

/// The sentence that names the order's limit.
func seatLayerPickerLimitWords(_ limit: Int, strings: SeatLayerPickerStrings) -> String {
    limit == 1
        ? strings.text(.maxOneTicketForOrder)
        : strings.text(.maxTicketsForOrder, replacing: ["count": String(limit)])
}

@MainActor
extension SeatLayerPickerController {
    /// Messages the page asks to show for a moment. The ready-made picker shows
    /// each as a toast.
    public var notices: AnyPublisher<SeatLayerPickerNotice, Never> {
        noticeSubject.eraseToAnyPublisher()
    }

    /// The buyer tapped past the order's limit: the most tickets it may have.
    /// Nothing was selected. The ready-made picker names the limit in a toast.
    public var selectionLimits: AnyPublisher<Int, Never> {
        selectionLimitSubject.eraseToAnyPublisher()
    }

    /// A `picker.notice` from the mounted runtime. Good news is felt as well:
    /// the phone may be lying on a table when the buyer's turn comes.
    func accept(notice payload: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner),
              let notice = decodeSeatLayerPickerNotice(payload) else { return }
        if notice.tone == .success { play([.holdCreated]) }
        noticeSubject.send(notice)
    }

    /// A `selection.limit` from the mounted runtime. Without a number there is
    /// nothing true to say.
    func accept(selectionLimit payload: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner),
              let limit = decodeSeatLayerSelectionLimit(payload) else { return }
        selectionLimitSubject.send(limit)
    }
}
