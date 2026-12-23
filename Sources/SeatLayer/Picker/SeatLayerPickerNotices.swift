import Combine
import Foundation

/// What the page asks the picker to say for a moment, in its one toast.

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

@MainActor
extension SeatLayerPickerController {
    /// Messages the page asks to show for a moment. The ready-made picker shows
    /// each as a toast.
    public var notices: AnyPublisher<SeatLayerPickerNotice, Never> {
        noticeSubject.eraseToAnyPublisher()
    }

    /// A `picker.notice` from the mounted runtime. Good news is felt as well:
    /// the phone may be lying on a table when the buyer's turn comes.
    func accept(notice payload: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner),
              let notice = decodeSeatLayerPickerNotice(payload) else { return }
        if notice.tone == .success { play([.holdCreated]) }
        noticeSubject.send(notice)
    }
}
