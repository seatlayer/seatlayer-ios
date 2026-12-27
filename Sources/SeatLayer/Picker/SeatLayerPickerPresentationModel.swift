/// Why the native picker finished its own close ladder.
public enum SeatLayerPickerCloseReason: String, Sendable, Equatable, CaseIterable {
    case closeButton
    case systemBack
    case barrier
    case programmatic
}

#if canImport(Combine)
import Combine
import Foundation

public typealias SeatLayerPickerCheckoutHandler =
    @MainActor (SeatLayerPickerCheckoutHandoff) async throws -> Void

/// The deterministic layer the next back/close request will consume.
public enum SeatLayerPickerBackStep: String, Sendable, Equatable, CaseIterable {
    case prompt
    case cart
    case confirmation
    /// The framed section on the map, or the open one in the list of seats.
    case section
    /// What stands in the place of the map: 3D, or the list of seats.
    case venue
    case close
}

/// What the seat card is asking about the seat it stands over.
public enum SeatLayerPickerCardIntent: String, Sendable, Equatable, CaseIterable {
    /// A seat the buyer has just tapped: the card offers to add it.
    case add
    /// A seat already in the cart, tapped again: the card offers to take it
    /// back out. A second tap is a question, never a silent removal.
    case remove
}

/// How far the ticket sheet is open.
///
/// Three rests, not two: `mini` is the step-down the sheet takes while a seat
/// card is up, so the card is never argued with by a sheet standing at its
/// full height.
public enum SeatLayerPickerSheetDetent: String, Sendable, Equatable, CaseIterable {
    case mini
    case peek
    case open
}

/// The order of the cart-landing choreography.
///
/// The add lands before anything else moves: the card goes, then the chip
/// arrives in the tray, and only then may the map re-frame. Publishing one
/// "moment" let all three happen at once, which read as the map bolting while
/// the buyer was still looking at the card.
public enum SeatLayerPickerCartLanding: String, Sendable, Equatable, CaseIterable {
    case cardDismissed
    case chipLanded
    case mapMayMove
}

/// The longest a ticket on its way to the cart holds the map.
let seatLayerPickerLongestLandingMs = SeatLayerPickerMotionDurationTokens.confirmFlight
    + SeatLayerPickerMotionDurationTokens.bump + 100

public enum SeatLayerPickerPrompt: Sendable, Equatable {
    case generalAdmission(GAArea)
    case table(SelectedSeat)
}

/// One successfully removed cart intent that may be restored during the native
/// four-second undo window. The runtime session and exact inventory labels are
/// retained; display text is never reverse-engineered into a selection command.
public struct SeatLayerPickerRemovalUndo: Sendable, Equatable {
    public let id: UUID
    public let sessionId: String
    public let lines: [SeatLayerPickerCartLine]
    public let expiresAt: Date

    public var labels: [String] { lines.map(\.label) }

    public init(
        id: UUID = UUID(),
        sessionId: String,
        lines: [SeatLayerPickerCartLine],
        expiresAt: Date
    ) {
        self.id = id
        self.sessionId = sessionId
        self.lines = lines
        self.expiresAt = expiresAt
    }
}

/// Local native-chrome state layered over immutable runtime snapshots.
///
/// The runtime remains authoritative for selection, cart prices, quantities,
/// holds, and revisions. This model owns only presentation facts such as an
/// unanswered confirmation card and whether the cart sheet is expanded.
@MainActor
public final class SeatLayerPickerPresentationModel: ObservableObject {
    @Published public private(set) var pendingSeat: SelectedSeat? {
        didSet { startViewOfAskedSeat() }
    }
    /// What a card has just put in the cart, while its button still says so. It
    /// is answered for, and counted.
    @Published var receipt: SeatLayerPickerCardReceipt? {
        didSet { startViewOfAskedSeat() }
    }
    /// How many seats the buyer has asked for on the open card, until the page
    /// has said which they are.
    @Published var askedSeats: Int?
    /// Whether the answer to the prompt that is up is on its way. The prompt
    /// stays until it has come.
    @Published var answeringPrompt = false
    /// How many guests the buyer has set on the card of a table, until that
    /// question goes.
    @Published var chosenGuests: Int?
    /// The party that the page is being told. The card says it until the answer
    /// has come.
    @Published var sentParty: SeatLayerPickerTableParty?
    /// Which card asks for the guests of a table.
    private(set) var tableAsker = SeatLayerPickerTableAsker.undecided
    /// Whether the seat card has taken that question on itself, in a layout that
    /// has not said who asks. A table prompt can take it over there.
    var seatCardTookTables = false
    /// Stands for the `SeatLayerPickerTablePrompt` of a layout while it is there.
    weak var tablePromptMark: AnyObject?
    /// The last of those requests.
    var askingForSeats: Task<Void, Never>?
    /// Pressed seats on their way back out of the page's selection.
    @Published var returningSeats: [SelectedSeat] = []
    /// Each press on the map that is given back, once.
    let refusedPresses = PassthroughSubject<SeatLayerPickerRefusedPress, Never>()
    /// See `giveBackFullAreas(_:)`.
    var givesBackFullAreas = false
    /// Whether an answer about the seat or the table of a card is on its way.
    private(set) var answeringCard = false
    /// The labels in the latest snapshot; nil before the first one of a session.
    private var listedLabels: Set<String>?
    /// Buyer-authored tier choice for the current pending seat. It deliberately
    /// lives with the presentation owner so renderer-owned inspection surfaces
    /// can come and go without resetting the unanswered decision.
    @Published public private(set) var pendingTierId: String?
    @Published public private(set) var pendingTable: SelectedSeat?
    @Published public private(set) var actionInFlight = false
    @Published public private(set) var checkoutHandoff: SeatLayerPickerCheckoutHandoff?
    @Published public private(set) var lastActionError: SeatLayerError?
    @Published public private(set) var selectionFlight: SeatLayerPickerSelectionFlightMoment?
    @Published public private(set) var removalUndo: SeatLayerPickerRemovalUndo?
    /// The seat a card is asking about but the buyer has not agreed to.
    ///
    /// Deliberately not the same thing as `pendingSeat`: a candidate is never
    /// counted in the cart, and it can be a seat that is already in the cart
    /// and is being asked about again.
    @Published public private(set) var candidateSeat: SelectedSeat? {
        didSet { startViewOfAskedSeat() }
    }
    /// What the card over `candidateSeat` is offering to do.
    @Published public private(set) var cardIntent: SeatLayerPickerCardIntent = .add
    /// How far the ticket sheet is open.
    @Published public var sheetDetent: SeatLayerPickerSheetDetent
    /// Where the add choreography has got to, or nil when nothing is landing.
    @Published public private(set) var cartLanding: SeatLayerPickerCartLanding?
    private var longestLanding: Task<Void, Never>?
    /// Whether tickets are on their way out of the cart.
    private var removalRuns = false
    /// The removals that wait for that, in the order they were asked for.
    private var waitingRemovals: [CheckedContinuation<Void, Never>] = []
    /// Whether the buyer came back from a checkout handoff and may keep
    /// choosing seats against the hold they already have.
    @Published public private(set) var resumedAfterCheckout = false
    /// Whether the host's own checkout handler is running right now.
    ///
    /// Narrower than `actionInFlight`, which also covers making the hold. The
    /// two are different sentences to the buyer — "securing your seats" and
    /// "opening checkout" — and a single flag could only say one of them.
    @Published public private(set) var handoffInFlight = false
    /// Whether the hold the buyer pressed checkout for is being made. The answer
    /// of a card sets `actionInFlight` too, and secures no seats.
    var makingHold: Bool { checkoutTask != nil && !handoffInFlight }
    /// Seats the buyer has picked since the standing hold was made.
    ///
    /// Zero without a hold. With one it is what the checkout button offers to
    /// fold into the hold the buyer already has, so it is counted against the
    /// cart the hold was made from rather than against the whole cart.
    @Published public private(set) var pendingCount = 0

