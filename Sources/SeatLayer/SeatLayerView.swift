#if canImport(UIKit)
import UIKit
import WebKit

/// A seat map.
///
/// Hosts a `WKWebView` running the immutable, version-pinned SeatLayer mobile
/// page, performs the
/// bridge handshake, and exposes the chart as async Swift methods.
///
/// ## Known constraint (v0.1)
///
/// The map must be a FIXED-HEIGHT or full-screen box. Do not place it inside a
/// `UIScrollView` / `List` / `ScrollView`. The canvas consumes pan and pinch to
/// drive its own zoom, so an enclosing scroll view and the map fight over every
/// gesture and neither behaves. Give it a definite frame and let the map own the
/// space it occupies.
@MainActor
public final class SeatLayerView: UIView {

    /// The `WKScriptMessageHandler` name the web bundle probes for
    /// (`window.webkit.messageHandlers.seatlayer`).
    static let messageHandlerName = "seatlayer"

    public weak var delegate: SeatLayerViewDelegate?

    /// What the bundle advertised in `hello`. Populated before `ready`.
    public private(set) var bundleInfo: BundleInfo?
    /// What `sys.ready` reported. Non-nil once the chart exists.
    public private(set) var readyInfo: ReadyInfo?
    /// The negotiated protocol revision, or `nil` before a successful handshake.
    public private(set) var protocolRevision: Int?

    public var isReady: Bool { readyInfo != nil }

    private var webView: WKWebView!
    private var webHost: SeatLayerWebHost!
    private var client: BridgeClient!
    private var configuration: (any SeatLayerSurfaceLoading)?
    private var channel: WebViewChannel?
    private var readyContinuations: [UUID: CheckedContinuation<ReadyInfo, Error>] = [:]
    private var handshakeTimeoutTask: Task<Void, Never>?
    private var hasFinished = false
    private var allowedPageURL: URL?
    private var bridgeProfile: SeatLayerBridgeProfile
    /// Called when the system ends a page that had become ready. A page that
    /// ends while it is still starting fails its load instead.
    var onPageLost: (() -> Void)?
    private weak var session: (any SeatLayerSurfaceSession)?
    private var pickerController: SeatLayerPickerController? {
        session as? SeatLayerPickerController
    }
    private var runtimeOwner: UUID?
    private var canConsumePrewarmedPage = false

    // MARK: - Init

    public override init(frame: CGRect) {
        bridgeProfile = .raw
        session = nil
        runtimeOwner = nil
        super.init(frame: frame)
        setUp()
    }

    public required init?(coder: NSCoder) {
        bridgeProfile = .raw
        session = nil
        runtimeOwner = nil
        super.init(coder: coder)
        setUp()
    }

    init(
        frame: CGRect,
        bridgeProfile: SeatLayerBridgeProfile,
        session: any SeatLayerSurfaceSession,
        prewarmedHost: SeatLayerWebHost? = nil
    ) {
        self.bridgeProfile = bridgeProfile
        self.session = session
        self.runtimeOwner = nil
        super.init(frame: frame)
        canConsumePrewarmedPage = prewarmedHost != nil
        setUp(prewarmedHost: prewarmedHost)
    }

    private func setUp(prewarmedHost: SeatLayerWebHost? = nil) {
        let host = prewarmedHost ?? SeatLayerWebHost()
        webHost = host
        webView = host.webView
        webView.frame = bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.isOpaque = false
        webView.backgroundColor = .clear

        // The map is not a scrolling document. Everything below hands the
        // gesture space to the canvas.
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.bouncesZoom = false
        webView.scrollView.alwaysBounceVertical = false
        webView.scrollView.alwaysBounceHorizontal = false
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.showsHorizontalScrollIndicator = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.pinchGestureRecognizer?.isEnabled = false
        for recognizer in webView.scrollView.gestureRecognizers ?? [] {
            if let tap = recognizer as? UITapGestureRecognizer, tap.numberOfTapsRequired == 2 {
                tap.isEnabled = false
            }
        }
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsLinkPreview = false

        addSubview(webView)

        let channel = WebViewChannel(webView: webView)
        self.channel = channel
        self.client = BridgeClient(channel: channel, timeout: BridgeClient.defaultTimeout)
        host.attach(to: self)
    }

