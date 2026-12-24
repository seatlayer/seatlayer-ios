import Combine
import Foundation

// The suite sold on request that the buyer has pressed.
//
// It is no selection: the page keeps it lit, counts it nowhere, and takes the
// light off when its seats are given back.

@MainActor
extension SeatLayerPickerController {
    // MARK: - Suites on request

    /// Asks the organizer for `suiteRequest` with what the buyer typed.
    ///
    /// The page checks the answers: a name and an email address are needed. It
    /// says what is wrong in the returned `SeatLayerSuiteRequestAnswer`, in the
    /// buyer's language. Sending does not take the card down;
    /// `dismissSuiteRequest()` does. Throws when the page gives no answer.
    @discardableResult
    public func sendSuiteRequest(
        name: String,
        email: String,
        phone: String = "",
        message: String = ""
    ) async throws -> SeatLayerSuiteRequestAnswer {
        guard let asked = suiteRequest else {
            throw badPayload("SeatLayer has no suite to ask for.")
        }
        let payload: JSONValue = [
            "suiteId": .string(asked.id),
            "name": .string(name),
            "email": .string(email),
            "phone": .string(phone),
            "message": .string(message),
        ]
        return try await enqueue { _ in
            decodeSeatLayerSuiteRequestAnswer(
                try await self.send(seatLayerRequestSuiteCommand, payload)
            )
        }
    }

    /// Takes the card of `suiteRequest` down and the light off its seats.
    public func dismissSuiteRequest() async throws {
        guard let asked = takeSuiteRequest() else { return }
        try await giveBack(asked)
    }

    /// The same, for a press that waits for nothing: the suite is gone at once,
    /// and what the page answers is not shown.
    func leaveSuiteRequest() {
        guard let asked = takeSuiteRequest() else { return }
        Task { @MainActor in try? await self.giveBack(asked) }
    }

    private func takeSuiteRequest() -> SeatLayerPickerSuiteRequest? {
        guard let asked = suiteRequest else { return nil }
        closeSuiteRequest()
        if isReady { suitesBeingLeft.insert(asked.id) }
        return asked
    }

    private func giveBack(_ asked: SeatLayerPickerSuiteRequest) async throws {
        guard isReady else { return }
        try await enqueue { generation in
            let answer: JSONValue
            do {
                defer { self.suitesBeingLeft.remove(asked.id) }
                answer = try await self.send("picker.deselectObjects", [
                    "objects": .array([.string(asked.seatId)]),
                ])
            }
            _ = try await self.applyMutationResult(answer, generation: generation)
        }
    }

    // MARK: - The page

    func accept(suiteAsk payload: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        // A press beside the card that lands on the suite's own seats takes the
        // card down here and is reported by the page as one more press on it.
        guard isReady, takesSuiteAsks,
              let asked = decodeSeatLayerPickerSuiteRequest(payload),
              !suitesBeingLeft.contains(asked.id) else { return }
        // The latest press counts: a standing area is asked about no longer.
        if generalAdmissionCandidate != nil { generalAdmissionCandidate = nil }
        if asked.id != suiteRequest?.id { closeSuiteRequest() }
        suiteRequest = asked
    }

    /// A place that joined the selection and is not one of the suite's own
    /// seats: the suite makes room for its card.
    func makeRoomInSuiteRequest(for candidate: SeatLayerPickerSnapshot) {
        guard let asked = suiteRequest else { return }
        var known = Set(asked.seatIds)
        known.insert(asked.seatId)
        known.formUnion((snapshot?.selection ?? []).map(\.id))
        if candidate.selection.contains(where: { !known.contains($0.id) }) {
            leaveSuiteRequest()
        }
    }

    /// No suite, and nothing typed for the last one.
    func closeSuiteRequest() {
        if suiteFormOpen { suiteFormOpen = false }
        guard suiteRequest != nil else { return }
        suiteRequest = nil
        suiteForm = SeatLayerPickerSuiteForm()
    }

    /// The page is gone, and with it the suite it had lit.
    func forgetSuites() {
        closeSuiteRequest()
        suitesBeingLeft.removeAll()
    }
}

/// The suite whose card stands over the map, or nil: a panorama has no room for
/// the card, and a map that is only looked at asks for nothing.
@MainActor
func seatLayerPickerAskedSuite(
    _ controller: SeatLayerPickerController,
    options: SeatLayerPickerOptions
) -> SeatLayerPickerSuiteRequest? {
    guard !options.readOnly, controller.seatView?.hasContent != true else { return nil }
    return controller.suiteRequest
}

/// What the buyer types into the form that asks for a suite.
///
/// The controller holds it for as long as the suite is up, so going back to
/// the card and to the form again keeps it, and an answer that arrives in
/// between is not lost. Another suite starts with a new one.
@MainActor
final class SeatLayerPickerSuiteForm: ObservableObject {
    @Published var name = ""
    @Published var email = ""
    @Published var phone = ""
    @Published var message = ""
    /// Whether the last press on the button waits for its answer.
    @Published private(set) var sending = false
    /// What came of the last try, up to the next one's answer.
    @Published private(set) var answer: SeatLayerSuiteRequestAnswer?

    nonisolated init() {}

    var sent: Bool { answer?.sent == true }

    /// Sends what was typed, once at a time.
    func send(
        through controller: SeatLayerPickerController,
        strings: SeatLayerPickerStrings
    ) async {
        guard !sending, !sent else { return }
        sending = true
        let heard: SeatLayerSuiteRequestAnswer
        do {
            heard = try await controller.sendSuiteRequest(
                name: trimmed(name),
                email: trimmed(email),
                phone: trimmed(phone),
                message: trimmed(message)
            )
        } catch {
            heard = SeatLayerSuiteRequestAnswer(
                sent: false,
                messageText: refusal(error, strings: strings)
            )
        }
        // An answer for a suite that has gone meanwhile is nobody's.
        if controller.suiteForm === self {
            answer = heard
            if heard.sent { controller.play([.seatConfirmed]) }
        }
        sending = false
    }

    /// The buyer is mending the name, or the email address.
    func mend(name: Bool = false, email: Bool = false) {
        guard let had = answer,
              (name && had.nameText != nil) || (email && had.emailText != nil) else { return }
        answer = SeatLayerSuiteRequestAnswer(
            sent: had.sent,
            nameText: name ? nil : had.nameText,
            emailText: email ? nil : had.emailText,
            messageText: had.messageText
        )
    }

    private func refusal(_ error: Error, strings: SeatLayerPickerStrings) -> String {
        guard let error = error as? SeatLayerError else { return strings.text(.checkConnection) }
        return seatLayerPickerErrorWords(error, failure: nil, strings: strings).message
    }

    private func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
