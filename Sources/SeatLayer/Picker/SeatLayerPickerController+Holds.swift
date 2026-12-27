import Combine
import Foundation

// Holds, checkout handoff, lifecycle and availability refresh.
//
// Split out of SeatLayerPickerController.swift so no one file in this
// package crosses the readability cap. Behaviour is unchanged.

@MainActor
extension SeatLayerPickerController {
    // MARK: - Holds and checkout

    /// Holds this many places of a standing area for the buyer.
    @discardableResult
    public func setGeneralAdmissionQuantity(
        areaId: String,
        quantity: Int,
        tierId: String?? = nil,
        ttlMs: Int? = nil
    ) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(areaId, named: "areaId")
        try validatePositive(quantity, named: "quantity")
        if let tierId, let tier = tierId { try validateNonEmpty(tier, named: "tierId") }
        if let ttlMs { try validatePositive(ttlMs, named: "ttlMs") }
        var payload: [String: JSONValue] = [
            "areaId": .string(areaId),
            "qty": .int(quantity),
        ]
        if let tierId { payload["tierId"] = tierId.map(JSONValue.string) ?? .null }
        if let ttlMs { payload["ttlMs"] = .int(ttlMs) }
        let updated: SeatLayerPickerSnapshot? = try await enqueue { generation in
            let result = try await self.send("picker.holdGA", .object(payload))
            let snapshot = try await self.applyMutationResult(result, generation: generation)
            // `held: false` is the page's refusal: it took no places and
            // sends no error, so the prompt would close as if it had.
            if result["held"]?.boolValue == false {
                throw SeatLayerError.bridge(.init(
                    code: "hold_unavailable",
                    message: "The standing places could not be held."
                ))
            }
            return snapshot
        }
        // The question about that area is answered, whoever asked it.
        if generalAdmissionCandidate?.id == areaId { dismissGeneralAdmissionCandidate() }
        return updated
    }

    @available(*, deprecated, renamed: "setGeneralAdmissionQuantity(areaId:quantity:tierId:ttlMs:)")
    @discardableResult
    public func holdGeneralAdmission(
        areaId: String,
        quantity: Int,
        tierId: String?? = nil,
        ttlMs: Int? = nil
    ) async throws -> SeatLayerPickerSnapshot? {
        try await setGeneralAdmissionQuantity(
            areaId: areaId, quantity: quantity, tierId: tierId, ttlMs: ttlMs
        )
    }

    @discardableResult
    public func bestAvailable(
        quantity: Int,
        categoryKey: String? = nil,
        zoneId: String? = nil,
        preferPremium: Bool = false,
        ttlMs: Int? = nil
    ) async throws -> SeatLayerPickerSnapshot? {
        try validatePositive(quantity, named: "quantity")
        if let categoryKey { try validateNonEmpty(categoryKey, named: "categoryKey") }
        if let zoneId { try validateNonEmpty(zoneId, named: "zoneId") }
        if let ttlMs { try validatePositive(ttlMs, named: "ttlMs") }
        return try await mutation("picker.bestAvailable", .object(compacting: [
            "qty": .int(quantity),
            "categoryKey": categoryKey.map(JSONValue.string),
            "zoneId": zoneId.map(JSONValue.string),
            "preferPremium": .bool(preferPremium),
            "ttlMs": ttlMs.map(JSONValue.int),
        ]))
    }

    @discardableResult
    public func resumeHold(_ holdId: String) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(holdId, named: "holdId")
        return try await mutation("picker.resumeHold", ["holdId": .string(holdId)])
    }

    @discardableResult
    public func extendHold(ttlMs: Int? = nil) async throws -> SeatLayerPickerSnapshot? {
        if let ttlMs { try validatePositive(ttlMs, named: "ttlMs") }
        return try await mutation(
            "picker.extendHold",
            .object(compacting: ["ttlMs": ttlMs.map(JSONValue.int)])
        )
    }

    @discardableResult
    public func abort() async throws -> SeatLayerPickerSnapshot? {
        try await mutation("picker.abort")
    }

    /// Hands a checkout back to the picker, by the handoff your app was given.
    @discardableResult
    public func rejectCheckoutHandoff(
        _ handoff: SeatLayerPickerCheckoutHandoff
    ) async throws -> SeatLayerPickerSnapshot? {
        try await giveBackHandoff(holdId: handoff.holdId)
    }

    @available(*, deprecated, message: "Pass the handoff itself: rejectCheckoutHandoff(_:).")
    @discardableResult
    public func rejectHandoff(_ holdId: String) async throws -> SeatLayerPickerSnapshot? {
        try await giveBackHandoff(holdId: holdId)
    }

    private func giveBackHandoff(holdId: String) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(holdId, named: "holdId")
        return try await mutation("picker.rejectHandoff", ["holdId": .string(holdId)])
    }

    public func checkout(ttlMs: Int? = nil) async throws -> SeatLayerPickerCheckoutHandoff {
        if let ttlMs { try validatePositive(ttlMs, named: "ttlMs") }
        if let checkoutFlight { return try await checkoutFlight.task.value }

        let id = UUID()
        let task = Task { @MainActor [weak self] in
            guard let self else { throw SeatLayerError.destroyed }
            return try await self.enqueue { generation in
                let payload = JSONValue.object(
                    compacting: ["ttlMs": ttlMs.map(JSONValue.int)]
                )
                var result: JSONValue
                do {
                    result = try await self.send("picker.continue", payload)
                } catch let error as SeatLayerError
                    where error.code == "hold_selection_mismatch" {
                    // Back from checkout with more seats: a runtime that still
                    // counts the existing hold as checkout's refuses to carry
                    // the new ones. The host is the one asking to continue
                    // again, so the hold is replaced first — the runtime's own
                    // hold call carries every held seat along with the new —
                    // and the handoff is asked for a second time.
                    guard self.supports(command: "hold") else { throw error }
                    _ = try await self.send("hold", payload)
                    result = try await self.send("picker.continue", payload)
                }
                let updated = try await self.applyMutationResult(result, generation: generation)
                let categories = updated?.categories ?? self.snapshot?.categories ?? []
                guard let handoff = decodeSeatLayerPickerCheckoutHandoff(
                    result["handoff"],
                    categories: categories
                ) else {
                    throw SeatLayerError.decoding("picker.continue returned no checkout handoff")
                }
                self.lastHandoff = handoff
                return handoff
            }
        }
        checkoutFlight = (id, task)
        defer {
            if checkoutFlight?.id == id { checkoutFlight = nil }
        }
        return try await task.value
    }

    /// Settles a hold your server has booked: the map shows the seats booked,
    /// the hold clock stops, and the picker never releases that hold.
    ///
    /// Call it only after your server has booked. Called earlier, the seats
    /// show as taken until the server hold expires. Without `holdId` it settles
    /// the hold this picker handed to checkout. Returns whether the page booked
    /// it; false where there was no such hold or the page cannot be told.
    /// `onBooked` and "You're all set" follow a true answer for the handed-off
    /// hold, once.
    @discardableResult
    public func markBooked(holdId: String? = nil) async throws -> Bool {
        if let holdId { try validateNonEmpty(holdId, named: "holdId") }
        guard supportsMarkBooked else { return false }
        let handoff = lastHandoff
        let booked = try await enqueue { generation in
            let result = try await self.send(
                "picker.markBooked",
                .object(compacting: ["holdId": holdId.map(JSONValue.string)])
            )
            _ = try await self.applyMutationResult(result, generation: generation)
            return result["booked"]?.boolValue ?? false
        }
        if booked, let handoff, holdId == nil || holdId == handoff.holdId {
            lastHandoff = nil
            holdToResumeAfterReload = nil
            bookingSubject.send(handoff)
        }
        return booked
    }

    /// Hold the current selection without minting a checkout handoff.
    @discardableResult
    public func holdSelection(ttlMs: Int? = nil) async throws -> SeatLayerPickerSnapshot? {
        if let ttlMs { try validatePositive(ttlMs, named: "ttlMs") }
        guard supportsHoldSelection else { return snapshot }
        return try await mutation(
            "picker.holdSelection",
            .object(compacting: ["ttlMs": ttlMs.map(JSONValue.int)])
        )
    }

    /// Report a foreground/background transition and retain any availability
    /// outcome carried by a foreground reply.
    public func lifecycle(_ state: String) async throws -> SeatLayerPickerLifecycleResult? {
        try validateNonEmpty(state, named: "state")
        let resolved: String
        switch state {
        case "resumed", "foreground":
            resolved = "foreground"
        case "paused", "background":
            resolved = "background"
        default:
            throw badPayload("SeatLayer lifecycle state must be foreground or background.")
        }
        return try await lifecycleMutation(
            "picker.lifecycle",
            ["state": .string(resolved)]
        )
    }

    @discardableResult
    public func setLifecycle(_ state: String) async throws -> SeatLayerPickerSnapshot? {
        try await lifecycle(state)?.snapshot ?? snapshot
    }

    /// Shared ready-picker lifecycle policy. SwiftUI calls this from
    /// `scenePhase`; the UIKit convenience host calls it from application
    /// notifications because an embedded hosting controller does not always
    /// receive scene-phase changes.
    func reconcileApplicationLifecycle(
        foreground: Bool,
        refreshOnResume: Bool
    ) async {
        guard isReady else { return }
        do {
            let lifecycle = try await lifecycle(foreground ? "foreground" : "background")
            guard foreground else { return }
            if refreshOnResume, lifecycle?.outcome == nil {
                _ = await refreshAvailability()
            }
            _ = try? await synchronize()
        } catch let error as SeatLayerError {
            record(error)
        } catch {
            record(.transport(error.localizedDescription))
        }
    }

    /// Re-read live availability. Unsupported runtimes and housekeeping
    /// failures leave the picker usable. Overlapping callers share one read.
    public func refreshAvailability() async -> SeatLayerPickerLifecycleResult? {
        if let availabilityRefreshFlight {
            return await availabilityRefreshFlight.value
        }
        guard supportsAvailabilityRefresh else { return nil }

        let task = Task { @MainActor [weak self] () -> SeatLayerPickerLifecycleResult? in
            guard let self else { return nil }
            do {
                return try await self.lifecycleMutation("picker.refreshAvailability")
            } catch let error as SeatLayerError {
                self.record(error)
                return nil
            } catch {
                self.record(.transport(error.localizedDescription))
                return nil
            }
        }
        availabilityRefreshFlight = task
        let result = await task.value
        availabilityRefreshFlight = nil
        return result
    }

    public func dismissHoldLapse() {
        holdLapse = nil
    }

    /// Re-select only labels the server reported recoverable, then recreate a
    /// hold when the optional runtime command exists.
    @discardableResult
    public func reselectLapsedSeats(ttlMs: Int? = nil) async throws -> SeatLayerPickerSnapshot? {
        guard let lapse = holdLapse, !lapse.recoverableLabels.isEmpty else { return snapshot }
        _ = try await selectObjects(lapse.recoverableLabels)
        holdLapse = nil
        if supportsHoldSelection { _ = try await holdSelection(ttlMs: ttlMs) }
        return snapshot
    }

    public func destroy() async throws {
        guard phase != .destroyed else { return }
        _ = try? await enqueue { _ in try await self.send("picker.destroy") }
        markDestroyed()
    }

}