    /// Whether the sheet is at its full height.
    ///
    /// Kept as the binary the existing chrome reads; `sheetDetent` is the
    /// three-rest truth and the one to write against.
    public var cartSheetExpanded: Bool {
        get { sheetDetent == .open }
        set { sheetDetent = newValue ? .open : .peek }
    }

    public let controller: SeatLayerPickerController
    public private(set) var options: SeatLayerPickerOptions

    public var confirmedCartLines: [SeatLayerPickerCartLine] {
        SeatLayerPickerProjections.confirmedCart(
            controller.snapshot?.cartLines ?? [],
            excluding: unansweredSeats
        ).items
    }

    public var confirmedTicketCount: Int {
        confirmedCartTotals.quantity
    }

    public var confirmedCartTotal: Double {
        confirmedCartTotals.total
    }

    public var confirmedCartTotals: SeatLayerPickerCartTotals {
        let lines = confirmedCartLines
        let snapshot = controller.snapshot
        return seatLayerPickerCartTotals(
            lines,
            suites: snapshot?.suites ?? [],
            // The page's total is this cart's only while nothing is taken out
            // of it here.
            pageTotal: lines.count == snapshot?.cartLines.count ? snapshot?.cartTotal : nil
        )
    }

    /// What the page calls the confirmed cart ("1 suite · 8 guests"), to print
    /// in the place of the ticket count, or nil for the picker's own words.
    ///
    /// The page counts a seat from the tap on, so while a card asks about one
    /// this stays what it was before the card opened.
    public var confirmedCountText: String? {
        unansweredSeats.isEmpty ? controller.snapshot?.cartCountText : countTextBeforeQuestion
    }

    /// `confirmedCountText` as it was when the hold was handed to the app.
    public private(set) var checkoutCountText: String?

    /// Every seat the buyer has been asked about and has not answered.
    var unansweredSeats: [SelectedSeat] {
        var seats = returningSeats
        if let pendingSeat { seats += seatsAskedAbout(with: pendingSeat) }
        // A table whose guests are still being chosen is not in the cart yet.
        if let pendingTable { seats.append(pendingTable) }
        if let candidateSeat, cardIntent == .add,
           identity(of: candidateSeat) != pendingSeat.flatMap(identity) {
            seats += seatsAskedAbout(with: candidateSeat)
        }
        return seats
    }

    public var canCheckout: Bool {
        guard controller.isReady,
              !options.readOnly,
              // A press while tickets are on their way out goes after them.
              !actionInFlight || (removalRuns && checkoutTask == nil),
              activePrompt == nil,
              pendingSeat == nil,
              !confirmedCartLines.isEmpty,
              // Seats already held can still go to checkout when online sales
              // close, and whatever the event's waiting line says. After the
              // event they can not.
              !seatLayerPickerClosedForThisBuyer(
                  controller.snapshot,
                  lineSpeaks: controller.lineShape.speaks
              ),
              (!controller.saysSalesClosed && !controller.lineShape.hasButton)
                  || controller.snapshot?.hold.active == true
        else { return false }
        // A hold already handed to the host stays open to checkout: a buyer
        // back from the app's checkout without paying presses "Continue to
        // checkout" and the same hold is handed over again. The cart itself
        // stays shut until `resumeAfterCheckout()` (see `canMutateCart`).
        return controller.snapshot?.selectionValidity?.isValid != false
    }

    /// Whether the ready-made best-available form may start an inventory
    /// mutation. This follows the same sales and hold-ownership boundary as
    /// the rest of the native buyer chrome.
    public var canUseBestAvailable: Bool {
        canMutateInventory
    }

    /// Picker-owned cart mutations are unavailable in read-only mode and after
    /// a handoff gives the active hold to the host application — until the host
    /// says the buyer came back and may keep going against that same hold.
    ///
    /// Without the last clause the picker's own controls stayed shut while the
    /// runtime kept accepting taps, so a seat tapped after a handoff joined the
    /// cart with no card and no question asked: `confirmSelection` silently
    /// stopped meaning anything.
    public var canMutateCart: Bool {
        guard controller.isReady, !options.readOnly, !actionInFlight else { return false }
        guard let hold = controller.snapshot?.hold, hold.active else { return true }
        return hold.owner == "picker" || resumedAfterCheckout
    }

    /// New buyer inventory choices are additionally closed when the runtime
    /// declares that sales have ended. Existing cart lines remain removable.
    public var canMutateInventory: Bool {
        !controller.saysSalesClosed && canMutateCart
    }

    public var canUndoRemoval: Bool {
        guard let undo = removalUndo,
              undo.expiresAt > Date(),
              undo.sessionId == controller.snapshot?.sessionId,
              canMutateCart else { return false }
        // By ticket identity, never by `lineKey`: a row-keyed chart gives both
        // seats of a row one key, and the sibling still in the cart would
        // stand in for the seat that left and shut the undo down.
        let present = controller.snapshot?.cartLines ?? []
        return undo.lines.allSatisfy { !SeatLayerPickerProjections.containsTicket(present, $0) }
    }

    /// Non-replaying observations of buyer actions owned by native chrome.
    public var seatSelections: AnyPublisher<SelectedSeat, Never> {
        seatSelectionSubject.eraseToAnyPublisher()
    }

    public var seatRemovals: AnyPublisher<String, Never> {
        seatRemovalSubject.eraseToAnyPublisher()
    }

