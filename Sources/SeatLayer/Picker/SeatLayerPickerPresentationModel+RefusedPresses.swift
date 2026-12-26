#if canImport(Combine)
import Combine
import Foundation

// The presses on the map that nothing can come of: they are given back, and the
// ready-made picker says why.
//
// The page selects a seat before the picker hears of it, also while sales are
// closed. Such a seat goes out of the selection again, and is in no cart until
// then.

@MainActor
extension SeatLayerPickerPresentationModel {
    /// A press on a standing area, whose question is open by now. It is closed
    /// again where nothing of the area can be had.
    func acceptAreaPress(_ area: GAArea) {
        // A card that waits for its answer gets that first.
        guard !options.readOnly, !answeringPrompt, let snapshot = controller.snapshot,
              let refusal = seatLayerPickerAreaRefusal(
                  area,
                  snapshot: snapshot,
                  salesClosed: salesClosed(in: snapshot),
                  hasHandoff: checkoutHandoff != nil
              ) else { return }
        guard refusal == .salesClosed || givesBackFullAreas else { return }
        controller.dismissGeneralAdmissionCandidate()
        refusedPresses.send(refusal)
    }

    /// Says whether a press on an area with nothing for this order is given back. A
    /// part of the app's own, or a card in a layout of its own, says that itself.
    /// Views call this while they are drawn.
    func giveBackFullAreas(_ gives: Bool) {
        givesBackFullAreas = gives
    }

    /// Gives back what was pressed while sales are closed, and what a card was
    /// still asking about when they closed. What the buyer has agreed to stays,
    /// and so does a seat whose answer is on its way.
    ///
    /// - Parameter had: the labels in the snapshot before; nil for the first one
    ///   of a session, whose seats were chosen earlier.
    func refuseSeats(in snapshot: SeatLayerPickerSnapshot, had: Set<String>?) {
        let listed = Set(snapshot.selection.map(\.label))
        if returningSeats.contains(where: { !listed.contains($0.label) }) {
            returningSeats.removeAll { !listed.contains($0.label) }
        }
        guard salesClosed(in: snapshot), !options.readOnly else { return }

        var onTheirWay = Set(returningSeats.map(\.label))
        if answeringCard || answeringPrompt {
            let asked = pendingSeat.map { seatsAskedAbout(with: $0) } ?? []
            onTheirWay.formUnion((asked + [pendingTable].compactMap { $0 }).map(\.label))
        }
        let held = Set(snapshot.cartLines.filter { $0.held == true }.map(\.label))
        let hosted = snapshot.hold.active && snapshot.hold.owner != "picker"
        var pressed: [SelectedSeat] = []
        var asked: [SelectedSeat] = []
        var agreed: [SelectedSeat] = []
        for seat in snapshot.selection where !isAnswered(seat) && !onTheirWay.contains(seat.label) {
            if held.contains(seat.label) || seat.status == .held {
                agreed.append(seat)
            } else if let had, !had.contains(seat.label), !controller.appIsChoosing {
                pressed.append(seat)
            } else if had != nil, !controller.appIsChoosing, !hosted,
                      options.confirmSelection || seatLayerPickerAsksForParty(seat) {
                asked.append(seat)
            } else {
                agreed.append(seat)
            }
        }
        agree(to: agreed)
        if !pressed.isEmpty { refusedPresses.send(.salesClosed) }
        giveBack(pressed + asked)
    }

    private func giveBack(_ seats: [SelectedSeat]) {
        guard !seats.isEmpty else { return }
        returningSeats += seats
        let labels = seats.map(\.label)
        let session = controller.snapshot?.sessionId
        Task { @MainActor [weak self, controller] in
            var failure: Error?
            do { _ = try await controller.deselectObjects(labels) } catch { failure = error }
            guard let self, controller.snapshot?.sessionId == session else { return }
            if let failure {
                controller.record((failure as? SeatLayerError) ?? .transport(failure.localizedDescription))
            }
            // One that the page has kept is in the cart after all, and leaves it
            // by its ×.
            let kept = self.returningSeats.filter { labels.contains($0.label) }
            guard !kept.isEmpty else { return }
            self.agree(to: kept)
            self.returningSeats.removeAll { labels.contains($0.label) }
            self.countPending(in: controller.snapshot)
        }
    }
}
#endif
