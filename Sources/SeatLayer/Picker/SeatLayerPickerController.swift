import Combine
import Foundation

protocol SeatLayerPickerCommandTransport: Sendable {
    func command(_ name: String, payload: JSONValue?) async throws -> JSONValue
}

extension BridgeClient: SeatLayerPickerCommandTransport {}

/// Lifecycle of one protocol-2 picker runtime.
public enum SeatLayerPickerPhase: Sendable, Equatable {
    case idle
    case loading
    case ready(ReadyInfo)
    case failed(SeatLayerError)
    case destroyed
}

/// Headless protocol-2 picker API.
///
/// Observe `snapshot` to render custom SwiftUI or UIKit chrome, then call these
/// semantic actions instead of sending bridge envelopes yourself. Mutations are
/// serialized so two taps cannot reorder inventory operations.
@MainActor
public final class SeatLayerPickerController: ObservableObject {
    @Published public internal(set) var phase: SeatLayerPickerPhase = .idle
    @Published public internal(set) var snapshot: SeatLayerPickerSnapshot?
    @Published public internal(set) var seatView: SeatLayerSeatView?
    @Published public internal(set) var lastError: SeatLayerError?
    /// The action the last failed command asked for, beside its error, so the
    /// buyer's sentence can name what was refused.
    var lastFailure: (error: SeatLayerError, failure: SeatLayerPickerActionFailure)?
    @Published public internal(set) var availabilityOutcome: SeatLayerPickerAvailabilityOutcome?
    @Published public internal(set) var holdLapse: SeatLayerPickerHoldLapse?
    @Published public internal(set) var generalAdmissionCandidate: GAArea? {
        didSet { if generalAdmissionCandidate?.id != oldValue?.id { chosenPlaces = nil } }
    }
    /// What the buyer has set on the card of that area. The card is drawn anew
    /// where the layout changes, and goes on from here.
    var chosenPlaces: SeatLayerPickerChosenPlaces?
    /// The suite without a price that the buyer has pressed, whose card is up,
    /// or nil.
    ///
    /// Set where `SeatLayerPickerOptions.suiteRequests` is on. Nil again after
    /// `dismissSuiteRequest()`, after a press on another place, and on a new
    /// page.
    @Published public internal(set) var suiteRequest: SeatLayerPickerSuiteRequest?
    /// Whether the form of `suiteRequest` is over the picker.
    @Published var suiteFormOpen = false
    /// What was typed for `suiteRequest`, replaced with the suite.
    @Published var suiteForm = SeatLayerPickerSuiteForm()
    /// The suites given back whose answer is still on its way.
    var suitesBeingLeft: Set<String> = []
    /// False on a map that is only looked at.
    var takesSuiteAsks = true
    /// The code the venue failed to draw under, or nil while it is drawable.
    ///
    /// A chart that will not load is not a handshake that failed: the runtime
    /// comes up, answers, and reports the failure as a trace, leaving the
    /// picker ready over an empty map. Native chrome reads this so a buyer
    /// gets the error surface and its Retry rather than a blank venue.
    @Published public internal(set) var chartLoadFailure: String?
    /// False until the first viewport-inset report settles with the runtime
    /// ready.
    ///
    /// The first snapshot arrives before the renderer has been told what the
    /// native chrome covers, so a map revealed on that snapshot alone is drawn
    /// once and re-fitted a frame later — which a buyer reads as the screen
    /// loading twice. Presentation only: nothing waits on it, and the picker
    /// is fully ready and callable while it is still false.
    @Published public internal(set) var mapFramed = false
    /// Whether the venue's own blocks stand on the page while it builds the map.
    ///
    /// Only where `SeatLayerPickerMap(showVenueWhileLoading:)` asks for them, and
    /// on a page with `venue-sketch-v1`. Take the cover off your own loading
    /// picture then; `SeatLayerPickerLoadingView` gives way by itself.
    @Published public internal(set) var venueShown = false
    /// Why the buyer's access to the event will not do, or nil while it will.
    ///
    /// The ready-made picker's access panel stands while this is set. An access
    /// panel of your own reads it, and calls `refreshAccess()` or `retry()`. Nil
    /// again once either of them worked, and on a new page.
    @Published public internal(set) var accessPanelReason: SeatLayerPickerAccessPanelReason?
    /// How often `retry()` has loaded the page again.
    @Published var retries = 0

