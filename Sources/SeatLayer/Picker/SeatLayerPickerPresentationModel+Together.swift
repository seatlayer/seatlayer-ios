#if canImport(Combine)
import Foundation

// One card, several seats: which seats the open card asks about, asking the page
// for more or fewer of them, and the moment after they are added.

/// What a card says of the seats it has just put in the cart.
struct SeatLayerPickerCardReceipt: Equatable {
    /// All of them, the pressed one first, as they are in the cart.
    let seats: [SelectedSeat]
    /// How many there could have been. The page has no more to say about them,
    /// and the card keeps its shape until it goes.
    let most: Int
    /// Who comes, where it is a table that takes a number of guests.
    var party: SeatLayerPickerTableParty?
}

@MainActor
extension SeatLayerPickerPresentationModel {
    /// The seats the card of `seat` asks about together, or nil where it asks
    /// about one, where the page can not say, and where there is no other number
    /// of them.
    func together(on seat: SelectedSeat) -> SeatLayerSeatsTogether? {
        guard let together = controller.snapshot?.together, together.seatId == seat.id,
              !together.whole else { return nil }
        return together
    }

    /// `seat` and every seat that its card asks about with it, that one first.
    func seatsAskedAbout(with seat: SelectedSeat) -> [SelectedSeat] {
        guard let snapshot = controller.snapshot else { return [seat] }
        let together = snapshot.seatsTogether(with: seat)
        return together.count > 1 ? together : snapshot.seatsSold(with: seat)
    }

    /// Asks the page for `count` seats together, `seat` among them.
    ///
    /// The number stands on the card at once. The seats, their names and their
    /// price follow with the page's answer.
    func askSeatsTogether(_ seat: SelectedSeat, count: Int) {
        guard let together = together(on: seat), count >= 1, count <= together.most else { return }
        askedSeats = count
        askingForSeats?.cancel()
        askingForSeats = Task { @MainActor [weak self, controller] in
            await controller.setSelectionFocus(seat.id, count: count)
            // A later request is still on its way: its number stands.
            guard !Task.isCancelled else { return }
            self?.askedSeats = nil
        }
    }

    /// Asks for `step` seats more than now, or fewer where it is below zero.
    ///
    /// It counts from the newest number, which the card may not have been drawn
    /// with yet: presses that come quicker than that are a step each.
    func stepSeatsTogether(_ seat: SelectedSeat, by step: Int) {
        guard let together = together(on: seat) else { return }
        let now = askedSeats ?? seatsAskedAbout(with: seat).count
        let next = min(max(1, now + step), together.most)
        guard next != now else { return }
        askSeatsTogether(seat, count: next)
    }

    /// The number belongs to the card it was pressed on.
    func forgetAskedSeats() {
        askingForSeats?.cancel()
        askingForSeats = nil
        askedSeats = nil
    }

    /// The card has said that its seats are added: it goes, and the ticket
    /// leaves it for the cart. `label` is what the ticket says for several
    /// seats.
    func endReceipt(label: String? = nil) {
        guard let seat = receipt?.seats.first else { return }
        receipt = nil
        beginCartLanding()
        publishSelectionFlight(for: seat, label: label)
    }
}
#endif
