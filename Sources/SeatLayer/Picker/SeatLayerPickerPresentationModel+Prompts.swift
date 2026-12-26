import Combine
import Foundation

// The card of a standing area: what its answer sends, and the ways out of it.

@MainActor
extension SeatLayerPickerPresentationModel {
    /// Holds `quantity` places of `area`, and closes its card once the page has
    /// taken them. While that is on its way the card stays, and takes no other
    /// press.
    func takePlaces(in area: GAArea, quantity: Int, tierId: String?) async throws {
        guard !answeringPrompt else { return }
        answeringPrompt = true
        defer { answeringPrompt = false }
        if let tierId {
            _ = try await controller.holdGeneralAdmission(
                areaId: area.id,
                quantity: quantity,
                tierId: .some(tierId),
                ttlMs: options.normalizedHoldTtlMs
            )
        } else {
            _ = try await controller.holdGeneralAdmission(
                areaId: area.id,
                quantity: quantity,
                ttlMs: options.normalizedHoldTtlMs
            )
        }
        controller.dismissGeneralAdmissionCandidate()
    }

    /// Puts the prompt that is up away without an answer: a standing area is
    /// left, and a table is given back. Says whether it has gone.
    @discardableResult
    func leavePrompt() async -> Bool {
        guard !answeringPrompt else { return false }
        switch activePrompt {
        case .generalAdmission:
            controller.dismissGeneralAdmissionCandidate()
            return true
        case .table:
            return await giveBackTable()
        case nil:
            return false
        }
    }
}

extension SeatLayerPickerPrompt {
    /// Two prompts with the same id are one question.
    var id: String {
        switch self {
        case .generalAdmission(let area): return "area:\(area.id)"
        case .table(let table): return "table:\(table.label)"
        }
    }
}