    /// Non-replaying stream of advertised runtime chart-load attempts.
    public var chartLoads: AnyPublisher<SeatLayerChartLoad, Never> {
        chartLoadSubject.eraseToAnyPublisher()
    }

    /// Fires once per sale, with the handoff the page said is booked after
    /// `markBooked`. Take the sale from your own server, never from here.
    public var bookings: AnyPublisher<SeatLayerPickerCheckoutHandoff, Never> {
        bookingSubject.eraseToAnyPublisher()
    }

    /// Whether the open page can be told that a hold is booked.
    public var supportsMarkBooked: Bool {
        supports(capability: "hold-mark-booked-v1", command: "picker.markBooked")
    }

    /// Whether the open page takes the app's prices (`host-pricing-v1`).
    public var supportsHostPricing: Bool {
        supports(capability: seatLayerHostPricingCapability, command: "picker.setPricing")
    }

    /// Non-replaying signal for an explicitly expired hold. Deliberate hold
    /// release does not publish here.
    public var holdExpirations: AnyPublisher<Void, Never> {
        holdExpirationSubject.eraseToAnyPublisher()
    }

    /// De-duplicated validity values from either the optional event or the
    /// next authoritative snapshot, whichever arrives first.
    public var selectionValidityChanges: AnyPublisher<SelectionValidity, Never> {
        selectionValiditySubject.eraseToAnyPublisher()
    }

    public var accessExpirations: AnyPublisher<BuyerAccessExpiredEvent, Never> {
        accessExpirationSubject.eraseToAnyPublisher()
    }

    public var accessUnavailability: AnyPublisher<BuyerAccessUnavailableEvent, Never> {
        accessUnavailableSubject.eraseToAnyPublisher()
    }

    /// The buyer tapped a seat that is already in their selection.
    ///
    /// The runtime does not remove it: a second tap is a question, and the
    /// native card answers it. Chrome that draws no card can ignore this
    /// entirely and the seat stays selected, exactly as before.
    public var seatRetaps: AnyPublisher<SelectedSeat, Never> {
        seatRetapSubject.eraseToAnyPublisher()
    }

    public var selectedObjectUnavailability: AnyPublisher<SelectedObjectUnavailableEvent, Never> {
        selectedObjectUnavailableSubject.eraseToAnyPublisher()
    }

    public private(set) var bundleInfo: BundleInfo?

    /// The page's line to the server, or nil while the page has said nothing
    /// (a page without `connection-state-v1` never does).
    @Published public internal(set) var connection: SeatLayerConnectionState?
    /// What the picker's connection status says now.
    @Published public internal(set) var connectionShown: SeatLayerConnectionShown = .none
    lazy var connectionWatch: SeatLayerConnectionWatch = makeConnectionWatch()

    /// What the event's waiting line says, for the views that draw it. Its own
    /// observable: it can change every second.
    public let waitingLine = SeatLayerPickerWaitingLine()
    /// Whether a press to join the line waits for its answer.
    @Published public internal(set) var joiningLine = false
    /// The parts of the line the rest of the picker is laid out by.
    @Published var lineShape = SeatLayerPickerLineShape()
    /// The page has its buttons over the map up, for a screen reader.
    @Published var mapButtonsUp = false

    /// The 3D touch mode the picker was started with. The Rotate / Move
    /// control is drawn only for `.classic`: with the map's gestures the
    /// fingers already move and turn the venue.
    public internal(set) var touchNavigation3D: SeatLayer3DTouchNavigation?