    public var seatViewOpenings: AnyPublisher<SelectedSeat, Never> {
        seatViewOpeningSubject.eraseToAnyPublisher()
    }

    public var checkoutContinuations: AnyPublisher<SeatLayerPickerCheckoutHandoff, Never> {
        checkoutContinuationSubject.eraseToAnyPublisher()
    }

    public var closures: AnyPublisher<SeatLayerPickerCloseReason, Never> {
        closureSubject.eraseToAnyPublisher()
    }

    public var nextBackStep: SeatLayerPickerBackStep {
        if activePrompt != nil { return .prompt }
        if askedSuite != nil { return .confirmation }
        if sheetDetent == .open { return .cart }
        guard let map = controller.snapshot?.map else { return .close }
        // The card stands over the view it was opened in: 3D, the list or the map.
        if pendingSeat != nil || candidateSeat != nil { return .confirmation }
        if !map.isList, map.buyerView != "map" { return .venue }
        if map.isList { return map.listSectionId == nil ? .venue : .section }
        // A venue without zones reads as "sections" when all of it is on the screen, and a
        // small one as "seats": there the camera has no step left.
        if map.focusedSectionId != nil
            || (map.rung != "zones" && SeatLayerPickerMapControlModel.canStepBack(map)) { return .section }
        return .close
    }

    /// The suite whose card is up.
    private var askedSuite: SeatLayerPickerSuiteRequest? {
        seatLayerPickerAskedSuite(controller, options: options)
    }

    /// Whether a prompt may be up: there is something to choose, or its answer
    /// is on its way.
    var mayAskPrompt: Bool { canMutateInventory || answeringPrompt }

    public var activePrompt: SeatLayerPickerPrompt? {
        guard mayAskPrompt else { return nil }
        if let area = controller.generalAdmissionCandidate {
            return .generalAdmission(area)
        }
        if let pendingTable { return .table(pendingTable) }
        return nil
    }

    /// What the seat a card asks about sees, kept until a card asks again: a
    /// buyer back from the seat finds the picture on the card.
    private(set) var seatViewPicture = SeatLayerPickerSeatViewPicture()
    private var askedSeatId: String?

    private var cancellables: Set<AnyCancellable> = []
    private var answered = Set<String>()
    private var adoptedHoldSeats = false
    /// The page's count of the latest snapshot, and of the last one that came
    /// while no card was open.
    private var latestCountText: String?
    private var countTextBeforeQuestion: String?
    /// The cart lines the standing hold was made from, by line key.
    private var heldTickets: Set<String>?
    private var runtimeSessionId: String?
    private var latestRevision: Int?
    private var checkoutTask: Task<SeatLayerPickerCheckoutHandoff, Error>?
    private var closeTask: Task<Void, Never>?
    private var removalUndoExpiryTask: Task<Void, Never>?
    private var didClose = false
    private let seatSelectionSubject = PassthroughSubject<SelectedSeat, Never>()
    private let seatRemovalSubject = PassthroughSubject<String, Never>()
    private let seatViewOpeningSubject = PassthroughSubject<SelectedSeat, Never>()
    private let checkoutContinuationSubject = PassthroughSubject<SeatLayerPickerCheckoutHandoff, Never>()
    private let closureSubject = PassthroughSubject<SeatLayerPickerCloseReason, Never>()

    public init(
        controller: SeatLayerPickerController,
        options: SeatLayerPickerOptions = .init()
    ) {
        self.controller = controller
        self.options = options
        self.sheetDetent = options.panelInitiallyCollapsed ? .peek : .open

        controller.$snapshot
            .sink { [weak self] snapshot in self?.apply(snapshot) }
            .store(in: &cancellables)
        controller.$lastError
            .sink { [weak self] error in self?.lastActionError = error }
            .store(in: &cancellables)
        controller.seatRetaps
            .sink { [weak self] seat in self?.acceptRetap(seat) }
            .store(in: &cancellables)
        controller.areaPressSubject
            .sink { [weak self] area in self?.acceptAreaPress(area) }
            .store(in: &cancellables)
    }

    public func update(options: SeatLayerPickerOptions) {
        guard self.options != options else { return }
        self.options = options
        controller.takesSuiteAsks = !options.readOnly
        if options.readOnly {
            controller.dismissGeneralAdmissionCandidate()
            controller.leaveSuiteRequest()
        }
        apply(controller.snapshot, policyChanged: true)
    }

    /// Accept the currently displayed seat. Selection is already present in
    /// the runtime, so confirmation is a local acknowledgement, not a second
    /// inventory mutation.
    public func confirmPending(animateToCart: Bool = true) {
        guard let pendingSeat, identity(of: pendingSeat) != nil else { return }
        if animateToCart { publishSelectionFlight(for: pendingSeat) }
        beginCartLanding()
        candidateSeat = nil
        cardIntent = .add
        if sheetDetent == .mini { sheetDetent = .peek }
        let taken = seatsAskedAbout(with: pendingSeat)
        markAnswered(pendingSeat)
        setPendingSeat(nextPending(in: controller.snapshot))
        taken.forEach { seatSelectionSubject.send($0) }
    }

    /// Update the local tier decision without mutating inventory. The runtime
    /// accepts the resolved tier only when `confirmPending(tierId:)` runs.
    public func choosePendingTier(_ tierId: String?) {
        guard let pendingSeat else {
            pendingTierId = nil
            return
        }
        // A suite is sold at one price: there is no ticket type to choose.
        guard pendingSeat.suite == nil else { return }
        pendingTierId = SeatLayerPickerTiering.resolvedTierId(
            for: pendingSeat,
            preferred: tierId
        )
    }

    /// Apply a pending ticket tier before locally acknowledging the seat, and
    /// with it every seat its card asks about.
    /// A failed runtime mutation deliberately leaves the card open.
    @discardableResult
    public func confirmPending(tierId: String?) async -> Bool {
        await addPending(tierId: tierId) != nil
    }

