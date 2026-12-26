#if canImport(Combine)
import Foundation

// A table that takes a number of guests: which card asks for it, how many they
// are to be, and telling the page.

extension SeatLayerPickerController {
    /// Whether the page can be told how many guests come to a table.
    var takesTableQuantity: Bool {
        supports(capability: "table-quantity-v1", command: "picker.setTableQuantity")
    }
}

@MainActor
extension SeatLayerPickerPresentationModel {
    // MARK: - Who asks

    /// The table that waits for its guests in a layout that has not said who asks,
    /// for the seat card to take over. Nil while a table prompt stands there.
    var tableForSeatCard: SelectedSeat? {
        guard tableAsker == .undecided, tablePromptMark == nil,
              options.confirmSelection else { return nil }
        return pendingTable
    }

    /// A seat card has come up. In a layout that has not said who asks, it does
    /// from now on.
    func seatCardStands() {
        guard tableAsker == .undecided else { return }
        if tablePromptMark == nil {
            seatCardTookTables = true
            letTablesBeAsked(by: .card)
        } else if pendingTable != nil {
            // The prompt came up with the table, and after the card was drawn: the
            // card is drawn again without it.
            objectWillChange.send()
        }
    }

    /// A table prompt stands in the layout for as long as `mark` lives, and asks
    /// in the place of the seat card. Views call this while they are drawn, so
    /// what it changes on the screen follows after that.
    func tablePromptStands(_ mark: AnyObject) {
        tablePromptMark = mark
        guard seatCardTookTables else { return }
        seatCardTookTables = false
        Task { @MainActor [weak self] in self?.letTablesBeAsked(by: .undecided) }
    }

    // MARK: - How many

    /// The guests of `seat`, or nil for anything else, and where the page cannot
    /// be told about them.
    ///
    /// - Parameter inCart: whether the card asks about a table the cart has. Its
    ///   number stays as it is where the cart offers no change either.
    func tableParty(of seat: SelectedSeat, inCart: Bool = false) -> SeatLayerPickerTableParty? {
        guard seatLayerPickerAsksForParty(seat), controller.takesTableQuantity else { return nil }
        if let sentParty, sentParty.label == seat.label { return sentParty }
        guard !inCart || mayChangeGuests(held: isHeldByApp(seat)) else { return nil }
        return seatLayerPickerTableParty(
            seat,
            snapshot: controller.snapshot,
            chosen: chosenGuests,
            had: inCart ? guestsInCart(of: seat) : nil
        )
    }

    /// Whether the cart may offer to change the guests of a table, where a card
    /// that can ask for them stands beside it. Those on a hold that the app has
    /// are not the buyer's to change, and a part of the app's own knows no such
    /// question.
    func mayChangeGuests(held: Bool) -> Bool {
        !options.readOnly
            && tableAsker != .app
            && controller.takesTableQuantity
            && !controller.saysSalesClosed
            && !held
    }

    /// Whether `table` is on a hold that the app has.
    private func isHeldByApp(_ table: SelectedSeat) -> Bool {
        guard let snapshot = controller.snapshot,
              snapshot.hold.active, snapshot.hold.owner == "host" else { return false }
        return snapshot.cartLines.first { $0.label == table.label }?.held != false
    }

    /// How many guests the cart has `table` for.
    func guestsInCart(of table: SelectedSeat) -> Int {
        let snapshot = controller.snapshot
        return snapshot?.cartLines.first { $0.label == table.label }?.quantity
            ?? seatLayerPickerGuests(
                of: snapshot?.selection.first { $0.label == table.label } ?? table
            )
    }

    /// `step` guests more than now, or fewer where it is below zero. The page
    /// hears of it with the answer, not before.
    ///
    /// It counts from the newest number, which the card may not have been drawn
    /// with yet: presses that come quicker than that are a step each.
    func stepGuests(of seat: SelectedSeat, by step: Int, inCart: Bool) {
        guard sentParty == nil, let party = tableParty(of: seat, inCart: inCart) else { return }
        let next = party.stepped(by: step)
        if next != party.guests { chosenGuests = next }
    }

    // MARK: - Telling the page

    /// Gives a table that the cart has the number of guests its card says, and
    /// closes that card. The number it has already needs no word to the page.
    /// Says whether the card has gone.
    func keepGuests(of seat: SelectedSeat) async -> Bool {
        guard let party = tableParty(of: seat, inCart: true) else { return false }
        guard party.guests != party.had else {
            dismissCandidate()
            return true
        }
        sentParty = party
        defer { sentParty = nil }
        do {
            _ = try await setTableQuantity(label: party.label, quantity: party.guests)
        } catch {
            controller.record((error as? SeatLayerError) ?? .transport(error.localizedDescription))
            return false
        }
        // While the card still says the number that was sent: the cart has the same
        // one by now, and it would say "Keep" on its way out.
        if candidateSeat?.label == party.label { dismissCandidate() }
        return true
    }

    /// Gives back the table that waits for its guests. Its prompt stays until the
    /// page has taken it, and stays up where the page has not. Says whether it has
    /// gone.
    func giveBackTable() async -> Bool {
        guard !answeringPrompt else { return false }
        answeringPrompt = true
        defer {
            answeringPrompt = false
            settleClosedSale()
        }
        return await cancelTable()
    }

    /// The answer of a table prompt: the page is told how many come, and a table
    /// that was waiting for it is the buyer's. While that is on its way the
    /// prompt stays, and takes no other press.
    func takeTable(_ table: SelectedSeat, guests: Int) async throws {
        guard !answeringPrompt else { return }
        answeringPrompt = true
        defer {
            answeringPrompt = false
            settleClosedSale()
        }
        let had = isAnswered(table) ? guestsInCart(of: table) : nil
        if guests != had {
            _ = try await setTableQuantity(label: table.label, quantity: guests)
        }
        if had == nil {
            confirmTable(table)
        } else {
            dismissCandidate()
        }
    }
}
#endif