    /// The hold the app started the picker on (`SeatLayerPickerOptions.initialHoldId`).
    var initialHoldId: String?
    /// The last checkout handoff, until the page says it is booked.
    var lastHandoff: SeatLayerPickerCheckoutHandoff?
    /// The hold of the last checkout handoff.
    var lastHandoffHoldId: String? {
        get { lastHandoff?.holdId ?? lastHandoffHoldIdOverride }
        set { lastHandoffHoldIdOverride = newValue }
    }
    private var lastHandoffHoldIdOverride: String?
    /// The hold a replaced page is asked to take up once it is ready.
    var holdToResumeAfterReload: String?
    /// The last theme the app asked for, sent again to a replaced page.
    var themeRequest: (mode: SeatLayerPickerThemeMode?, mapTheme: SeatLayerPickerMapTheme?)?
    /// True from a page ending, or being loaded again, until the one in its
    /// place is ready.
    var replacingPage = false
    /// The map that shows this controller's page. `retry()` asks it for a new one.
    weak var pageHost: (any SeatLayerPickerPageHost)?
    /// Whether the open page has been ready.
    var pageWasReady = false
    /// Whether the next page starts without the app's initial hold: an earlier
    /// page took it up, and it may be gone by now.
    var initialHoldSpent = false

    public var isReady: Bool {
        if case .ready = phase { return true }
        return false
    }

    public var supportsFloorStack: Bool {
        supports(capability: "floor-stack-v1", command: "picker.setFloor")
    }

    public var supportsViewportInsets: Bool {
        supports(capability: "viewport-insets-v1", command: "picker.setViewportInsets")
    }

    public var supportsVenue3D: Bool {
        supports(capability: "venue-3d-v1", command: "picker.setBuyerView")
    }

    /// Whether the page has the seats as a list too: `setBuyerView("list")`.
    public var supportsSeatList: Bool {
        supports(capability: "seat-list-v1", command: "picker.setBuyerView")
    }

    public var supportsSeatView: Bool {
        supports(capability: "seat-view-v1", command: "picker.openSeatView")
    }

    public var supportsNativeSeatViewChrome: Bool {
        bundleInfo?.supports(capability: "native-seat-view-chrome-v1") == true
            && bundleInfo?.events.contains("seatView.changed") == true
    }

    public var supportsAvailabilityRefresh: Bool {
        supports(capability: "availability-refresh-v1", command: "picker.refreshAvailability")
    }

    public var supportsHoldSelection: Bool {
        supports(capability: "hold-selection-v1", command: "picker.holdSelection")
    }

    let snapshots = SeatLayerPickerSnapshotStore()
    let revisionWaitNanoseconds: UInt64
    var transport: (any SeatLayerPickerCommandTransport)?
    var actionTail: Task<Void, Never>?
    var checkoutFlight: (id: UUID, task: Task<SeatLayerPickerCheckoutHandoff, Error>)?
    var availabilityRefreshFlight: Task<SeatLayerPickerLifecycleResult?, Never>?
    let chartLoadSubject = PassthroughSubject<SeatLayerChartLoad, Never>()
    var chartLoadStartedAtMs: Double?
    var chartLoadTapToReadyMs: Int?
    var chartLoadReady: ReadyInfo?
    var pendingSuccessfulChartLoads: [SeatLayerChartLoadTrace] = []
    let holdExpirationSubject = PassthroughSubject<Void, Never>()
    let bookingSubject = PassthroughSubject<SeatLayerPickerCheckoutHandoff, Never>()
    let selectionValiditySubject = PassthroughSubject<SelectionValidity, Never>()
    let accessExpirationSubject = PassthroughSubject<BuyerAccessExpiredEvent, Never>()
    let accessUnavailableSubject = PassthroughSubject<BuyerAccessUnavailableEvent, Never>()
    let selectedObjectUnavailableSubject = PassthroughSubject<SelectedObjectUnavailableEvent, Never>()
    let seatRetapSubject = PassthroughSubject<SelectedSeat, Never>()
    /// A standing area that has just been pressed, once it is the candidate.
    let areaPressSubject = PassthroughSubject<GAArea, Never>()
    /// How many commands are choosing seats. What comes into the selection
    /// meanwhile is their choice, and no press.
    private var commandsChoosing = 0
    var appIsChoosing: Bool { commandsChoosing > 0 }
    let noticeSubject = PassthroughSubject<SeatLayerPickerNotice, Never>()
    let selectionLimitSubject = PassthroughSubject<Int, Never>()
    /// Where the focused seat is on screen, every camera frame (`seat-focus-point-v1`).
    let focusPoint = SeatLayerPickerFocusPoint()
    var lastPublishedSelectionValidity: SelectionValidity?
    var hapticPolicy = SeatLayerPickerHaptics.initialState
    var hapticsEnabled = false
    var hapticAdapter: (any SeatLayerPickerHapticAdapter)?
    var runtimeOwner: UUID?
    var runtimeGeneration: UInt64 = 0