    /// `confirmPending(tierId:)`, with the seats it took: the pressed one
    /// first, each with the ticket type just chosen and its price. Nil where it
    /// took none.
    ///
    /// - Parameter keepsReceipt: whether the card stays with its button saying
    ///   that they are added, until `endReceipt(label:)`. Only then does the
    ///   ticket leave for the cart.
    func addPending(tierId: String?, keepsReceipt: Bool = false) async -> [SelectedSeat]? {
        guard !actionInFlight, let asked = pendingSeat, let wanted = identity(of: asked) else { return nil }
        actionInFlight = true
        answeringCard = true
        defer {
            sentParty = nil
            endAnswer()
        }
        let preferredTierId = tierId ?? pendingTierId
        // A press on "+" and one on the button right after it: these are the
        // seats the page answers with, not the ones from before.
        await askingForSeats?.value
        // Another seat may be asked about by then. The answer is for this one.
        guard let pending = pendingSeat.flatMap({ identity(of: $0) == wanted ? $0 : nil })
            ?? controller.snapshot?.selection.first(where: { identity(of: $0) == wanted }) else { return nil }
        let selectedTierId = pending.suite != nil ? pending.tierId : SeatLayerPickerTiering.resolvedTierId(
            for: pending,
            preferred: preferredTierId
        )
        let party = tableParty(of: pending)
        do {
            if selectedTierId != pending.tierId {
                _ = try await controller.setSeatTier(
                    seatId: pending.id,
                    tierId: selectedTierId
                )
            }
            // The table is the buyer's once the page knows how many come to it.
            if let party {
                sentParty = party
                _ = try await controller.setTableQuantity(
                    label: party.label,
                    quantity: party.guests
                )
            }
            let taken = seatsAskedAbout(with: pending).map {
                confirmedSeat($0, preferredTierId: selectedTierId)
            }
            if keepsReceipt {
                receipt = SeatLayerPickerCardReceipt(
                    seats: taken,
                    most: together(on: pending)?.most ?? 1,
                    party: party
                )
            } else {
                publishSelectionFlight(for: pending)
            }
            markAnswered(pending)
            setPendingSeat(nextPending(in: controller.snapshot))
            taken.forEach { seatSelectionSubject.send($0) }
            return taken
        } catch let error as SeatLayerError {
            lastActionError = error
            controller.record(error)
            return nil
        } catch {
            let wrapped = SeatLayerError.transport(error.localizedDescription)
            lastActionError = wrapped
            controller.record(wrapped)
            return nil
        }
    }

    public func confirmTable(_ table: SelectedSeat) {
        guard let identity = identity(of: table) else { return }
        // The table as the runtime now has it, with the guests just chosen.
        let current = controller.snapshot?.selection.first {
            self.identity(of: $0) == identity
        } ?? table
        publishSelectionFlight(for: current)
        answered.insert(identity)
        pendingTable = nextTable(in: controller.snapshot)
        seatSelectionSubject.send(current)
    }

    /// Reject the exact pending seat and wait for the runtime snapshot that
    /// removes it. A failed deselection leaves the card visible and retryable.
    @discardableResult
    public func cancelPending() async -> Bool {
        guard !actionInFlight, let pending = pendingSeat else { return false }
        actionInFlight = true
        answeringCard = true
        defer { endAnswer() }
        do {
            _ = try await controller.deselectObjects([pending.label])
            settleDeselected(pending)
            setPendingSeat(nextPending(in: controller.snapshot))
            return true
        } catch let error as SeatLayerError {
            lastActionError = error
            controller.record(error)
            return false
        } catch {
            let wrapped = SeatLayerError.transport(error.localizedDescription)
            lastActionError = wrapped
            controller.record(wrapped)
            return false
        }
    }

    @discardableResult
    public func cancelTable() async -> Bool {
        guard !actionInFlight, let table = pendingTable else { return false }
        actionInFlight = true
        answeringCard = true
        defer { endAnswer() }
        do {
            _ = try await controller.deselectObjects([table.label])
            settleDeselected(table)
            pendingTable = nextTable(in: controller.snapshot)
            return true
        } catch let error as SeatLayerError {
            lastActionError = error
            controller.record(error)
            return false
        } catch {
            let wrapped = SeatLayerError.transport(error.localizedDescription)
            lastActionError = wrapped
            controller.record(wrapped)
            return false
        }
    }

    public func dismissActionError() {
        lastActionError = nil
        controller.dismissError()
    }

    /// Remove confirmed cart inventory through the serialized controller and
    /// publish only after the runtime accepts the mutation.
    ///
    /// Tickets that are asked for while others are on their way out wait for
    /// those, and go after them.
    public func removeCartLines(_ labels: [String]) async throws {
        var seen: Set<String> = []
        let labels = labels.filter { !$0.isEmpty && seen.insert($0).inserted }
        guard !labels.isEmpty else { return }
        let sessionId = try currentSessionId()
        guard let lines = try await linesToRemove(labels, sessionId: sessionId) else { return }
        defer { endRemoval() }
        // One label takes a whole suite off, and seats that are sold together.
        var gone: Set<String> = []
        var asked: [(line: SeatLayerPickerCartLine, leaving: [String])] = []
        for line in seatLayerPickerOneLinePerSuite(lines) where !gone.contains(line.label) {
            let leaving = labelsLeaving(with: line.label)
            asked.append((line, leaving))
            gone.formUnion(leaving)
        }
        var removed: [SeatLayerPickerCartLine] = []
        do {
            if asked.count > 1, controller.removesCartLinesAtOnce {
                _ = try await controller.removeCartLines(asked.map(\.line.label))
                removed = asked.map(\.line)
                asked.flatMap(\.leaving).forEach { seatRemovalSubject.send($0) }
            } else {
                for (line, leaving) in asked {
                    _ = try await controller.removeCartLine(label: line.label)
                    removed.append(line)
                    leaving.forEach { seatRemovalSubject.send($0) }
                }
            }
        } catch {
            if !removed.isEmpty { beginRemovalUndo(lines: removed, sessionId: sessionId) }
            throw error
        }
        beginRemovalUndo(lines: removed, sessionId: sessionId)
    }

    /// Take one line back out of the cart, and out of its hold when it has one.
    ///
    /// One line of a whole suite gives back all of the suite, and one of the
    /// seats that a holder sells together gives back all of those.
    public func removeCartLine(_ label: String) async throws {
        guard !label.isEmpty else { return }
        let sessionId = try currentSessionId()
        guard let line = try await linesToRemove([label], sessionId: sessionId)?.first else { return }
        defer { endRemoval() }
        let leaving = labelsLeaving(with: label)
        _ = try await controller.removeCartLine(label: label)
        leaving.forEach { seatRemovalSubject.send($0) }
        beginRemovalUndo(lines: [line], sessionId: sessionId)
    }

    /// The answer of a card that asks to take `seat` out of the cart. Says whether
    /// it has gone; the buyer reads why it has not.
    func takeOut(_ seat: SelectedSeat) async -> Bool {
        do {
            try await removeCartLine(seat.label)
            return true
        } catch {
            controller.record((error as? SeatLayerError) ?? .transport(error.localizedDescription))
            return false
        }
    }