    deinit {
        // `client` is an actor; tearing it down from deinit needs a detached hop.
        let client = self.client
        Task.detached { await client?.close() }
    }

    // MARK: - Loading

    /// Load a chart and wait for the handshake to complete.
    ///
    /// Returns once `sys.ready` arrives. Throws `.incompatible` when the two
    /// protocol ranges do not overlap, `.handshakeTimeout` when the bundle never
    /// reports ready, and `.bridge` when the chart fails to render.
    @discardableResult
    public func load(_ configuration: SeatLayerConfiguration) async throws -> ReadyInfo {
        try await load(surface: configuration)
    }

    /// Loads any hosted surface this view's profile drives.
    @discardableResult
    func load(surface configuration: any SeatLayerSurfaceLoading) async throws -> ReadyInfo {
        handshakeTimeoutTask?.cancel()
        handshakeTimeoutTask = nil
        if !readyContinuations.isEmpty {
            let superseded = Array(readyContinuations.values)
            readyContinuations.removeAll(keepingCapacity: false)
            for continuation in superseded {
                continuation.resume(throwing: CancellationError())
            }
        }
        self.configuration = configuration
        self.hasFinished = false
        self.readyInfo = nil
        self.protocolRevision = nil
        self.bundleInfo = nil
        let runtimeOwner = bridgeProfile.hostsSession ? UUID() : nil
        self.runtimeOwner = runtimeOwner
        session?.sessionBeginLoading(owner: runtimeOwner)

        // Rebuild the client so a reload does not inherit stale correlations or
        // event sequence watermarks from the previous chart.
        await client.close()
        guard let channel else { throw SeatLayerError.transport("web view unavailable") }
        client = BridgeClient(channel: channel, timeout: configuration.commandTimeout)

        let pageURL = configuration.resolvedPageURL
        allowedPageURL = pageURL

        await client.onSignal { [weak self] signal in
            Task { @MainActor [weak self] in self?.handle(signal, owner: runtimeOwner) }
        }

        let timeout = BridgeClient.normalizedTimeout(configuration.handshakeTimeout)
        startHandshakeTimeout(timeout, owner: runtimeOwner)
        let waiter = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                readyContinuations[waiter] = continuation
                let prewarmedState = webHost.navigationState == .loading
                    || webHost.navigationState == .finished
                let consume = canConsumePrewarmedPage
                    && webHost.requestedPageURL == pageURL
                    && prewarmedState
                    && webHost.canAnswer
                canConsumePrewarmedPage = false
                webHost.armMessageDelivery(replay: consume)
                if !consume { webHost.load(pageURL) }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancelReadyWaiter(waiter) }
        }
    }

    /// Legacy bundled page shell retained for offline fixtures and migration.
    /// Production loads the immutable hosted page so its lazy locale, 3D,
    /// panorama, checkout, and worker assets resolve from the same origin.
    static func bundledPageURL() throws -> URL {
        guard let root = Bundle.module.resourceURL?.appendingPathComponent("Web") else {
            throw SeatLayerError.missingResource("Web")
        }
        let page = root.appendingPathComponent("index.html")
        guard FileManager.default.fileExists(atPath: page.path) else {
            throw SeatLayerError.missingResource("Web/index.html")
        }
        return page
    }

    private func startHandshakeTimeout(_ seconds: TimeInterval, owner: UUID?) {
        handshakeTimeoutTask?.cancel()
        handshakeTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            // The task inherits this view's main-actor isolation, so the hop is
            // already made.
            self?.finishHandshake(
                .failure(.handshakeTimeout(seconds: seconds)),
                owner: owner
            )
        }
    }

    private func finishHandshake(
        _ result: Result<ReadyInfo, SeatLayerError>,
        owner: UUID?
    ) {
        if bridgeProfile.hostsSession, runtimeOwner != owner { return }
        guard !hasFinished else {
            // A failure AFTER ready (a late sys.error) is a delegate callback,
            // not a load result.
            if case .failure(let error) = result {
                if bridgeProfile.hostsSession {
                    session?.sessionFailed(error, owner: runtimeOwner)
                } else {
                    delegate?.seatLayerView(self, didFailWith: error)
                }
            }
            return
        }
        hasFinished = true
        handshakeTimeoutTask?.cancel()
        handshakeTimeoutTask = nil

        let waiting = Array(readyContinuations.values)
        readyContinuations.removeAll()

        switch result {
        case .success(let info):
            readyInfo = info
            protocolRevision = info.protocolRevision
            for continuation in waiting { continuation.resume(returning: info) }
            delegate?.seatLayerViewDidBecomeReady(self, info: info)
        case .failure(let error):
            session?.sessionFailed(error, owner: runtimeOwner)
            for continuation in waiting { continuation.resume(throwing: error) }
            delegate?.seatLayerView(self, didFailWith: error)
        }
    }

    private func cancelReadyWaiter(_ id: UUID) {
        readyContinuations.removeValue(forKey: id)?.resume(throwing: CancellationError())
    }

    // MARK: - Inbound

    func receive(_ body: Any, from frame: WKFrameInfo) {
        guard frame.isMainFrame, accepts(origin: frame.securityOrigin) else { return }
        guard let envelope = Envelope.decode(foundation: body) else { return }
        Task { [client] in await client?.ingest(envelope) }
    }

    private func accepts(origin: WKSecurityOrigin) -> Bool {
        guard let page = allowedPageURL else { return false }
        if page.isFileURL { return origin.protocol == "file" }
        guard origin.protocol.caseInsensitiveCompare(page.scheme ?? "") == .orderedSame,
              origin.host.caseInsensitiveCompare(page.host ?? "") == .orderedSame
        else { return false }

        if let explicitPort = page.port {
            return origin.port == explicitPort
        }

        // `WKSecurityOrigin.port` uses 0 for an omitted default port on some
        // WebKit builds and the numeric default (443/80) on others. These are
        // the same origin only when the configured URL itself omits its port;
        // an explicitly configured non-default port still has to match above.
        let defaultPort = page.scheme?.lowercased() == "https" ? 443
            : page.scheme?.lowercased() == "http" ? 80
            : 0
        return origin.port == 0 || origin.port == defaultPort
    }

    private func handle(_ signal: BridgeSignal, owner: UUID?) {
        if bridgeProfile.hostsSession, runtimeOwner != owner { return }
        switch signal {
        case .hello(let payload):
            handleHello(payload, owner: owner)
        case .event(let name, let payload, _):
            handleEvent(name: name, payload: payload, owner: owner)
        case .unhandled(let envelope):
            if !bridgeProfile.hostsSession {
                delegate?.seatLayerView(self, didReceiveUnknownEvent: envelope.type, payload: envelope.payload)
            }
        }
    }

    private func handleHello(_ payload: JSONValue?, owner: UUID?) {
        let info = BundleInfo(payload)
        bundleInfo = info

        // Negotiate natively BEFORE replying. The web side checks too, but
        // failing here means the app never even asks for a chart it could not
        // drive, and the caller gets a typed error instead of a blank view.
        do {
            try bridgeProfile.validate(info)
            guard let configuration else { return }
            if bridgeProfile.hostsSession, let client {
                session?.sessionConnect(
                    transport: client,
                    bundleInfo: info,
                    owner: runtimeOwner
                )
            }
            if let reason = configuration.compatibilityProblem(with: info) {
                finishHandshake(.failure(.incompatible(
                    native: bridgeProfile.protocolRange,
                    web: info.protocolRange,
                    reason: reason
                )), owner: owner)
                return
            }
            Task { [client] in
                await client?.sendInit(
                    payload: bridgeProfile.initPayload(configuration: configuration, bundle: info)
                )
            }
        } catch let error as SeatLayerError {
            finishHandshake(.failure(error), owner: owner)
        } catch {
            finishHandshake(
                .failure(.transport("bridge profile validation failed")),
                owner: owner
            )
        }
    }

    private func handleEvent(name: String, payload: JSONValue?, owner: UUID?) {
        switch name {
        case "page.opening":
            // Its scripts are still coming. The chart can come beside them.
            guard let payload = configuration?.preparePayload else { return }
            Task { [client] in await client?.sendPrepare(payload: payload) }

        case "sys.ready":
            let info = ReadyInfo(payload)
            if bridgeProfile.hostsSession, info.protocolRevision != 2 {
                finishHandshake(.failure(.incompatible(
                    native: bridgeProfile.protocolRange,
                    web: ProtocolRange(
                        min: info.protocolRevision,
                        max: info.protocolRevision
                    ),
                    reason: "the \(bridgeProfile.pageName) did not confirm protocol revision 2"
                )), owner: owner)
                return
            }
            session?.sessionReady(info, payload: payload, owner: runtimeOwner)
            finishHandshake(.success(info), owner: owner)

        case "sys.incompatible":
            let web = ProtocolRange.from(payload?["web"]) ?? bridgeProfile.protocolRange
            let reason = payload?["message"]?.stringValue
                ?? payload?["code"]?.stringValue
                ?? "the seat map bundle rejected this app's protocol range"
            finishHandshake(.failure(.incompatible(
                native: bridgeProfile.protocolRange,
                web: web,
                reason: reason
            )), owner: owner)

        case "sys.error":
            finishHandshake(
                .failure(.bridge(BridgeErrorPayload(payload))),
                owner: owner
            )

        case "picker.snapshot" where bridgeProfile.isPicker:
            pickerController?.accept(
                snapshot: payload?["snapshot"] ?? payload,
                owner: runtimeOwner
            )

        case "seatView.changed" where bridgeProfile.isPicker:
            pickerController?.accept(seatView: payload?["seatView"], owner: runtimeOwner)

        case "connection.changed" where bridgeProfile.hostsSession:
            session?.sessionConnection(payload, owner: runtimeOwner)

        case "telemetry.chartLoad" where bridgeProfile.isPicker:
            pickerController?.accept(chartLoad: payload, owner: runtimeOwner)

        case "selection.changed":
            let seats = decodeList(payload?["seats"], as: SelectedSeat.self)
            delegate?.seatLayerView(self, selectionDidChange: seats)

        case "selection.validity.changed":
            if let validity = try? payload?["validity"]?.decode(SelectionValidity.self) {
                if bridgeProfile.isPicker {
                    pickerController?.accept(
                        selectionValidity: validity,
                        owner: runtimeOwner
                    )
                }
                delegate?.seatLayerView(self, selectionValidityDidChange: validity)
            }

        case "selection.valid":
            delegate?.seatLayerView(
                self,
                selectionDidBecomeValid: decodeList(payload?["seats"], as: SelectedSeat.self)
            )

        case "selection.invalid":
            if let validity = try? payload?["validity"]?.decode(SelectionValidity.self) {
                delegate?.seatLayerView(self, selectionDidBecomeInvalid: validity)
            }

        case seatLayerLineEvent where bridgeProfile.isPicker:
            pickerController?.accept(line: payload, owner: runtimeOwner)

        case seatLayerNoticeEvent where bridgeProfile.isPicker:
            pickerController?.accept(notice: payload, owner: runtimeOwner)

        case seatLayerSuiteAskEvent where bridgeProfile.isPicker:
            pickerController?.accept(suiteAsk: payload, owner: runtimeOwner)

        case seatLayerVenueShownEvent where bridgeProfile.isPicker:
            pickerController?.acceptVenueShown(owner: runtimeOwner)

        case "selection.limit":
            if bridgeProfile.isPicker {
                pickerController?.accept(selectionLimit: payload, owner: runtimeOwner)
            }
            if let maximum = payload?["maxSelection"]?.intValue {
                delegate?.seatLayerView(self, didReachSelectionLimit: maximum)
            }

        case "access.token.request":
            provideBuyerAccessToken(payload)

        case "access.expired":
            if let event = try? payload?.decode(BuyerAccessExpiredEvent.self) {
                if bridgeProfile.isPicker {
                    pickerController?.accept(accessExpired: event, owner: runtimeOwner)
                }
                delegate?.seatLayerView(self, buyerAccessDidExpire: event)
            }

        case "access.unavailable":
            if let event = try? payload?.decode(BuyerAccessUnavailableEvent.self) {
                if bridgeProfile.isPicker {
                    pickerController?.accept(accessUnavailable: event, owner: runtimeOwner)
                }
                delegate?.seatLayerView(self, buyerAccessBecameUnavailable: event)
            }

        case "selection.unavailable":
            if let event = try? payload?.decode(SelectedObjectUnavailableEvent.self) {
                if bridgeProfile.isPicker {
                    pickerController?.accept(
                        selectedObjectsUnavailable: event,
                        owner: runtimeOwner
                    )
                }
                delegate?.seatLayerView(self, selectedObjectsBecameUnavailable: event)
            }

        case "hold.changed":
            if let hold = try? payload?["hold"]?.decode(HoldResult.self) {
                delegate?.seatLayerView(self, holdDidChange: hold)
            }

        case "hold.restored":
            if let hold = try? payload?["hold"]?.decode(HoldResult.self) {
                delegate?.seatLayerView(self, holdWasRestored: hold)
            }

        case "hold.expired":
            if bridgeProfile.isPicker {
                pickerController?.acceptHoldExpired(owner: runtimeOwner)
            }
            delegate?.seatLayerViewHoldDidExpire(self)

        case "ga.click":
            if let area = try? payload?["area"]?.decode(GAArea.self) {
                if bridgeProfile.isPicker {
                    pickerController?.accept(
                        generalAdmissionCandidate: area,
                        owner: runtimeOwner
                    )
                } else {
                    delegate?.seatLayerView(self, didTapGAArea: area)
                }
            }

        case "hint":
            delegate?.seatLayerView(self, didReceiveHint: payload?["message"]?.stringValue)

        case "error":
            let error = SeatLayerError.bridge(BridgeErrorPayload(payload))
            if bridgeProfile.isPicker {
                pickerController?.record(error, owner: runtimeOwner)
            } else {
                delegate?.seatLayerView(self, didFailWith: error)
            }

        case "seat.hover":
            let details = payload?["details"].flatMap { $0.isNull ? nil : try? $0.decode(SeatHoverDetails.self) }
            delegate?.seatLayerView(self, seatHoverDidChange: details)

        case "seat.retap":
            if let seat = try? payload?["seat"]?.decode(SelectedSeat.self) {
                if bridgeProfile.isPicker {
                    pickerController?.accept(seatRetap: seat, owner: runtimeOwner)
                }
                delegate?.seatLayerView(self, didRetapSeat: seat)
            }

        case seatLayerFocusPointEvent:
            if bridgeProfile.isPicker {
                pickerController?.accept(focusPoint: payload, owner: runtimeOwner)
            }

        case "deck.tap":
            if let floorId = payload?["floorId"]?.stringValue {
                delegate?.seatLayerView(self, didTapFloor: floorId)
            }

        case _ where bridgeProfile.isAppShellPage:
            session?.sessionEvent(name, payload: payload, owner: runtimeOwner)

        default:
            // An event name this build predates. Never a crash.
            if !bridgeProfile.isPicker {
                delegate?.seatLayerView(self, didReceiveUnknownEvent: name, payload: payload)
            }
        }
    }

    private func provideBuyerAccessToken(_ payload: JSONValue?) {
        guard let requestId = payload?["requestId"]?.stringValue else { return }
        let rawReason = payload?["reason"]?.stringValue ?? "initial"
        let reason = BuyerAccessRefreshReason(rawValue: rawReason) ?? .unknown(rawReason)
        let provider = configuration?.buyerAccessTokenProvider

        Task { [client] in
            guard let provider else {
                _ = try? await client?.command(
                    "access.token.unavailable",
                    payload: ["requestId": .string(requestId)]
                )
                return
            }

            do {
                let token = try await provider(.init(reason: reason))
                guard !token.token.isEmpty,
                      token.expiresAt.map(\.isFinite) ?? true else {
                    throw SeatLayerError.decoding("buyer access provider returned an invalid token")
                }
                var response: [String: JSONValue] = [
                    "requestId": .string(requestId),
                    "token": .string(token.token),
                ]
                if let expiresAt = token.expiresAt { response["expiresAt"] = .double(expiresAt) }
                _ = try await client?.command("access.token.provide", payload: .object(response))
            } catch {
                // Provider errors are deliberately sanitized; neither an error
                // description nor a bearer is sent to the web runtime.
                _ = try? await client?.command(
                    "access.token.unavailable",
                    payload: ["requestId": .string(requestId)]
                )
            }
        }
    }

    private func decodeList<T: Decodable>(_ value: JSONValue?, as type: T.Type) -> [T] {
        guard let items = value?.arrayValue else { return [] }
        // Decode per element: one malformed entry must not discard the rest.
        return items.compactMap { try? $0.decode(T.self) }
    }

    // MARK: - Commands

    private func run(_ command: String, _ payload: JSONValue? = nil) async throws -> JSONValue {
        try await client.command(command, payload: payload)
    }

    /// Hold the current selection.
    @discardableResult
    public func hold(ttlMs: Int? = nil) async throws -> HoldResult? {
        let result = try await run("hold", .object(compacting: ["ttlMs": ttlMs.map(JSONValue.int)]))
        return try optional(result["hold"], as: HoldResult.self)
    }

    /// Reattach to an open hold (app relaunch, checkout resume).
    @discardableResult
    public func resumeHold(holdId: String) async throws -> HoldResult? {
        let result = try await run("resumeHold", ["holdId": .string(holdId)])
        return try optional(result["hold"], as: HoldResult.self)
    }

    /// Push the hold's expiry out.
    @discardableResult
    public func extendHold(ttlMs: Int? = nil) async throws -> HoldResult? {
        let result = try await run("extendHold", .object(compacting: ["ttlMs": ttlMs.map(JSONValue.int)]))
        return try optional(result["hold"], as: HoldResult.self)
    }

    /// Release the whole hold.
    public func release() async throws {
        _ = try await run("release")
    }

    /// Release specific seats from the hold, keeping the rest.
    @discardableResult
    public func releaseLabels(_ labels: [String]) async throws -> Bool {
        let result = try await run("releaseLabels", ["labels": .array(labels.map(JSONValue.string))])
        return result["released"]?.boolValue ?? false
    }

    /// Ask the server for the best `qty` seats and hold them.
    @discardableResult
    public func bestAvailable(
        qty: Int,
        categoryKey: String? = nil,
        zoneId: String? = nil,
        preferPremium: Bool? = nil,
        ttlMs: Int? = nil
    ) async throws -> BestAvailableResult? {
        let result = try await run("bestAvailable", .object(compacting: [
            "qty": .int(qty),
            "categoryKey": categoryKey.map(JSONValue.string),
            "zoneId": zoneId.map(JSONValue.string),
            "preferPremium": preferPremium.map(JSONValue.bool),
            "ttlMs": ttlMs.map(JSONValue.int),
        ]))
        return try optional(result["hold"], as: BestAvailableResult.self)
    }

    /// Hold general-admission capacity.
    ///
    /// `tierId` is doubly optional on purpose, mirroring the web contract:
    /// omitting it leaves the tier untouched, while passing `.some(nil)` sends
    /// an explicit `null` to revert to the default tier.
    @discardableResult
    public func holdGA(
        areaId: String,
        qty: Int,
        tierId: String?? = nil,
        ttlMs: Int? = nil
    ) async throws -> HoldResult? {
        var payload: [String: JSONValue] = ["areaId": .string(areaId), "qty": .int(qty)]
        if let tierId { payload["tierId"] = tierId.map(JSONValue.string) ?? .null }
        if let ttlMs { payload["ttlMs"] = .int(ttlMs) }
        let result = try await run("holdGA", .object(payload))
        return try optional(result["hold"], as: HoldResult.self)
    }

    /// Choose a ticket tier for one seat. `nil` reverts to the default tier.
    public func setSeatTier(seatId: String, tierId: String?) async throws {
        _ = try await run("setSeatTier", [
            "seatId": .string(seatId),
            "tierId": tierId.map(JSONValue.string) ?? .null,
        ])
    }

    /// The current selection.
    public func getSelection() async throws -> [SelectedSeat] {
        let result = try await run("getSelection")
        return decodeList(result["seats"], as: SelectedSeat.self)
    }

    /// Select free objects by engine id or public label.
    @discardableResult
    public func selectObjects(_ objects: [String]) async throws -> [SelectedSeat] {
        let result = try await run("selectObjects", ["objects": .array(objects.map(JSONValue.string))])
        return decodeList(result["seats"], as: SelectedSeat.self)
    }

    public func deselectObjects(_ objects: [String]) async throws {
        _ = try await run("deselectObjects", ["objects": .array(objects.map(JSONValue.string))])
    }

    public func clearSelection() async throws { _ = try await run("clearSelection") }

    @discardableResult
    public func selectCategories(_ categoryKeys: [String]) async throws -> [SelectedSeat] {
        let result = try await run(
            "selectCategories",
            ["categoryKeys": .array(categoryKeys.map(JSONValue.string))]
        )
        return decodeList(result["seats"], as: SelectedSeat.self)
    }

    public func deselectCategories(_ categoryKeys: [String]) async throws {
        _ = try await run(
            "deselectCategories",
            ["categoryKeys": .array(categoryKeys.map(JSONValue.string))]
        )
    }

    /// Replace the buyer-selectable allow-list. `nil` restores all objects.
    public func setSelectableObjects(_ objects: [String]?) async throws {
        _ = try await run(
            "setSelectableObjects",
            ["objects": objects.map { .array($0.map(JSONValue.string)) } ?? .null]
        )
    }

    public func setMaxSelection(_ maximum: Int) async throws {
        _ = try await run("setMaxSelection", ["maxSelection": .int(maximum)])
    }

    public func getSelectionValidity() async throws -> SelectionValidity? {
        let result = try await run("getSelectionValidity")
        return try optional(result["validity"], as: SelectionValidity.self)
    }

    /// Ask the shared picker to renew private buyer access immediately.
    @discardableResult
    public func refreshAccess() async throws -> Bool {
        let result = try await run("refreshAccess")
        return result["refreshed"]?.boolValue ?? false
    }

    /// The open hold, if any.
    public func getCurrentHold() async throws -> HoldResult? {
        let result = try await run("getCurrentHold")
        return try optional(result["hold"], as: HoldResult.self)
    }

    /// General-admission areas and their live availability.
    public func getGAAreas() async throws -> [GAArea] {
        let result = try await run("getGAAreas")
        return decodeList(result["areas"], as: GAArea.self)
    }

    /// Floors of a multi-floor venue. Empty for a single-floor chart.
    public func getFloors() async throws -> [FloorInfo] {
        let result = try await run("getFloors")
        return decodeList(result["floors"], as: FloorInfo.self)
    }

    public func setFloor(_ floorId: String) async throws {
        _ = try await run("setFloor", ["floorId": .string(floorId)])
    }

    public func setColorblindSafe(_ on: Bool) async throws {
        _ = try await run("setColorblindSafe", ["on": .bool(on)])
    }

    public func setViewMode(_ mode: SeatLayerViewMode) async throws {
        _ = try await run("setViewMode", ["mode": .string(mode.rawValue)])
    }

    public func getViewMode() async throws -> SeatLayerViewMode {
        let result = try await run("getViewMode")
        let raw = result["mode"]?.stringValue ?? "flat"
        return SeatLayerViewMode(rawValue: raw) ?? .unknown(raw)
    }

    public func zoomIn() async throws { _ = try await run("zoomIn") }
    public func zoomOut() async throws { _ = try await run("zoomOut") }
    public func zoomToFit() async throws { _ = try await run("zoomToFit") }

    /// Tear the chart down. Subsequent commands fail with `destroyed`.
    public func destroy() async throws {
        _ = try? await run(bridgeProfile.destroyCommand)
        await client.close()
        handshakeTimeoutTask?.cancel()
        handshakeTimeoutTask = nil
        configuration = nil
        allowedPageURL = nil
        webHost.stopAndClear()
        readyInfo = nil
        protocolRevision = nil
        bundleInfo = nil
        if !readyContinuations.isEmpty {
            finishHandshake(.failure(.destroyed), owner: runtimeOwner)
        }
        session?.sessionDestroyed(owner: runtimeOwner)
    }

    private func optional<T: Decodable>(_ value: JSONValue?, as type: T.Type) throws -> T? {
        guard let value, !value.isNull else { return nil }
        do {
            return try value.decode(T.self)
        } catch {
            throw SeatLayerError.decoding("\(T.self): \(error)")
        }
    }

    func webHostDidFail(_ message: String) {
        finishHandshake(.failure(.transport(message)), owner: runtimeOwner)
    }

    func webHostContentProcessDidTerminate() {
        guard hasFinished, readyInfo != nil, let onPageLost else {
            finishHandshake(
                .failure(.transport("the web content process terminated")),
                owner: runtimeOwner
            )
            return
        }
        // Whatever waits on the ended page is refused now rather than at its
        // deadline; the owner replaces the page.
        let client = self.client
        Task { await client?.close(with: .transport("The system closed the SeatLayer page.")) }
        onPageLost()
    }

    /// A replaced page is not started on the app's initial hold: the hold may
    /// be gone by then, and a page that cannot take it up fails to start. The
    /// hold is asked for once the new page is ready.
    func dropInitialHoldFromPageStart() {
        bridgeProfile = bridgeProfile.removingConfig("initialHoldId")
    }

    /// Another page takes this one's place: whatever this one still says is no
    /// longer heard.
    func leaveSession() {
        session = nil
        onPageLost = nil
    }

    /// Host config the next page starts with, over the configuration's own.
    /// A null leaves the configuration's value out.
    func setProfileConfig(_ values: [String: JSONValue]) {
        bridgeProfile = bridgeProfile.settingConfig(values)
    }

    /// What the next page is asked to show before its map. A page reads it once,
    /// when it starts.
    func setVenueSketch(_ sketch: SeatLayerPickerVenueSketch?) {
        bridgeProfile = bridgeProfile.asking(for: sketch)
    }

    /// The mode and the colours the next page opens in.
    func setOpeningTheme(_ theme: SeatLayerPickerPageTheme) {
        bridgeProfile = bridgeProfile.opening(in: theme)
    }
}

/// native→web over `callAsyncJavaScript`.
final class WebViewChannel: BridgeChannel, @unchecked Sendable {
    private weak var webView: WKWebView?

    init(webView: WKWebView) {
        self.webView = webView
    }

    func send(_ envelope: Envelope) async {
        let argument = envelope.toFoundation()
        await MainActor.run { [weak webView] in
            guard let webView else { return }
            // The envelope goes as an ARGUMENT, never interpolated into the
            // script source: payload content is then data to the JS engine and
            // can never be parsed as code, whatever it contains.
            webView.callAsyncJavaScript(
                "window.__slBridge && window.__slBridge.recv(frame); return true;",
                arguments: ["frame": argument],
                in: nil,
                in: .page
            ) { _ in }
        }
    }
}

#endif