    public init() {
        revisionWaitNanoseconds = 2_000_000_000
    }

    init(
        transport: any SeatLayerPickerCommandTransport,
        bundleInfo: BundleInfo,
        revisionWaitNanoseconds: UInt64 = 2_000_000_000
    ) {
        self.transport = transport
        self.bundleInfo = bundleInfo
        self.revisionWaitNanoseconds = revisionWaitNanoseconds
        self.phase = .loading
    }

    public func supports(capability: String) -> Bool {
        bundleInfo?.supports(capability: capability) == true
    }

    public func supports(command: String) -> Bool {
        bundleInfo?.supports(command: command) == true
    }

    public func supports(event: String) -> Bool {
        bundleInfo?.events.contains(event) == true
    }

    /// Configure optional native feedback without placing a haptic choice in
    /// the renderer configuration. State continues tracking while disabled so
    /// enabling feedback never replays earlier buyer actions.
    public func configureHaptics(
        enabled: Bool,
        adapter: (any SeatLayerPickerHapticAdapter)?
    ) {
        hapticsEnabled = enabled
        hapticAdapter = adapter
    }

    /// Dismiss the current inline command error without changing picker state.
    public func dismissError() {
        lastError = nil
    }

    // MARK: - Snapshot and selection

    @discardableResult
    public func synchronize() async throws -> SeatLayerPickerSnapshot? {
        try await mutation("picker.getSnapshot")
    }