    /// Starts a removal, once those before it are done: the lines of `labels`
    /// that are still there, or nil where nothing is left to do. A removal that
    /// started ends with `endRemoval()`.
    private func linesToRemove(
        _ labels: [String],
        sessionId: String
    ) async throws -> [SeatLayerPickerCartLine]? {
        func lines() -> [SeatLayerPickerCartLine] {
            labels.compactMap { label in confirmedCartLines.first { $0.label == label } }
        }
        let asked = lines()
        try requireCartMutation(of: asked, afterRemovals: checkoutTask == nil)
        guard asked.count == labels.count else { throw cartLineUnavailable() }
        guard removalRuns else {
            removalRuns = true
            actionInFlight = true
            return asked
        }
        await withCheckedContinuation { waitingRemovals.append($0) }
        // The one before may have taken these along, and the picker may have
        // opened another event meanwhile.
        let left = runtimeSessionId == sessionId ? lines() : []
        do {
            if !left.isEmpty { try requireCartMutation(of: left, afterRemovals: true) }
        } catch {
            endRemoval()
            throw error
        }
        if left.isEmpty { endRemoval() }
        return left.isEmpty ? nil : left
    }

    /// Hands over to the removal that waits next. Nothing else gets in between.
    private func endRemoval() {
        guard waitingRemovals.isEmpty else { return waitingRemovals.removeFirst().resume() }
        removalRuns = false
        actionInFlight = false
    }

    /// Lets the tickets on their way out go before the checkout, which takes
    /// what is left.
    private func finishRemovals() async throws {
        let sessionId = runtimeSessionId
        if removalRuns {
            await withCheckedContinuation { waitingRemovals.append($0) }
            // No removal starts behind a checkout: this was the last.
            removalRuns = false
        }
        if !actionInFlight { actionInFlight = true }
        guard sessionId == runtimeSessionId, !confirmedCartLines.isEmpty else { throw NothingLeft() }
    }

    /// The last ticket went out under the press on the checkout.
    private struct NothingLeft: Error {}

    /// `label`, and those of the seats that are sold only with that one.
    private func labelsLeaving(with label: String) -> [String] {
        guard let snapshot = controller.snapshot,
              let seat = snapshot.selection.first(where: { $0.label == label }) else { return [label] }
        return snapshot.seatsSold(with: seat).map(\.label)
    }

    @discardableResult
    public func undoRemoval() async throws -> Bool {
        guard canUndoRemoval, let undo = removalUndo else { return false }
        actionInFlight = true
        defer { actionInFlight = false }
        var restored: [SeatLayerPickerCartLine] = []
        do {
            // The same standing tickets come back with one hold of their number.
            for line in seatLayerPickerStandingTogether(undo.lines) {
                try await restoreCartLine(line)
                restored += seatLayerPickerStandingLike(line, in: undo.lines)
            }
            clearRemovalUndo()
            return true
        } catch {
            // A tier or quantity command can fail after the label was selected.
            // Remove only the lines restored by this attempt so a retry cannot
            // silently keep a default tier or quantity in the buyer's cart.
            for line in restored.reversed() {
                _ = try? await controller.removeCartLine(label: line.label)
            }
            throw error
        }
    }

    @discardableResult
    public func setTableQuantity(label: String, quantity: Int) async throws -> Bool {
        guard !label.isEmpty, quantity > 0 else { return false }
        guard !controller.saysSalesClosed else {
            throw SeatLayerError.bridge(.init(
                code: "sales_closed",
                message: "ticket sales for this event have ended"
            ))
        }
        try requireCartMutation(
            of: controller.snapshot?.cartLines.filter { $0.label == label } ?? []
        )
        actionInFlight = true
        defer { actionInFlight = false }
        _ = try await controller.setTableQuantity(label: label, quantity: quantity)
        return true
    }

    // MARK: - The card's candidate seat

    /// The buyer tapped a seat that is already theirs.
    ///
    /// A second tap is a question, never a silent removal: the card comes back
    /// over the seat offering to take it out. A retap of a seat that has not
    /// been agreed to yet simply re-opens the add card.
    func acceptRetap(_ seat: SelectedSeat) {
        guard !options.readOnly, controller.isReady else { return }
        // The prompt of a table is asking about it already.
        guard pendingTable?.label != seat.label else { return }
        // The first press is being given back.
        guard !isReturning(seat) else { return }
        let isAnswered = seatLayerPickerIsAnswered(
            seat,
            in: controller.snapshot?.selection ?? [],
            answered: answered
        )
        if isAnswered || !asksAboutNewSeats(in: controller.snapshot) {
            askAboutRemoving(seat)
        } else {
            askAbout(seat)
        }
    }

    /// Put a card over `seat`, asking to add it.
    ///
    /// The seat is already in the runtime's selection — it was tapped — but it
    /// stays out of the cart's count and total until the buyer answers.
    public func askAbout(_ seat: SelectedSeat) {
        rememberCountText()
        candidateSeat = seat
        cardIntent = .add
        if sheetDetent == .open { sheetDetent = .mini }
    }

    /// Put a card over a seat the buyer tapped a second time, asking whether
    /// to take it back out of the cart.
    public func askAboutRemoving(_ seat: SelectedSeat) {
        chosenGuests = nil
        candidateSeat = seat
        cardIntent = .remove
        if sheetDetent == .open { sheetDetent = .mini }
    }

    /// Take the card away without answering it. A candidate the buyer never
    /// agreed to is still selected in the runtime; answering is the chrome's
    /// job, and `cancelPending()` is what removes it.
    public func dismissCandidate() {
        if cardIntent == .remove { chosenGuests = nil }
        candidateSeat = nil
        cardIntent = .add
        if sheetDetent == .mini { sheetDetent = .peek }
    }

    /// A new question gets a picture of its own. The card that is on its way
    /// out keeps the one it has.
    private func startViewOfAskedSeat() {
        // A card that says "Added" is still the card of its seat.
        let seatId = (receipt?.seats.first ?? pendingSeat ?? candidateSeat)?.id
        guard seatId != askedSeatId else { return }
        askedSeatId = seatId
        if seatId != nil { seatViewPicture = SeatLayerPickerSeatViewPicture() }
    }

    // MARK: - The add choreography

