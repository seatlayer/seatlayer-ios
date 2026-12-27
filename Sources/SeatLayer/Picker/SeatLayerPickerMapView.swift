#if canImport(UIKit)
import UIKit
#if canImport(Combine)
import Combine
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif

/// UIKit host for the headless protocol-2 chart.
///
/// The view renders only the map. Applications place their own UIKit controls
/// around it and observe `controller.snapshot` for state.
@MainActor
public final class SeatLayerPickerMapView: UIView {
    public let controller: SeatLayerPickerController

    private var chartView: SeatLayerView
    private var loader: SeatLayerSurfaceLoader
    /// What the next page is loaded with. The open one keeps what it began with.
    private var configuration: SeatLayerConfiguration
    private var options: SeatLayerPickerOptions
    private let reader: SeatLayerPickerMapReader
    private var spokenAsOne: SeatLayerPickerMapWords?
    /// What the page is asked to show before its map.
    private(set) var venueSketch: SeatLayerPickerVenueSketch?
    /// The mode and the colours a page opens in.
    private(set) var openingTheme: SeatLayerPickerPageTheme?
    /// Whether the app is in front. Read when the system ends the page.
    var applicationIsActive: () -> Bool {
        get { loader.applicationIsActive }
        set { loader.applicationIsActive = newValue }
    }