    @discardableResult
    public func selectObjects(_ objects: [String]) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(objects, named: "objects")
        commandsChoosing += 1
        defer { commandsChoosing -= 1 }
        return try await mutation("picker.selectObjects", [
            "objects": .array(objects.map(JSONValue.string)),
        ])
    }

    @discardableResult
    public func deselectObjects(_ objects: [String]) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(objects, named: "objects")
        return try await mutation("picker.deselectObjects", [
            "objects": .array(objects.map(JSONValue.string)),
        ])
    }

    @discardableResult
    public func clearSelection() async throws -> SeatLayerPickerSnapshot? {
        try await mutation("picker.clearSelection")
    }

    @discardableResult
    public func selectCategories(_ categoryKeys: [String]) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(categoryKeys, named: "categoryKeys")
        commandsChoosing += 1
        defer { commandsChoosing -= 1 }
        return try await mutation("picker.selectCategories", [
            "categoryKeys": .array(categoryKeys.map(JSONValue.string)),
        ])
    }

    @discardableResult
    public func deselectCategories(_ categoryKeys: [String]) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(categoryKeys, named: "categoryKeys")
        return try await mutation("picker.deselectCategories", [
            "categoryKeys": .array(categoryKeys.map(JSONValue.string)),
        ])
    }

    @discardableResult
    public func setSeatTier(seatId: String, tierId: String?) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(seatId, named: "seatId")
        if let tierId { try validateNonEmpty(tierId, named: "tierId") }
        return try await mutation("picker.setSeatTier", [
            "seatId": .string(seatId),
            "tierId": tierId.map(JSONValue.string) ?? .null,
        ])
    }

    /// Takes one line off the cart, by its label.
    @discardableResult
    public func removeObject(_ label: String) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(label, named: "label")
        return try await mutation("picker.removeCartLine", ["label": .string(label)])
    }

    @available(*, deprecated, renamed: "removeObject(_:)")
    @discardableResult
    public func removeCartLine(label: String) async throws -> SeatLayerPickerSnapshot? {
        try await removeObject(label)
    }

    /// Takes several lines off the cart: with one command where the page has
    /// `cart-lines-remove-v1`, and with one after the other where it has not.
    ///
    /// The first refusal ends it. The lines taken off before it stay off.
    @discardableResult
    public func removeCartLines(_ labels: [String]) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(labels, named: "labels")
        if labels.count > 1, removesCartLinesAtOnce {
            return try await mutation("picker.removeCartLine", [
                "labels": .array(labels.map(JSONValue.string)),
            ])
        }
        var latest = snapshot
        for label in labels { latest = try await removeObject(label) }
        return latest
    }

    /// Whether one command takes several lines off the cart.
    var removesCartLinesAtOnce: Bool {
        supports(capability: "cart-lines-remove-v1", command: "picker.removeCartLine")
    }

    @discardableResult
    public func setTableQuantity(
        label: String,
        quantity: Int,
        ttlMs: Int? = nil
    ) async throws -> SeatLayerPickerSnapshot? {
        try validateNonEmpty(label, named: "label")
        try validatePositive(quantity, named: "quantity")
        if let ttlMs { try validatePositive(ttlMs, named: "ttlMs") }
        return try await mutation("picker.setTableQuantity", .object(compacting: [
            "label": .string(label),
            "quantity": .int(quantity),
            "ttlMs": ttlMs.map(JSONValue.int),
        ]))
    }

    @discardableResult
    public func setSelectableObjects(_ objects: [String]?) async throws -> SeatLayerPickerSnapshot? {
        if let objects { try validateNonEmpty(objects, named: "objects") }
        return try await mutation("picker.setSelectableObjects", [
            "objects": objects.map { .array($0.map(JSONValue.string)) } ?? .null,
        ])
    }

    @discardableResult
    public func setMaxSelection(_ maximum: Int) async throws -> SeatLayerPickerSnapshot? {
        try validatePositive(maximum, named: "maxSelection")
        return try await mutation("picker.setMaxSelection", ["maxSelection": .int(maximum)])
    }

    // MARK: - Runtime integration

    func beginLoading(
        startedAtMilliseconds: Double? = nil,
        owner: UUID? = nil
    ) {
        runtimeOwner = owner
        runtimeGeneration &+= 1
        actionTail?.cancel()
        actionTail = nil
        checkoutFlight?.task.cancel()
        checkoutFlight = nil
        availabilityRefreshFlight?.cancel()
        availabilityRefreshFlight = nil
        snapshots.clear()
        hear(line: nil)
        joiningLine = false
        snapshot = nil
        seatView = nil
        lastError = nil
        availabilityOutcome = nil
        holdLapse = nil
        generalAdmissionCandidate = nil
        accessPanelReason = nil
        pageWasReady = false
        forgetSuites()
        mapFramed = false
        venueShown = false
        hapticPolicy = SeatLayerPickerHaptics.initialState
        chartLoadStartedAtMs = startedAtMilliseconds ?? Self.monotonicMilliseconds()
        chartLoadTapToReadyMs = nil
        chartLoadReady = nil
        pendingSuccessfulChartLoads.removeAll(keepingCapacity: false)
        chartLoadFailure = nil
        lastPublishedSelectionValidity = nil
        connectionWatch.reset()
        bundleInfo = nil
        transport = nil
        phase = .loading
    }

    func connect(
        transport: any SeatLayerPickerCommandTransport,
        bundleInfo: BundleInfo,
        owner: UUID? = nil
    ) {
        guard acceptsRuntimeOwner(owner) else { return }
        self.transport = transport
        self.bundleInfo = bundleInfo
    }

    func markReady(
        _ info: ReadyInfo,
        payload: JSONValue?,
        readyAtMilliseconds: Double? = nil,
        owner: UUID? = nil
    ) {
        guard acceptsRuntimeOwner(owner) else { return }
        if let candidate = decodeSeatLayerPickerSnapshot(payload?["snapshot"] ?? payload) {
            accept(snapshot: candidate, owner: owner)
        }
        phase = .ready(info)
        pageWasReady = true
        let theme = replacingPage ? themeRequest : nil
        replacingPage = false
        let holdId = holdToResumeAfterReload
        holdToResumeAfterReload = nil
        if theme != nil || holdId != nil {
            Task { @MainActor [weak self] in
                if let theme {
                    try? await self?.setThemeMode(theme.mode, mapTheme: theme.mapTheme)
                }
                if let holdId { _ = try? await self?.resumeHold(holdId) }
            }
        }
        if chartLoadReady == nil, let started = chartLoadStartedAtMs {
            let finished = readyAtMilliseconds ?? Self.monotonicMilliseconds()
            if finished.isFinite, finished >= started {
                chartLoadTapToReadyMs = Int((finished - started).rounded())
            }
            chartLoadReady = info
        }
        if !pendingSuccessfulChartLoads.isEmpty {
            let traces = pendingSuccessfulChartLoads
            pendingSuccessfulChartLoads.removeAll(keepingCapacity: false)
            for trace in traces { publish(chartLoad: trace) }
        }
    }

    func accept(snapshot value: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        guard let decoded = decodeSeatLayerPickerSnapshot(value) else { return }
        accept(snapshot: decoded, owner: owner)
    }

    func accept(snapshot candidate: SeatLayerPickerSnapshot, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        guard snapshots.apply(candidate) else { return }
        // Before the snapshot itself: what a snapshot says about the event is
        // read together with what the line says.
        acceptLine(of: candidate)
        makeRoomInSuiteRequest(for: candidate)
        snapshot = candidate
        connectionWatch.seatsRead()
        publishSelectionValidity(candidate.selectionValidity)
        if candidate.hold.active { holdLapse = nil }
        applyHaptics(for: SeatLayerPickerHapticSnapshot(candidate))
    }

    /// The page has drawn the venue's blocks and is still building the map.
    func acceptVenueShown(owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        venueShown = true
    }

    func accept(seatView value: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        guard supportsNativeSeatViewChrome else { return }
        seatView = decodeSeatLayerSeatView(value)
    }

    func accept(chartLoad payload: JSONValue?, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        guard supports(capability: "chart-load-trace-v1"),
              supports(event: "telemetry.chartLoad"),
              let trace = decodeSeatLayerChartLoadEvent(payload) else { return }
        // The hosted runtime reports a completed render immediately before
        // sys.ready. Hold only successful traces for that final native timing
        // edge; failures must remain observable even when ready never arrives.
        // A later attempt that works is the venue arriving, so the surface the
        // failure raised comes down with it.
        chartLoadFailure = seatLayerPickerChartLoadFailureCode(trace)
        if trace.succeeded, chartLoadReady == nil {
            if pendingSuccessfulChartLoads.count == 4 {
                pendingSuccessfulChartLoads.removeFirst()
            }
            pendingSuccessfulChartLoads.append(trace)
            return
        }
        publish(chartLoad: trace)
    }

    func publish(chartLoad trace: SeatLayerChartLoadTrace) {
        chartLoadSubject.send(SeatLayerChartLoad(
            trace: trace,
            tapToReadyMs: chartLoadTapToReadyMs,
            ready: chartLoadReady
        ))
    }

    func acceptHoldExpired(owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        guard supports(event: "hold.expired") else { return }
        reportHoldExpired()
    }

    func accept(selectionValidity value: SelectionValidity, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        publishSelectionValidity(value)
    }

    func accept(accessExpired event: BuyerAccessExpiredEvent, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        if let reason = SeatLayerPickerAccessPanelReason(event) { accessPanelReason = reason }
        accessExpirationSubject.send(event)
    }

    func accept(accessUnavailable event: BuyerAccessUnavailableEvent, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        accessPanelReason = SeatLayerPickerAccessPanelReason(event)
        accessUnavailableSubject.send(event)
    }

    func accept(
        selectedObjectsUnavailable event: SelectedObjectUnavailableEvent,
        owner: UUID? = nil
    ) {
        guard acceptsRuntimeOwner(owner) else { return }
        selectedObjectUnavailableSubject.send(event)
    }

    func accept(seatRetap seat: SelectedSeat, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        leaveSuiteRequest()
        seatRetapSubject.send(seat)
    }

    func accept(generalAdmissionCandidate area: GAArea, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        guard isReady else { return }
        leaveSuiteRequest()
        generalAdmissionCandidate = area
        areaPressSubject.send(area)
    }

    public func dismissGeneralAdmissionCandidate() {
        generalAdmissionCandidate = nil
    }

    func fail(_ error: SeatLayerError, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        lastError = error
        forgetSuites()
        phase = .failed(error)
    }

    /// The action `error` answered, when the picker sent it.
    func failure(for error: SeatLayerError) -> SeatLayerPickerActionFailure? {
        guard let lastFailure, lastFailure.error == error else { return nil }
        return lastFailure.failure
    }

    func record(_ error: SeatLayerError, owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        // A command the picker sent while a page is being replaced is refused
        // as not ready; the replacement catches up on its own.
        if replacingPage, case .bridge(let payload) = error,
           payload.code == BridgeErrorCode.notReady {
            return
        }
        lastError = error
    }

    nonisolated static func monotonicMilliseconds() -> Double {
        ProcessInfo.processInfo.systemUptime * 1_000
    }

    /// The system ended the page. Remembers the hold the replacement is asked
    /// to take up: the one handed to the app's checkout, else the app's
    /// initial hold. A hold the page still kept for itself is not known here
    /// and ends with the page.
    func pageLost() {
        initialHoldSpent = true
        if snapshot?.hold.active != true { holdToResumeAfterReload = nil }
        leavePage()
    }

    /// The page is gone or given up, and another takes its place.
    func leavePage() {
        replacingPage = true
        if snapshot?.hold.active == true {
            holdToResumeAfterReload = lastHandoffHoldId ?? initialHoldId
        }
        // Nothing can reach the page until its replacement is ready, so the
        // picker stops reporting ready: a return to the foreground before the
        // reload must not send its refresh to the closed page.
        transport = nil
        forgetSuites()
        venueShown = false
        phase = .loading
    }

    func markDestroyed(owner: UUID? = nil) {
        guard acceptsRuntimeOwner(owner) else { return }
        holdToResumeAfterReload = nil
        replacingPage = false
        accessPanelReason = nil
        runtimeGeneration &+= 1
        runtimeOwner = nil
        actionTail?.cancel()
        actionTail = nil
        checkoutFlight?.task.cancel()
        checkoutFlight = nil
        availabilityRefreshFlight?.cancel()
        availabilityRefreshFlight = nil
        transport = nil
        hear(line: nil)
        joiningLine = false
        seatView = nil
        availabilityOutcome = nil
        holdLapse = nil
        generalAdmissionCandidate = nil
        forgetSuites()
        mapFramed = false
        venueShown = false
        mapButtonsUp = false
        hapticPolicy = SeatLayerPickerHaptics.initialState
        lastPublishedSelectionValidity = nil
        connectionWatch.reset()
        phase = .destroyed
    }

}