    /// The card has gone. Nothing else may move until `chipDidLand()`.
    ///
    /// A layout that draws no ticket never says that it has landed, so the
    /// landing has an end of its own.
    public func beginCartLanding() {
        cartLanding = .cardDismissed
        longestLanding?.cancel()
        longestLanding = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seatLayerPickerLongestLandingMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            self?.endCartLanding()
        }
    }

    /// The chip has arrived in the tray.
    public func chipDidLand() {
        guard cartLanding == .cardDismissed else { return }
        cartLanding = .chipLanded
    }

    /// The landing is over and the map may re-frame.
    public func endCartLanding() {
        longestLanding?.cancel()
        guard cartLanding != nil else { return }
        cartLanding = .mapMayMove
    }

    /// Whether the map is free to move right now.
    public var mapMayMove: Bool {
        cartLanding == nil || cartLanding == .mapMayMove
    }

    /// Let the buyer keep choosing after a checkout handoff came back.
    ///
    /// The handoff is not undone — the hold still belongs to the host — but
    /// the picker stops treating the session as finished, so a seat added
    /// afterwards is counted and the checkout action works again.
    public func resumeAfterCheckout() {
        guard checkoutHandoff != nil else { return }
        resumedAfterCheckout = true
        cartLanding = nil
    }

    /// Record a successful native inspection action without changing selection.
    public func recordSeatViewOpened(_ seat: SelectedSeat) {
        seatViewOpeningSubject.send(seat)
    }

    /// Create or reuse the authoritative hold and deliver it to the host.
    /// Presses that overlap share one delivery; a later press asks the runtime
    /// again, which hands back the hold the host already has, and delivers it
    /// again. If the host rejects the handoff by throwing, the runtime releases
    /// that exact hold and the buyer stays in the picker.
    @discardableResult
    public func checkout(
        using handler: @escaping SeatLayerPickerCheckoutHandler
    ) async throws -> SeatLayerPickerCheckoutHandoff {
        if let checkoutTask { return try await checkoutTask.value }

        let goesAfterRemovals = removalRuns
        let task = Task { @MainActor [weak self, controller, options] in
            if goesAfterRemovals { try await self?.finishRemovals() }
            let handoff = try await controller.checkout(ttlMs: options.normalizedHoldTtlMs)
            // Before the app's own checkout runs, which can empty the cart.
            self?.checkoutCountText = self?.confirmedCountText
            self?.checkoutContinuationSubject.send(handoff)
            self?.handoffInFlight = true
            defer { self?.handoffInFlight = false }
            do {
                try await handler(handoff)
                return handoff
            } catch {
                _ = try? await controller.rejectHandoff(handoff.holdId)
                throw error
            }
        }
        checkoutTask = task
        actionInFlight = true
        defer {
            checkoutTask = nil
            actionInFlight = false
        }
        do {
            let handoff = try await task.value
            checkoutHandoff = handoff
            resumedAfterCheckout = false
            return handoff
        } catch is NothingLeft {
            throw cartLineUnavailable()
        } catch let error as SeatLayerError {
            lastActionError = error
            controller.record(error)
            throw error
        } catch {
            let wrapped = SeatLayerError.transport(error.localizedDescription)
            if let message = seatLayerPickerOwnBuyerMessage(error) {
                controller.lastFailure = (wrapped, .init(buyerMessage: message))
            }
            lastActionError = wrapped
            controller.record(wrapped)
            throw wrapped
        }
    }

    /// What a press on the checkout button does: over an empty cart it opens the
    /// best-seats form, otherwise the checkout starts.
    func press(
        _ button: SeatLayerPickerCheckoutCta,
        using handler: @escaping SeatLayerPickerCheckoutHandler
    ) {
        if button.findsBestSeats {
            sheetDetent = .open
        } else {
            Task { @MainActor in _ = try? await checkout(using: handler) }
        }
    }

    /// Close the picker without touching a hold already handed to the host.
    /// The runtime's `picker.abort` releases picker-owned inventory only.
    public func close(
        using handler: (@MainActor () async -> Void)? = nil
    ) async {
        await close(using: handler, reason: .programmatic)
    }

    public func close(
        using handler: (@MainActor () async -> Void)? = nil,
        reason: SeatLayerPickerCloseReason
    ) async {
        guard !didClose else { return }
        if let closeTask { return await closeTask.value }
        let task = Task { @MainActor [controller] in
            _ = try? await controller.abort()
            await handler?()
        }
        closeTask = task
        await task.value
        closeTask = nil
        guard !didClose else { return }
        didClose = true
        closureSubject.send(reason)
    }

    /// Consume one layer of the shared back ladder. The host close callback is
    /// reached only after cart, confirmation, section, and venue state are gone.
    @discardableResult
    public func back(
        using handler: (@MainActor () async -> Void)? = nil
    ) async -> SeatLayerPickerBackStep {
        await back(using: handler, closeReason: .programmatic)
    }

    @discardableResult
    public func back(
        using handler: (@MainActor () async -> Void)? = nil,
        closeReason: SeatLayerPickerCloseReason
    ) async -> SeatLayerPickerBackStep {
        let step = nextBackStep
        switch step {
        case .prompt:
            await leavePrompt()
        case .cart:
            sheetDetent = .peek
        case .confirmation:
            if askedSuite != nil {
                await backFromSuite()
            } else if candidateSeat != nil, cardIntent == .remove {
                dismissCandidate()
            } else {
                _ = await cancelPending()
            }
        case .section:
            do {
                if controller.snapshot?.map.isList == true {
                    _ = try await controller.overview()
                } else {
                    try await controller.zoomOut()
                }
            } catch let error as SeatLayerError { controller.record(error) }
            catch { controller.record(.transport(error.localizedDescription)) }
        case .venue:
            do {
                if let snapshot = controller.snapshot,
                   let request = SeatLayerPickerImmersive.request(
                       for: .back,
                       snapshot: snapshot
                   ) {
                    _ = try await controller.setBuyerView(
                        request.view,
                        flyToSeatId: request.flyToSeatId,
                        resetView: request.resetView
                    )
                }
            } catch let error as SeatLayerError { controller.record(error) }
            catch { controller.record(.transport(error.localizedDescription)) }
        case .close:
            await close(using: handler, reason: closeReason)
        }
        return step
    }

    /// Out of the form to the suite's card, and out of the card to the map.
    private func backFromSuite() async {
        if controller.suiteFormOpen {
            controller.suiteFormOpen = false
        } else {
            controller.play([.cardCancelled])
            try? await controller.dismissSuiteRequest()
        }
    }

    private func apply(
        _ snapshot: SeatLayerPickerSnapshot?,
        policyChanged: Bool = false
    ) {
        guard let snapshot else {
            runtimeSessionId = nil
            latestRevision = nil
            listedLabels = nil
            returningSeats = []
            answered.removeAll()
            setPendingSeat(nil)
            pendingTable = nil
            checkoutHandoff = nil
            resumedAfterCheckout = false
            selectionFlight = nil
            candidateSeat = nil
            cardIntent = .add
            receipt = nil
            cartLanding = nil
            adoptedHoldSeats = false
            heldTickets = nil
            pendingCount = 0
            forgetCountText()
            clearRemovalUndo()
            didClose = false
            return
        }
        if runtimeSessionId == snapshot.sessionId {
            if !policyChanged, let latestRevision, snapshot.revision < latestRevision { return }
        } else {
            runtimeSessionId = snapshot.sessionId
            listedLabels = nil
            returningSeats = []
            answered.removeAll()
            checkoutHandoff = nil
            resumedAfterCheckout = false
            selectionFlight = nil
            candidateSeat = nil
            cardIntent = .add
            receipt = nil
            cartLanding = nil
            adoptedHoldSeats = false
            heldTickets = nil
            pendingCount = 0
            didClose = false
            forgetCountText()
            clearRemovalUndo()
        }
        latestRevision = snapshot.revision
        rememberCountText()
        latestCountText = snapshot.cartCountText
        leaveAreaWithoutSale(in: snapshot)
        let present = Set(snapshot.selection.compactMap(identity))
        // A hold the session ARRIVES with was agreed to before this picker
        // opened — a resumed session, a hold handed over by the host — so its
        // seats are already answered and no card asks about them. Every seat
        // tapped afterwards is asked about as usual.
        if snapshot.hold.active, !adoptedHoldSeats {
            adoptedHoldSeats = true
            answered.formUnion(present)
            // The cart as it stood when the hold was made. Everything added
            // after this is what the button offers to secure as well.
            heldTickets = Set(snapshot.cartLines.map(seatLayerPickerCartRowIdentity))
        } else if !snapshot.hold.active {
            adoptedHoldSeats = false
            heldTickets = nil
        }
        answered = answered.intersection(present)
        refuseSeats(in: snapshot, had: listedLabels)
        listedLabels = Set(snapshot.selection.map(\.label))
        countPending(in: snapshot)
        if let candidate = candidateSeat,
           let identity = identity(of: candidate),
           !present.contains(identity)
            || (cardIntent == .add && salesClosed(in: snapshot) && !answeringCard) {
            candidateSeat = nil
            cardIntent = .add
        }
        setPendingSeat(nextPending(in: snapshot))
        pendingTable = nextTable(in: snapshot)
        if let undo = removalUndo {
            let present = snapshot.cartLines
            if undo.lines.contains(where: {
                SeatLayerPickerProjections.containsTicket(present, $0)
            }) {
                clearRemovalUndo()
            }
        }
    }

    /// Counts what the buyer has picked since the standing hold was made.
    func countPending(in snapshot: SeatLayerPickerSnapshot?) {
        guard let snapshot, let heldTickets else {
            pendingCount = 0
            return
        }
        // A page that says which lines are on the hold knows better than what the
        // cart was when the hold was first seen.
        let pageSays = snapshot.cartLines.contains { $0.held != nil }
        let returning = Set(returningSeats.map(\.label))
        pendingCount = seatLayerPickerTicketsWithSuitesAsOne(snapshot.cartLines.filter {
            guard !returning.contains($0.label) else { return false }
            return pageSays ? $0.held == false : !heldTickets.contains(seatLayerPickerCartRowIdentity($0))
        })
    }

    /// The answer of a card has come.
    private func endAnswer() {
        answeringCard = false
        actionInFlight = false
        settleClosedSale()
    }

    /// Sales may have closed while an answer was on its way: a question that is
    /// open still can't be answered any more.
    func settleClosedSale() {
        guard let snapshot = controller.snapshot, salesClosed(in: snapshot) else { return }
        apply(snapshot, policyChanged: true)
    }

    private func nextPending(in snapshot: SeatLayerPickerSnapshot?) -> SelectedSeat? {
        // A live hold no longer silences the card. Seats the hold ARRIVED with
        // are adopted as answered above; a seat tapped afterwards is a new
        // question, and a hold owned by the host is the only one the buyer
        // cannot add to.
        guard let snapshot, !options.readOnly, asksAboutNewSeats(in: snapshot),
              !salesClosed(in: snapshot) || answeringCard else { return nil }
        return seatLayerPickerNextQuestion(
            in: snapshot.selection.filter { !isReturning($0) },
            answered: answered,
            together: snapshot.together,
            tables: tableAsker == .card
        )
    }

    /// Whether a card asks about a seat before it is in the cart.
    private func asksAboutNewSeats(in snapshot: SeatLayerPickerSnapshot?) -> Bool {
        options.confirmSelection
            && (snapshot?.hold.active != true || snapshot?.hold.owner != "host")
    }

    private func nextTable(in snapshot: SeatLayerPickerSnapshot?) -> SelectedSeat? {
        guard let snapshot,
              !options.readOnly,
              // Without the seat card's question the prompt still has to ask: a
              // table is nothing to buy before its guests are known.
              tableAsker != .card || !options.confirmSelection,
              !snapshot.hold.active || snapshot.hold.owner != "host",
              !salesClosed(in: snapshot) || answeringCard || answeringPrompt else { return nil }
        return snapshot.selection.reversed().first {
            seatLayerPickerAsksForParty($0) && !isAnswered($0) && !isReturning($0)
        }
    }

    /// Says which card asks for the guests of a table, and hands the question
    /// that is open to that one.
    func letTablesBeAsked(by asker: SeatLayerPickerTableAsker) {
        guard tableAsker != asker else { return }
        tableAsker = asker
        setPendingSeat(nextPending(in: controller.snapshot))
        pendingTable = nextTable(in: controller.snapshot)
    }

    /// The same for a layout that has not been drawn yet, where no question has to
    /// change hands for it. It changes nothing on the screen, so a view may say it
    /// while it is drawn.
    func startTables(askedBy asker: SeatLayerPickerTableAsker) {
        guard tableAsker == .undecided, asker != .card || pendingTable == nil else { return }
        tableAsker = asker
    }

    /// Whether the buyer has answered for `seat`, and has it in the cart.
    func isAnswered(_ seat: SelectedSeat) -> Bool {
        identity(of: seat).map { answered.contains($0) } ?? true
    }

    /// Whether the press on `seat` is being given back.
    private func isReturning(_ seat: SelectedSeat) -> Bool {
        returningSeats.contains { $0.label == seat.label }
    }

    /// Counts `seats` as answered for, without a word to the app.
    func agree(to seats: [SelectedSeat]) {
        answered.formUnion(seats.compactMap(identity))
    }

    private func identity(of seat: SelectedSeat) -> String? {
        SeatLayerPickerProjections.seatIdentity(seat)
    }

    /// The buyer said yes to `seat`, and with it to the suite it stands for, or
    /// to every seat its card asks about.
    private func markAnswered(_ seat: SelectedSeat) {
        let seats = seatLayerPickerSeats(with: seat, in: controller.snapshot?.selection ?? [])
            + seatsAskedAbout(with: seat)
        answered.formUnion(seats.compactMap(identity))
    }

    /// Keeps the page's count of the cart as it stands before a question opens.
    /// Called while the state of the question is still the one before.
    private func rememberCountText() {
        if unansweredSeats.isEmpty { countTextBeforeQuestion = latestCountText }
    }

    private func forgetCountText() {
        latestCountText = nil
        countTextBeforeQuestion = nil
        checkoutCountText = nil
    }

    /// Marks a seat Cancel just deselected as answered only while the snapshot
    /// in hand still lists it, so that stale snapshot does not ask about it
    /// again. The reply to the deselection can carry the snapshot that drops
    /// the seat, and `apply` has then already pruned `answered`; marking it
    /// after that would outlive the removal, and the next tap on the same seat
    /// would read as answered and join the cart with no card.
    private func settleDeselected(_ seat: SelectedSeat) {
        let listed = Set((controller.snapshot?.selection ?? []).compactMap(identity))
        let given = seatLayerPickerSeats(with: seat, in: controller.snapshot?.selection ?? [])
        answered.formUnion(listed.intersection(given.compactMap(identity)))
    }

    private func setPendingSeat(_ next: SelectedSeat?) {
        let previousIdentity = pendingSeat.flatMap(identity)
        let nextIdentity = next.flatMap(identity)
        if previousIdentity != nextIdentity {
            forgetAskedSeats()
            chosenGuests = nil
        }
        pendingSeat = next
        guard let next else {
            pendingTierId = nil
            return
        }
        pendingTierId = next.suite != nil ? next.tierId : SeatLayerPickerTiering.resolvedTierId(
            for: next,
            preferred: previousIdentity == nextIdentity ? pendingTierId : nil
        )
    }

    /// Sends the ticket from the card to the cart. `label` is what it says
    /// where it stands for more than `seat`.
    func publishSelectionFlight(for seat: SelectedSeat, label: String? = nil) {
        selectionFlight = .init(
            seatId: seat.id,
            label: label ?? seat.suite?.name ?? seat.buyerFacingLabel,
            categoryKey: seat.categoryKey
        )
    }

    private func confirmedSeat(
        _ pending: SelectedSeat,
        preferredTierId: String?
    ) -> SelectedSeat {
        if let current = controller.snapshot?.selection.first(where: {
            identity(of: $0) == identity(of: pending)
        }) {
            return current
        }
        var confirmed = pending
        let quote = SeatLayerPickerTiering.quote(
            for: pending,
            preferred: preferredTierId,
            fallbackCurrency: controller.snapshot?.currency
        )
        confirmed.tierId = quote?.tierId
        confirmed.price = quote?.amount ?? confirmed.price
        confirmed.currency = quote?.currency ?? confirmed.currency
        return confirmed
    }

    private func currentSessionId() throws -> String {
        guard let sessionId = controller.snapshot?.sessionId else {
            throw SeatLayerError.bridge(.init(code: "not_ready", message: "the picker has no active session"))
        }
        return sessionId
    }

    private func restoreCartLine(_ line: SeatLayerPickerCartLine) async throws {
        if line.objectType == "ga" {
            if let tierId = line.tierId {
                _ = try await controller.holdGeneralAdmission(
                    areaId: line.objectId,
                    quantity: max(1, line.quantity),
                    tierId: .some(tierId),
                    ttlMs: options.normalizedHoldTtlMs
                )
            } else {
                _ = try await controller.holdGeneralAdmission(
                    areaId: line.objectId,
                    quantity: max(1, line.quantity),
                    ttlMs: options.normalizedHoldTtlMs
                )
            }
            return
        }

        _ = try await controller.selectObjects([line.label])
        // One label chooses the whole suite, at its own price.
        guard line.suite == nil else { return }
        do {
            if line.objectType == "table", line.quantity > 0 {
                _ = try await controller.setTableQuantity(
                    label: line.label,
                    quantity: line.quantity,
                    ttlMs: options.normalizedHoldTtlMs
                )
            }
            guard let tierId = line.tierId else { return }
            let selectedSeatId = controller.snapshot?.selection.first(where: {
                $0.label == line.label || $0.id == line.seatId
            })?.id ?? line.seatId
            guard let selectedSeatId, !selectedSeatId.isEmpty else {
                throw cartLineUnavailable()
            }
            _ = try await controller.setSeatTier(seatId: selectedSeatId, tierId: tierId)
        } catch {
            _ = try? await controller.removeCartLine(label: line.label)
            throw error
        }
    }

    /// - Parameters:
    ///   - lines: what is to change. A ticket chosen since the hold was made is
    ///     not on it, and stays the buyer's to change also where the app owns
    ///     that hold.
    ///   - afterRemovals: whether it may wait for tickets that are on their way out.
    private func requireCartMutation(
        of lines: [SeatLayerPickerCartLine],
        afterRemovals: Bool = false
    ) throws {
        if actionInFlight, !(afterRemovals && removalRuns) {
            throw SeatLayerError.bridge(.init(code: "busy", message: "a picker action is already in progress"))
        }
        guard controller.isReady else {
            throw SeatLayerError.bridge(.init(code: "not_ready", message: "the picker is not ready"))
        }
        guard !options.readOnly else {
            throw SeatLayerError.bridge(.init(code: "read_only", message: "the picker is read-only"))
        }
        if let hold = controller.snapshot?.hold, hold.active, hold.owner != "picker",
           lines.isEmpty || lines.contains(where: { $0.held != false }) {
            throw SeatLayerError.bridge(.init(
                code: "hold_owned_by_host",
                message: "the active hold belongs to the host"
            ))
        }
    }

    private func cartLineUnavailable() -> SeatLayerError {
        SeatLayerError.bridge(.init(
            code: "cart_line_unavailable",
            message: "the cart line is no longer available"
        ))
    }

    private func beginRemovalUndo(
        lines: [SeatLayerPickerCartLine],
        sessionId: String
    ) {
        guard !lines.isEmpty else { return }
        removalUndoExpiryTask?.cancel()
        let undo = SeatLayerPickerRemovalUndo(
            sessionId: sessionId,
            lines: lines,
            expiresAt: Date().addingTimeInterval(
                Double(SeatLayerPickerMotionTokens.undoWindowMilliseconds) / 1_000
            )
        )
        removalUndo = undo
        removalUndoExpiryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(
                nanoseconds: UInt64(SeatLayerPickerMotionTokens.undoWindowMilliseconds) * 1_000_000
            )
            guard !Task.isCancelled, self?.removalUndo?.id == undo.id else { return }
            self?.clearRemovalUndo()
        }
    }

    private func clearRemovalUndo() {
        removalUndoExpiryTask?.cancel()
        removalUndoExpiryTask = nil
        removalUndo = nil
    }
}
#endif