    public init(
        configuration: SeatLayerConfiguration,
        options: SeatLayerPickerOptions = .init(),
        controller: SeatLayerPickerController? = nil
    ) {
        let resolvedController = controller ?? SeatLayerPickerController()
        self.controller = resolvedController
        self.configuration = configuration
        self.options = options
        let page = SeatLayerPickerMapView.makePage(
            configuration: configuration,
            options: options,
            controller: resolvedController
        )
        self.chartView = page
        self.loader = SeatLayerSurfaceLoader(view: page, surface: configuration)
        self.reader = SeatLayerPickerMapReader(
            controller: resolvedController,
            changes: NotificationCenter.default
                .publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)
                .map { _ in () }
                .eraseToAnyPublisher(),
            isOn: { UIAccessibility.isVoiceOverRunning }
        )
        super.init(frame: .zero)
        backgroundColor = .clear
        resolvedController.open(on: self)
        showPage()
    }

    public required init?(coder: NSCoder) {
        return nil
    }

    /// The view of one page, and what the controller is told of its options.
    private static func makePage(
        configuration: SeatLayerConfiguration,
        options: SeatLayerPickerOptions,
        controller: SeatLayerPickerController
    ) -> SeatLayerView {
        controller.touchNavigation3D = options.touchNavigation3D
        controller.initialHoldId = options.initialHoldId?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        controller.takesSuiteAsks = !options.readOnly
        let pageURL = configuration.resolvedPageURL
        return SeatLayerView(
            frame: .zero,
            bridgeProfile: .picker(
                enable3D: options.enable3D,
                enableSeatView: options.enableSeatView,
                config: options.bridgeConfig
            ),
            session: controller,
            prewarmedHost: SeatLayerPickerPrewarmPool.shared.consume(pageURL: pageURL)
        )
    }

    private func showPage() {
        loader.onPageLost = { [weak controller] in controller?.pageLost() }
        loader.onGiveUp = { [weak controller] in controller?.fail($0) }
        chartView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(chartView)
        NSLayoutConstraint.activate([
            chartView.leadingAnchor.constraint(equalTo: leadingAnchor),
            chartView.trailingAnchor.constraint(equalTo: trailingAnchor),
            chartView.topAnchor.constraint(equalTo: topAnchor),
            chartView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    /// Makes the map one element that says `words`, or with nil lets VoiceOver
    /// into the page.
    func speak(asOneElement words: SeatLayerPickerMapWords?) {
        guard words != spokenAsOne else { return }
        spokenAsOne = words
        accessibilityLabel = words?.name
        accessibilityHint = words?.hint
        guard isAccessibilityElement != (words != nil) else { return }
        isAccessibilityElement = words != nil
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// What a page loaded from now on is loaded with.
    func use(_ configuration: SeatLayerConfiguration, options: SeatLayerPickerOptions) {
        self.configuration = configuration
        self.options = options
    }

    /// Asks for the venue on the page while the map is built. An open page has
    /// read what it was asked and is never loaded again for a new colour: this
    /// is then for the page that takes its place.
    func showVenue(_ sketch: SeatLayerPickerVenueSketch?) {
        guard sketch != venueSketch else { return }
        venueSketch = sketch
        chartView.setVenueSketch(sketch)
    }

    /// Has a page loaded from now on open in `theme`. An open one hears of a
    /// change by `SeatLayerPickerController.setThemeMode(_:mapTheme:)`.
    func open(in theme: SeatLayerPickerPageTheme) {
        guard theme != openingTheme else { return }
        openingTheme = theme
        chartView.setOpeningTheme(theme)
    }

    /// The system ended the page after it was ready, mostly to free memory.
    /// It is loaded again, at once when the app is in front and otherwise when
    /// it comes back, and asked for the hold handed to checkout. Two pages
    /// ended within a minute are replaced; the third ends in the error view.
    func pageLost(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        loader.pageLost(at: now)
    }

    /// Start the hosted renderer once and await its protocol-2 handshake.
    @discardableResult
    public func load() async throws -> ReadyInfo {
        let asked = loader
        do {
            return try await asked.load()
        } catch {
            // `retry()` put another page in its place: the answer is that one's.
            guard asked !== loader else { throw error }
            return try await load()
        }
    }

    /// Tear down the chart and reject subsequent controller actions.
    public func destroy() async {
        controller.close(on: self)
        await loader.destroy()
    }
}

extension SeatLayerPickerMapView: SeatLayerPickerPageHost {
    /// A new web view, not a reload of the open one: a page that answers no more
    /// cannot hold the new one up, and nothing it still says is taken for the
    /// new one's.
    func replacePage() {
        let left = loader
        left.view.leaveSession()
        left.view.removeFromSuperview()

        chartView = SeatLayerPickerMapView.makePage(
            configuration: configuration,
            options: options,
            controller: controller
        )
        if controller.initialHoldSpent { chartView.dropInitialHoldFromPageStart() }
        chartView.setVenueSketch(venueSketch)
        if let openingTheme { chartView.setOpeningTheme(openingTheme) }
        loader = SeatLayerSurfaceLoader(view: chartView, surface: configuration)
        loader.applicationIsActive = left.applicationIsActive
        showPage()

        let next = loader
        Task { @MainActor in _ = try? await next.load() }
        // The page that is left gives back a hold it kept for itself.
        Task { @MainActor in await left.destroy() }
    }
}

/// Full-screen UIKit convenience around `SeatLayerPickerMapView`.
@MainActor
public final class SeatLayerPickerMapViewController: UIViewController {
    public let pickerMapView: SeatLayerPickerMapView
    public var pickerController: SeatLayerPickerController { pickerMapView.controller }

    public init(
        configuration: SeatLayerConfiguration,
        options: SeatLayerPickerOptions = .init(),
        controller: SeatLayerPickerController? = nil
    ) {
        pickerMapView = SeatLayerPickerMapView(
            configuration: configuration,
            options: options,
            controller: controller
        )
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
        return nil
    }

    public override func loadView() {
        view = pickerMapView
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Task { try? await pickerMapView.load() }
    }
}

#if canImport(SwiftUI)
/// Ready-made UIKit host for the same native component tree exposed to
/// SwiftUI. Use `SeatLayerPickerMapViewController` when the application wants
/// only the headless map and will compose all chrome itself.
@MainActor
public final class SeatLayerPickerViewController: UIHostingController<SeatLayerPicker> {
    public let pickerController: SeatLayerPickerController
    public let presentationModel: SeatLayerPickerPresentationModel
    private let closeHandler: SeatLayerPickerCloseHandler?
    private let pickerConfiguration: SeatLayerConfiguration
    private let pickerOptions: SeatLayerPickerOptions
    private let pickerCallbacks: SeatLayerPickerCallbacks
    private let checkoutHandler: SeatLayerPickerCheckoutHandler
    private let pickerBuilders: SeatLayerPickerBuilders
    private let pickerHapticAdapter: (any SeatLayerPickerHapticAdapter)?
    private var pickerTheme: SeatLayerPickerTheme
    private var pickerThemeMode: SeatLayerPickerThemeMode
    private var pickerStrings: SeatLayerPickerStrings
    private var pickerStyles: SeatLayerPickerStyles
    private var appearanceCancellables: Set<AnyCancellable> = []
    private var lifecycleTask: Task<Void, Never>?

    public init(
        configuration: SeatLayerConfiguration,
        controller: SeatLayerPickerController? = nil,
        options: SeatLayerPickerOptions = .init(),
        theme: SeatLayerPickerTheme = .init(),
        themeMode: SeatLayerPickerThemeMode = .auto,
        strings: SeatLayerPickerStrings = .init(),
        styles: SeatLayerPickerStyles = .init(),
        builders: SeatLayerPickerBuilders = .init(),
        hapticAdapter: (any SeatLayerPickerHapticAdapter)? = nil,
        callbacks: SeatLayerPickerCallbacks = .init(),
        onCheckout: @escaping SeatLayerPickerCheckoutHandler,
        onClose: SeatLayerPickerCloseHandler? = nil
    ) {
        let resolved = controller ?? SeatLayerPickerController()
        pickerController = resolved
        let presentation = SeatLayerPickerPresentationModel(controller: resolved, options: options)
        presentationModel = presentation
        closeHandler = onClose
        pickerConfiguration = configuration
        pickerOptions = options
        pickerCallbacks = callbacks
        checkoutHandler = onCheckout
        pickerBuilders = builders
        pickerHapticAdapter = hapticAdapter
        pickerTheme = theme
        pickerThemeMode = themeMode
        pickerStrings = strings
        pickerStyles = styles
        super.init(rootView: SeatLayerPicker(
            configuration: configuration,
            controller: resolved,
            presentation: presentation,
            options: options,
            theme: theme,
            themeMode: themeMode,
            strings: strings,
            styles: styles,
            builders: builders,
            hapticAdapter: hapticAdapter,
            callbacks: callbacks,
            onCheckout: onCheckout,
            onClose: onClose
        ).lifecycleManagedByUIKit())
        bindSystemAppearance()
        bindApplicationLifecycle()
    }

    @available(*, unavailable)
    public required dynamic init?(coder aDecoder: NSCoder) {
        return nil
    }

    public override var preferredStatusBarStyle: UIStatusBarStyle {
        guard pickerOptions.chrome.systemBars else { return .default }
        let lightForeground = SeatLayerPickerSystemAppearance.prefersLightForeground(
            themeMode: pickerThemeMode,
            systemIsDark: traitCollection.userInterfaceStyle == .dark,
            // The header keeps the picker's look over the 3D venue, and the
            // bar over it goes with the header.
            immersive: pickerController.seatView?.hasContent == true
        )
        return lightForeground ? .lightContent : .darkContent
    }

    public override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .fade }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard previousTraitCollection?.hasDifferentColorAppearance(comparedTo: traitCollection) == true
        else { return }
        setNeedsStatusBarAppearanceUpdate()
        parent?.setNeedsStatusBarAppearanceUpdate()
        navigationController?.setNeedsStatusBarAppearanceUpdate()
    }

    /// Hardware Escape and Command-[ consume the same deterministic layer as
    /// the native header and host navigation integration.
    public override var keyCommands: [UIKeyCommand]? {
        // The panorama pixels and their close transition are renderer-owned.
        // Leaving these commands unclaimed lets WKWebView deliver Escape to
        // that surface instead of canceling the still-pending native seat.
        guard pickerController.seatView?.hasContent != true else { return nil }
        return [
            UIKeyCommand(
                input: UIKeyCommand.inputEscape,
                modifierFlags: [],
                action: #selector(performPickerBack)
            ),
            UIKeyCommand(
                input: "[",
                modifierFlags: .command,
                action: #selector(performPickerBack)
            ),
        ]
    }

    public override func accessibilityPerformEscape() -> Bool {
        guard pickerController.seatView?.hasContent != true else { return false }
        performPickerBack()
        return true
    }

    /// The same prompt → cart → confirmation → section → venue → close ladder
    /// used by the ready-made header. UIKit navigation owners can call this
    /// from their back item or interactive-pop coordinator.
    @discardableResult
    public func handleBack() async -> SeatLayerPickerBackStep {
        await presentationModel.back(using: closeHandler, closeReason: .systemBack)
    }

    public var nextBackStep: SeatLayerPickerBackStep {
        presentationModel.nextBackStep
    }

    /// Re-resolve native and renderer colors in place. The active controller,
    /// renderer view, camera, selection, prompt, and cart remain mounted.
    public func updateAppearance(
        theme: SeatLayerPickerTheme? = nil,
        themeMode: SeatLayerPickerThemeMode? = nil,
        strings: SeatLayerPickerStrings? = nil,
        styles: SeatLayerPickerStyles? = nil
    ) {
        if let theme { pickerTheme = theme }
        if let themeMode { pickerThemeMode = themeMode }
        if let strings { pickerStrings = strings }
        if let styles { pickerStyles = styles }
        rootView = SeatLayerPicker(
            configuration: pickerConfiguration,
            controller: pickerController,
            presentation: presentationModel,
            options: pickerOptions,
            theme: pickerTheme,
            themeMode: pickerThemeMode,
            strings: pickerStrings,
            styles: pickerStyles,
            builders: pickerBuilders,
            hapticAdapter: pickerHapticAdapter,
            callbacks: pickerCallbacks,
            onCheckout: checkoutHandler,
            onClose: closeHandler
        ).lifecycleManagedByUIKit()
        setNeedsStatusBarAppearanceUpdate()
        parent?.setNeedsStatusBarAppearanceUpdate()
        navigationController?.setNeedsStatusBarAppearanceUpdate()
    }

    @objc private func performPickerBack() {
        Task { @MainActor in _ = await handleBack() }
    }

    private func bindSystemAppearance() {
        pickerController.$snapshot
            .combineLatest(pickerController.$seatView)
            .sink { [weak self] _, _ in
                self?.setNeedsStatusBarAppearanceUpdate()
                self?.parent?.setNeedsStatusBarAppearanceUpdate()
                self?.navigationController?.setNeedsStatusBarAppearanceUpdate()
            }
            .store(in: &appearanceCancellables)
    }

    private func bindApplicationLifecycle() {
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in self?.enqueueApplicationLifecycle(foreground: false) }
            .store(in: &appearanceCancellables)
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.enqueueApplicationLifecycle(foreground: true) }
            .store(in: &appearanceCancellables)
    }

    private func enqueueApplicationLifecycle(foreground: Bool) {
        guard pickerController.isReady else { return }
        let precedingTask = lifecycleTask
        lifecycleTask = Task { @MainActor [weak self] in
            await precedingTask?.value
            guard !Task.isCancelled, let self else { return }
            await pickerController.reconcileApplicationLifecycle(
                foreground: foreground,
                refreshOnResume: pickerOptions.refreshOnResume
            )
        }
    }
}
#endif
private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

#endif
