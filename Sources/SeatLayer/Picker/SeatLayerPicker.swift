#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

public struct SeatLayerPickerCallbacks {
    public var onReady: (@MainActor (ReadyInfo) -> Void)?
    public var onChartLoad: (@MainActor (SeatLayerChartLoad) -> Void)?
    public var onSelectionChanged: (@MainActor ([SelectedSeat]) -> Void)?
    public var onSelectionValidityChanged: (@MainActor (SelectionValidity) -> Void)?
    public var onHoldChanged: (@MainActor (SeatLayerPickerHold) -> Void)?
    public var onHoldTransition: (@MainActor (
        _ hold: SeatLayerPickerHold?,
        _ handoff: SeatLayerPickerCheckoutHandoff?
    ) -> Void)?
    public var onHoldExpired: (@MainActor () -> Void)?
    public var onAccessExpired: (@MainActor (BuyerAccessExpiredEvent) -> Void)?
    public var onAccessUnavailable: (@MainActor (BuyerAccessUnavailableEvent) -> Void)?
    public var onSelectedObjectUnavailable: (@MainActor (SelectedObjectUnavailableEvent) -> Void)?
    public var onClosed: (@MainActor (SeatLayerPickerCloseReason) -> Void)?
    public var onError: (@MainActor (SeatLayerError) -> Void)?
    public var onThemeResolved: (@MainActor (SeatLayerPickerThemeMode) -> Void)?
    public var onSectionFocused: (@MainActor (String) -> Void)?
    public var onSeatSelected: (@MainActor (SelectedSeat) -> Void)?
    public var onSeatRemoved: (@MainActor (String) -> Void)?
    public var onSeatViewOpened: (@MainActor (SelectedSeat) -> Void)?
    public var onContinue: (@MainActor (SeatLayerPickerCheckoutHandoff) -> Void)?
    /// The page said the handed-off hold is booked, which it does after your
    /// server has booked and you call `controller.markBooked()`. Once per sale,
    /// never on the hand-off itself. Take the sale from your own server, never
    /// from this callback.
    public var onBooked: (@MainActor (SeatLayerPickerCheckoutHandoff) -> Void)?

    public init(
        onReady: (@MainActor (ReadyInfo) -> Void)? = nil,
        onChartLoad: (@MainActor (SeatLayerChartLoad) -> Void)? = nil,
        onSelectionChanged: (@MainActor ([SelectedSeat]) -> Void)? = nil,
        onSelectionValidityChanged: (@MainActor (SelectionValidity) -> Void)? = nil,
        onHoldChanged: (@MainActor (SeatLayerPickerHold) -> Void)? = nil,
        onHoldTransition: (@MainActor (
            _ hold: SeatLayerPickerHold?,
            _ handoff: SeatLayerPickerCheckoutHandoff?
        ) -> Void)? = nil,
        onHoldExpired: (@MainActor () -> Void)? = nil,
        onAccessExpired: (@MainActor (BuyerAccessExpiredEvent) -> Void)? = nil,
        onAccessUnavailable: (@MainActor (BuyerAccessUnavailableEvent) -> Void)? = nil,
        onSelectedObjectUnavailable: (@MainActor (SelectedObjectUnavailableEvent) -> Void)? = nil,
        onClosed: (@MainActor (SeatLayerPickerCloseReason) -> Void)? = nil,
        onError: (@MainActor (SeatLayerError) -> Void)? = nil,
        onThemeResolved: (@MainActor (SeatLayerPickerThemeMode) -> Void)? = nil,
        onSectionFocused: (@MainActor (String) -> Void)? = nil,
        onSeatSelected: (@MainActor (SelectedSeat) -> Void)? = nil,
        onSeatRemoved: (@MainActor (String) -> Void)? = nil,
        onSeatViewOpened: (@MainActor (SelectedSeat) -> Void)? = nil,
        onContinue: (@MainActor (SeatLayerPickerCheckoutHandoff) -> Void)? = nil,
        onBooked: (@MainActor (SeatLayerPickerCheckoutHandoff) -> Void)? = nil
    ) {
        self.onReady = onReady
        self.onChartLoad = onChartLoad
        self.onSelectionChanged = onSelectionChanged
        self.onSelectionValidityChanged = onSelectionValidityChanged
        self.onHoldChanged = onHoldChanged
        self.onHoldTransition = onHoldTransition
        self.onHoldExpired = onHoldExpired
        self.onAccessExpired = onAccessExpired
        self.onAccessUnavailable = onAccessUnavailable
        self.onSelectedObjectUnavailable = onSelectedObjectUnavailable
        self.onClosed = onClosed
        self.onError = onError
        self.onThemeResolved = onThemeResolved
        self.onSectionFocused = onSectionFocused
        self.onSeatSelected = onSeatSelected
        self.onSeatRemoved = onSeatRemoved
        self.onSeatViewOpened = onSeatViewOpened
        self.onContinue = onContinue
        self.onBooked = onBooked
    }
}

public typealias SeatLayerPickerCloseHandler = @MainActor () async -> Void

/// Complete native buyer picker ready to place on a SwiftUI route.
///
/// The map is the shared headless renderer; every surrounding surface is one
/// of the public native components in this module and can be recomposed inside
/// `SeatLayerPickerScope`.
public struct SeatLayerPicker: View {
    private let configuration: SeatLayerConfiguration
    private let controller: SeatLayerPickerController?
    private let presentation: SeatLayerPickerPresentationModel?
    private let options: SeatLayerPickerOptions
    private let theme: SeatLayerPickerTheme
    private let themeMode: SeatLayerPickerThemeMode
    private let strings: SeatLayerPickerStrings
    private let styles: SeatLayerPickerStyles
    private let builders: SeatLayerPickerBuilders
    private let hapticAdapter: (any SeatLayerPickerHapticAdapter)?
    private let callbacks: SeatLayerPickerCallbacks
    private let onCheckout: SeatLayerPickerCheckoutHandler
    private let onClose: SeatLayerPickerCloseHandler?
    private var observesScenePhase = true

    public init(
        configuration: SeatLayerConfiguration,
        controller: SeatLayerPickerController? = nil,
        presentation: SeatLayerPickerPresentationModel? = nil,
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
        self.configuration = configuration
        self.controller = controller
        self.presentation = presentation
        self.options = options
        self.theme = theme
        self.themeMode = themeMode
        var mergedStrings = strings
        if mergedStrings.localeIdentifier == nil {
            mergedStrings.localeIdentifier = configuration.locale
        }
        if let messages = configuration.messages {
            mergedStrings.overrides.merge(messages) { _, configurationValue in configurationValue }
        }
        self.strings = mergedStrings
        self.styles = styles
        self.builders = builders
        self.hapticAdapter = hapticAdapter
        self.callbacks = callbacks
        self.onCheckout = onCheckout
        self.onClose = onClose
    }

    public var body: some View {
        SeatLayerPickerScope(
            controller: controller,
            presentation: presentation,
            options: options,
            theme: theme,
            themeMode: themeMode,
            strings: strings,
            styles: styles,
            builders: builders,
            hapticAdapter: hapticAdapter
        ) { _ in
            SeatLayerPickerReadyLayout(
                configuration: configuration,
                callbacks: callbacks,
                onCheckout: onCheckout,
                onClose: onClose,
                observesScenePhase: observesScenePhase
            )
        }
        .seatLayerBuyerAssetsUnlessBound(for: configuration)
    }

    /// UIKit owns application notifications because `scenePhase` is not
    /// guaranteed to advance inside an embedded `UIHostingController`.
    func lifecycleManagedByUIKit() -> Self {
        var copy = self
        copy.observesScenePhase = false
        return copy
    }
}

private struct SeatLayerPickerReadyLayout: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.seatLayerPickerBuilders) private var builders
    @Environment(\.seatLayerPickerKeyboardHeld) private var keyboardHeld
    let configuration: SeatLayerConfiguration
    let callbacks: SeatLayerPickerCallbacks
    let onCheckout: SeatLayerPickerCheckoutHandler
    let onClose: SeatLayerPickerCloseHandler?
    let observesScenePhase: Bool
    @State private var reportedTheme: SeatLayerPickerThemeMode?
    @State private var reportedReady: ReadyInfo?
    @State private var reportedHold: SeatLayerPickerHold?
    @State private var phoneCartHeight = SeatLayerPickerSizeTokens.peekHeight
    @State private var cartRest = SeatLayerPickerCartRest()
    @State private var containerWidth: Double?
    @State private var containerHeight: Double?
    @State private var mapWidth: Double = 0
    @State private var mapHeight: Double?
    @State private var connectionAnchors = SeatLayerPickerConnectionAnchors()
    @State private var flightAnchors = SeatLayerPickerFlightAnchors()
    @State private var bottomSafeInset: Double = 0
    /// How far the foot of the screen is under the picker, for a card that
    /// stands on it.
    @State private var screenFoot: Double = 0
    /// How much of the map the card at its foot covers; 0 without one.
    @State private var cardCover: Double = 0
    @State private var previousRung: String?
    @State private var bookedTracker = SeatLayerPickerBookedTracker()
    @State private var framingGraceLapsed = false

    var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        let _ = presentation.startTables(askedBy: tableAsker)
        let _ = presentation.giveBackFullAreas(builders[.generalAdmissionPrompt] == nil)
        VStack(spacing: 0) {
            if style.options.chrome.header {
                SeatLayerPickerPartHost(.header) {
                    SeatLayerPickerHeader(
                        onClose: onClose == nil ? nil : requestClose,
                        compact: !usesWideLayout
                    )
                }
                // Identity remains readable at larger text sizes without
                // allowing global chrome to consume the compact viewport.
                // Decision surfaces below keep the user's full Dynamic Type.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            // A row of the column rather than chrome on the map: the prices
            // are the key to what the buyer is looking at, so they never sit
            // on top of it. The wide layout lists them in its side panel.
            if priceLegendVisible, !usesWideLayout {
                SeatLayerPickerPartHost(.legend) {
                    SeatLayerPickerPriceLegend(compact: true)
                }
                // A rail: it grows to `type.scaleClamp.rail`, and its band
                // with it.
                .dynamicTypeSize(...seatLayerPickerRailTypeCeiling)
            }
            ZStack {
                mapAndChrome(palette: palette)
                    .clipped()

                // A phone's card stands on the foot of the screen, under the
                // foot of the map, so nothing cuts it off there.
                if !usesWideLayout {
                    phoneSeatCardLayer
                    placesLayer
                    suiteRequestLayer
                }

                overlays(palette: palette)
                    .clipped()
            }
            // Chrome standing on the map is told its height. An open cart
            // region leaves the map its top line, so the map is never pushed
            // taller than the room it is given.
            .environment(\.seatLayerPickerMapHeight, mapHeight)
            .environment(\.seatLayerPickerWideLayout, usesWideLayout)
            .environment(\.seatLayerPickerChangesGuests, seatCardIsReadyMade)
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .preference(key: SeatLayerPickerMapWidthKey.self, value: geometry.size.width)
                        .preference(key: SeatLayerPickerMapHeightKey.self, value: geometry.size.height)
                }
            }
            .onPreferenceChange(SeatLayerPickerMapWidthKey.self) { width in
                if width > 0, width != mapWidth { mapWidth = width }
            }
            .onPreferenceChange(SeatLayerPickerMapHeightKey.self) { height in
                if height > 0, height != mapHeight { mapHeight = height }
            }
            .onPreferenceChange(SeatLayerPickerCardCoverKey.self) { cover in
                if cover != cardCover { cardCover = cover }
            }
            .seatLayerPickerFlightEnds(into: flightAnchors)
            .onPreferenceChange(SeatLayerPickerBlockedRegionsPreferenceKey.self) { entries in
                let anchors = SeatLayerPickerConnectionAnchors(entries)
                if anchors != connectionAnchors { connectionAnchors = anchors }
            }
            .seatLayerPickerBlockedRegions(interactionEnabled: !interactionBlocked)
        }
        .background(palette.background)
        .seatLayerPickerContainerMetrics(
            width: $containerWidth,
            height: $containerHeight,
            bottomSafeInset: keyboardHeld ? .constant(bottomSafeInset) : $bottomSafeInset
        )
        .seatLayerPickerScreenFoot(keyboardHeld ? .constant(screenFoot) : $screenFoot)
        .seatLayerPickerToastFeed()
        .seatLayerPickerConnectionFeed()
        .animation(
            seatLayerPickerAnimation(.enter, reduceMotion: reduceMotion),
            value: presentation.pendingSeat?.id
        )
        .animation(
            seatLayerPickerAnimation(.enter, reduceMotion: reduceMotion),
            value: presentation.activePrompt
        )
        .animation(
            seatLayerPickerAnimation(.dock, reduceMotion: reduceMotion),
            value: controller.snapshot?.map.focusedSectionId
        )
        .animation(
            seatLayerPickerAnimation(.immersive, reduceMotion: reduceMotion),
            value: chromeVisibility
        )
        .onChange(of: controller.phase, perform: reportReady)
        .onReceive(controller.chartLoads) { load in
            callbacks.onChartLoad?(load)
        }
        .onReceive(controller.selectionValidityChanges) { validity in
            callbacks.onSelectionValidityChanged?(validity)
        }
        .onReceive(controller.accessExpirations) { event in
            callbacks.onAccessExpired?(event)
        }
        .onReceive(controller.accessUnavailability) { event in
            callbacks.onAccessUnavailable?(event)
        }
        .onReceive(controller.selectedObjectUnavailability) { event in
            callbacks.onSelectedObjectUnavailable?(event)
        }
        .onReceive(presentation.seatSelections) { seat in
            callbacks.onSeatSelected?(seat)
        }
        .onReceive(presentation.seatRemovals) { label in
            callbacks.onSeatRemoved?(label)
        }
        .onReceive(presentation.seatViewOpenings) { seat in
            callbacks.onSeatViewOpened?(seat)
        }
        .onReceive(presentation.checkoutContinuations) { handoff in
            bookedTracker.handedOff(handoff)
            callbacks.onHoldTransition?(
                controller.snapshot?.hold.active == true ? controller.snapshot?.hold : nil,
                handoff
            )
            callbacks.onContinue?(handoff)
        }
        .onReceive(presentation.closures) { reason in
            callbacks.onClosed?(reason)
        }
        .onChange(of: controller.snapshot?.selection) { selection in
            if let selection { callbacks.onSelectionChanged?(selection) }
        }
        .onChange(of: controller.snapshot?.map.focusedSectionId) { sectionId in
            if let sectionId { callbacks.onSectionFocused?(sectionId) }
        }
        .onChange(of: controller.snapshot?.hold) { hold in
            reportHold(hold)
        }
        .onReceive(controller.holdExpirations) { _ in
            bookedTracker.holdExpired()
            callbacks.onHoldExpired?()
        }
        .onReceive(controller.bookings) { handoff in
            guard bookedTracker.said(handoff) else { return }
            callbacks.onBooked?(handoff)
        }
        .onChange(of: controller.snapshot?.map.rung) { rung in
            let previous = previousRung
            previousRung = rung
            collapseSheetIfMapTakesOver(previousRung: previous, rung: rung)
        }
        .onChange(of: presentation.pendingSeat?.id) { _ in
            collapseSheetIfMapTakesOver(previousRung: previousRung, rung: previousRung)
        }
        .onChange(of: presentation.candidateSeat?.id) { _ in
            collapseSheetIfMapTakesOver(previousRung: previousRung, rung: previousRung)
        }
        .onChange(of: presentation.activePrompt?.id) { _ in
            collapseSheetIfMapTakesOver(previousRung: previousRung, rung: previousRung)
        }
        .onChange(of: controller.lastError) { error in
            if let error { callbacks.onError?(error) }
        }
        .onAppear {
            reportReady(controller.phase)
            reportTheme(dark: palette.dark)
        }
        .onChange(of: palette.dark) { dark in reportTheme(dark: dark) }
        .onChange(of: scenePhase) { phase in
            guard observesScenePhase, controller.isReady else { return }
            let foreground: Bool
            switch phase {
            case .active: foreground = true
            case .background: foreground = false
            case .inactive: return
            @unknown default: return
            }
            Task { @MainActor in
                await controller.reconcileApplicationLifecycle(
                    foreground: foreground,
                    refreshOnResume: style.options.refreshOnResume
                )
            }
        }
        .task(id: controller.retries) {
            framingGraceLapsed = false
            try? await Task.sleep(
                nanoseconds: UInt64(seatLayerPickerMapFramingGraceMs) * 1_000_000
            )
            framingGraceLapsed = true
        }
        .task(id: viewportInsetKey) {
            guard controller.isReady else { return }
            try? await controller.setViewportInsets(viewportInsets)
        }
    }

    /// The map, and what stands on it.
    private func mapAndChrome(palette: SeatLayerPickerPalette) -> some View {
        ZStack {
            SeatLayerPickerPartHost(.map) { map(palette: palette) }
            .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
            .background(palette.mapBackground)
            .accessibilityIdentifier("seatlayer-map")
            .accessibilityHidden(chromeBlocked)

            if floorRailVisible {
                VStack(spacing: 0) {
                    SeatLayerPickerPartHost(.floorStrip) {
                        SeatLayerPickerFloorStrip(compact: true)
                    }
                    .padding(.top, decision.levelsOnTopLine
                        ? decision.anchorPlan.topLineLevelsTop(
                            stripHeight: SeatLayerPickerFloorStrip.height(
                                compact: true,
                                railScale: seatLayerPickerRailScale(dynamicTypeSize)
                            )
                        )
                        : decision.anchorPlan.leadingRailTop)
                    .padding(.leading, decision.levelsOnTopLine ? topLineRoom.leading : 0)
                    .padding(.trailing, decision.levelsOnTopLine ? topLineRoom.trailing : 0)
                    .dynamicTypeSize(...seatLayerPickerRailTypeCeiling)
                    Spacer(minLength: 0)
                }
                .allowsHitTesting(!chromeBlocked)
                .accessibilityHidden(chromeBlocked)
            }

            chrome(palette: palette)
                .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
                .allowsHitTesting(!chromeBlocked)
                .accessibilityHidden(chromeBlocked)

            if decision.levelButtonVisible {
                SeatLayerPickerLevelLayer(
                    bottomLift: bottomChromeHeight + levelButtonLift,
                    asking: decisionVisible || cardIsUp
                )
                .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
                .allowsHitTesting(!chromeBlocked)
                .accessibilityHidden(chromeBlocked)
            }

            if usesWideLayout {
                if !immersiveInspectionVisible, style.options.chrome.confirmCard {
                    // The panel beside the map stays as it is; only the
                    // map asks.
                    SeatLayerPickerWideSeatCardLayer(
                        topInset: topChromeHeight,
                        bottomInset: bottomChromeHeight
                    )
                    .padding(.trailing, wideRailWidth)
                    .accessibilitySortPriority(100)
                }
                placesLayer
                suiteRequestLayer
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The phone's card for a seat, over a veil with a hole where the seat is.
    /// The map lifts the seat into the band the card leaves, so one layer owns
    /// all three.
    @ViewBuilder
    private var phoneSeatCardLayer: some View {
        // A page that has failed has nothing to ask about.
        if !immersiveInspectionVisible, style.options.chrome.confirmCard, !statusOverlayVisible {
            SeatLayerPickerSeatCardLayer(
                topInset: topChromeHeight,
                bottomInset: bottomChromeHeight
            )
            // An app's own card brings a shape of its own, for any place.
            .onScreenFoot(builders[.confirmCard] == nil ? screenFoot : nil)
            .environment(\.seatLayerPickerOwnSheetHeight, ownSheetHeight)
            .accessibilitySortPriority(100)
        }
    }

    /// What stands over the map, its chrome and its cards.
    private func overlays(palette: SeatLayerPickerPalette) -> some View {
        ZStack {
            if let prompt = presentation.activePrompt, asksItself(prompt) {
                promptLayer(prompt, palette: palette)
            }

            if chromeVisibility.venue3D, style.options.chrome.venue3D {
                SeatLayerPickerPartHost(.venue3D) {
                    SeatLayerVenue3D(
                        topInset: decision.sceneTopLine,
                        bottomInset: bottomOverlayControlInset,
                        showsMapBackControl: !showsBuyerViewControl,
                        showsSceneControls: !decision.sceneControls
                    )
                }
                .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
                .allowsHitTesting(!sceneBlocked)
                .accessibilityHidden(sceneBlocked)
                // A seat card sends away the controls at the foot of the
                // scene, which know that themselves.
                .opacity(presentation.activePrompt == nil ? 1 : 0)
            }
            if chromeVisibility.panorama, style.options.chrome.seatViewChrome {
                SeatLayerPickerPartHost(.seatViewChrome) {
                    SeatLayerSeatViewChrome(
                        topInset: 10,
                        bottomInset: bottomOverlayControlInset
                    )
                }
                .allowsHitTesting(false)
                .accessibilityHidden(interactionBlocked)
                .opacity(decisionVisible ? 0 : 1)
            }

            SeatLayerPickerPartHost(.toast) {
                SeatLayerPickerToastBand(
                    // Above the card, never under it: a message is the
                    // reply to the press that opened the card.
                    bottomInset: max(
                        messageFoot(levelButton: decision.levelButtonVisible && !cardIsUp),
                        cardCover
                    ),
                    lifted: decisionVisible && cardCover == 0
                )
            }

            requiredTruthChrome
                .dynamicTypeSize(...seatLayerPickerRailTypeCeiling)

            if !chromeVisibility.panorama, !immersiveInspectionVisible {
                SeatLayerPickerConnectionLayer(
                    anchors: connectionAnchors,
                    fallbackTop: primaryChromeHeight + 4,
                    wide: usesWideLayout,
                    levelsOnLine: decision.levelsOnTopLine,
                    sceneRow: sceneRowBottom
                )
                .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }

            if usesWideLayout {
                sidePanel(palette: palette)
            }

            // Over the panel, where a tablet's ticket lands.
            if let flight = presentation.selectionFlight,
               let flightColor = selectionFlightColor(flight, palette: palette) {
                SeatLayerPickerSelectionFlightOverlay(
                    moment: flight,
                    color: flightColor,
                    layout: usesWideLayout ? .wide : .phone,
                    reduceMotion: reduceMotion,
                    anchors: flightAnchors
                )
                .id(flight.id)
            }

            // Over the map alone: beside it the panel keeps its own shape
            // while the event loads.
            statusOverlay
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
                .allowsHitTesting(statusOverlayVisible || statusPart != nil)
                .animation(
                    seatLayerPickerAnimation(.enter, reduceMotion: reduceMotion),
                    value: awaitingFraming
                )

            // A decision surface takes the whole map: its scrim covers the
            // page, and on iOS the tap that dismisses it reaches the page
            // as well unless the runtime is standing guard first.
            SeatLayerPickerMapCover(key: "decision", active: decisionVisible)

            if controller.accessPanelReason != nil {
                SeatLayerPickerPartHost(.accessPanel) {
                    SeatLayerPickerAccessPanel(
                        hostIsListening: callbacks.onAccessUnavailable != nil
                    )
                }
            }

            if style.options.showBookedOverlay, let booked = bookedTracker.booked {
                SeatLayerPickerPartHost(.bookedOverlay) {
                    SeatLayerPickerBookedOverlay(
                        handoff: booked,
                        countText: presentation.checkoutCountText
                    ) {
                        bookedTracker.reset()
                        presentation.resumeAfterCheckout()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func chrome(palette: SeatLayerPickerPalette) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if style.options.chrome.showDockBar, chromeVisibility.dock {
                SeatLayerPickerPartHost(.dockBar) { SeatLayerPickerDockBar() }
            }
            if style.options.chrome.cartSheet,
               chromeVisibility.cart,
               !usesWideLayout {
                SeatLayerPickerPartHost(.cartSheet) {
                    SeatLayerPickerCartSheet(onCheckout: onCheckout)
                }
                .background {
                    // The picker's own sheet says where it will stand.
                    if builders[.cartSheet] != nil {
                        GeometryReader { geometry in
                            Color.clear.preference(
                                key: SeatLayerPickerCartHeightPreferenceKey.self,
                                value: geometry.size.height
                            )
                        }
                    }
                }
                .onPreferenceChange(SeatLayerPickerCartHeightPreferenceKey.self) { height in
                    guard builders[.cartSheet] != nil, height.isFinite, height > 0 else { return }
                    phoneCartHeight = height
                }
                .onPreferenceChange(SeatLayerPickerCartRestKey.self, perform: followSheet)
            }
        }

        // One column, and the accessibility disc is its head: the filters, the
        // camera and the way back are one subject in one place rather than a
        // stack in one corner and a lone disc in the other.
        // Over a 3D scene that names its places it stands too. In any other 3D
        // venue only the Map | 3D control is left of it. A host's own controls
        // are not drawn in 3D.
        if style.options.chrome.mapControls,
           chromeVisibility.mapControls
           || decision.sceneControls
           || (chromeVisibility.venue3D && showsBuyerViewControl && builders[.mapControls] == nil) {
            SeatLayerPickerPartHost(.mapControls) {
                SeatLayerPickerMapControls(
                    // Everything the ready layout draws along the bottom of
                    // the map — the phone's ticket sheet, a mounted dock and
                    // the safe inset one of them absorbed. The column stands
                    // clear of all of it; a plan that counted only the dock
                    // put the whole-venue disc on top of the sheet.
                    bottomInset: bottomChromeHeight,
                    includeBuyerViewControl: showsBuyerViewControl
                )
            }
            // The controls step aside for a card themselves. A host's own do
            // not know of it.
            .opacity(presentation.activePrompt != nil
                || ((decisionVisible || suiteIsAsked) && builders[.mapControls] != nil) ? 0 : 1)
            .allowsHitTesting(!decisionVisible && !suiteIsAsked)
        }
    }

    /// The page. It shows the venue while it builds the map, but not under a
    /// loading picture of the app's own, which stays over it.
    private func map(palette: SeatLayerPickerPalette) -> SeatLayerPickerMap {
        SeatLayerPickerMap(
            configuration: configuration,
            options: mapOptions,
            controller: controller,
            themeMode: palette.dark ? .dark : .light,
            mapTheme: palette.mapTheme,
            showVenueWhileLoading: builders[.loading] == nil
        )
        .covered(by: decision.venueInsets)
        .shown(in3D: controller.snapshot?.map.isVenue3D == true)
        .spoken(asOneElement: controller.mapIsOneElement(voiceOver: voiceOver)
            ? SeatLayerPickerMapWords(
                strings: style.strings,
                event: controller.snapshot?.event
            )
            : nil)
    }

    /// This layout has the card of a suite sold on request, so it asks for such
    /// suites unless the app has said otherwise.
    private var mapOptions: SeatLayerPickerOptions {
        var options = style.options
        options.suiteRequests = options.asksForSuites(readyMadeLayout: true)
        return options
    }

    /// The card of a suite sold on request. Beside the wide panel it stands at
    /// the foot of the map, since the page names no point for it to stand
    /// beside.
    private var suiteRequestLayer: some View {
        SeatLayerPickerSuiteRequestLayer(
            topInset: topChromeHeight,
            bottomInset: bottomChromeHeight,
            screenFoot: usesWideLayout || builders[.suiteRequest] != nil ? nil : screenFoot
        )
        .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
        .accessibilitySortPriority(100)
        .onChange(of: controller.suiteRequest?.id) { _ in
            collapseSheetIfMapTakesOver(previousRung: previousRung, rung: previousRung)
        }
    }

    /// The card of a standing area, or of a table that the seat card does not ask
    /// about. A page that has failed has nothing to ask about.
    private var placesLayer: some View {
        let prompt = presentation.activePrompt.flatMap {
            asksItself($0) || seatCardAsks($0) ? nil : $0
        }
        return SeatLayerPickerPlacesLayer(
            prompt: statusOverlayVisible ? nil : prompt,
            topInset: topChromeHeight,
            bottomInset: bottomChromeHeight,
            screenFoot: usesWideLayout ? nil : screenFoot
        )
        .environment(\.seatLayerPickerOwnSheetHeight, ownSheetHeight)
        .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
        .accessibilitySortPriority(100)
        .onAppear { presentation.letTablesBeAsked(by: tableAsker) }
        .onChange(of: tableAsker) { presentation.letTablesBeAsked(by: $0) }
    }

    /// Whether the seat card here is the ready-made one, on every width.
    private var seatCardIsReadyMade: Bool {
        style.options.chrome.confirmCard
            && builders[.confirmCard] == nil && builders[.seatConfirmation] == nil
    }

    private var tableAsker: SeatLayerPickerTableAsker {
        seatLayerPickerTableAsker(
            readyMadeSeatCard: seatCardIsReadyMade,
            confirmSelection: style.options.confirmSelection,
            ownTablePrompt: builders[.tablePrompt] != nil
        )
    }

    /// Whether `prompt` is about to be the seat card's question.
    private func seatCardAsks(_ prompt: SeatLayerPickerPrompt) -> Bool {
        guard case .table = prompt else { return false }
        return tableAsker == .card
    }

    /// Whether `prompt` is a part of the app's, with a shape of its own, and stands
    /// on the map as it is.
    private func asksItself(_ prompt: SeatLayerPickerPrompt) -> Bool {
        switch prompt {
        case .generalAdmission: return builders[.generalAdmissionPrompt] != nil
        case .table: return builders[.tablePrompt] != nil
        }
    }

    /// A question with a shape of its own, over a wash. The 3D scene keeps its
    /// colours, and beside the map the wide panel stays as it is.
    @ViewBuilder
    private func promptLayer(
        _ prompt: SeatLayerPickerPrompt,
        palette: SeatLayerPickerPalette
    ) -> some View {
        SeatLayerPickerMapWash(
            color: chromeVisibility.venue3D
                ? Color.clear
                : palette.background.opacity(SeatLayerPickerTransparency.scrimOpacity(
                    requested: 0.48,
                    reduceTransparency: reduceTransparency
                )),
            sheetHeight: ownSheetHeight
        )
        .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
        decisionSurface {
            switch prompt {
            case .generalAdmission(let area):
                SeatLayerPickerPartHost(.generalAdmissionPrompt) {
                    SeatLayerPickerGeneralAdmissionPrompt(area: area)
                }
            case .table(let table):
                SeatLayerPickerPartHost(.tablePrompt) {
                    SeatLayerPickerTablePrompt(table: table)
                }
            }
        }
        .padding(.trailing, usesWideLayout ? wideRailWidth : 0)
        .transition(.scale(scale: 0.965).combined(with: .opacity))
    }

    /// The wide layout's side panel, at the trailing edge of the map.
    private func sidePanel(palette: SeatLayerPickerPalette) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            SeatLayerPickerWidePanel(
                palette: palette,
                pricesVisible: priceLegendVisible,
                floorStripVisible: decision.panelFloorStripVisible,
                besideMap: !chromeVisibility.immersive,
                onCheckout: onCheckout
            )
            .frame(width: wideRailWidth)
            .frame(maxHeight: .infinity)
            .background(palette.surface)
            .overlay(alignment: .leading) {
                Rectangle().fill(palette.divider).frame(width: 1)
            }
            // Read whole, and after the map: a question over the map is never
            // heard between two headings of the panel.
            .accessibilityElement(children: .contain)
        }
        .accessibilitySortPriority(-1)
        .accessibilityHidden(interactionBlocked)
        .allowsHitTesting(!interactionBlocked)
    }

    @ViewBuilder
    private var requiredTruthChrome: some View {
        ZStack {
            if isTestMode {
                if chromeVisibility.panorama {
                    VStack {
                        Spacer(minLength: 0)
                        HStack {
                            SeatLayerPickerTestModeIndicator()
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, bottomChromeHeight + 6)
                    }
                } else {
                    VStack {
                        HStack {
                            SeatLayerPickerTestModeIndicator()
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, testBadgeStart)
                        .padding(.trailing, 10)
                        .padding(.top, testBadgeTop)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Beside the way back out of a section, which has the same corner.
    private var testBadgeStart: Double {
        guard decision.backDiscInCorner else { return 10 }
        return SeatLayerPickerSizeTokens.mapAnchorInset
            + SeatLayerPickerSizeTokens.mapControlSize
            + SeatLayerPickerSizeTokens.mapAnchorGap
    }

    private var testBadgeTop: Double {
        if decision.testChipUnderControl { return decision.anchorPlan.leadingRailTop }
        return decision.anchorPlan.testBadgeTop(
            floorStripHeight: floorRailVisible && !decision.levelsOnTopLine
                ? SeatLayerPickerFloorStrip.height(
                    compact: true,
                    railScale: seatLayerPickerRailScale(dynamicTypeSize)
                )
                : nil
        )
    }

    @ViewBuilder
    private var statusOverlay: some View {
        switch statusPart {
        case .loading:
            // One branch from the first moment to the first framing, so the
            // view keeps its state and its motion never starts again.
            SeatLayerPickerPartHost(.loading) { loadingView }
                .transition(.opacity)
        case .error:
            SeatLayerPickerPartHost(.error) { SeatLayerPickerErrorView() }
        case .empty:
            SeatLayerPickerPartHost(.empty) { SeatLayerPickerEmptyView() }
        case .none:
            EmptyView()
        }
    }

    private var statusPart: SeatLayerPickerStatusPart? {
        SeatLayerPickerStatusPart(
            phase: controller.phase,
            chartFailed: controller.chartLoadFailure != nil,
            awaitingFraming: awaitingFraming,
            inventory: inventoryStatus
        )
    }

    /// The cart row stands at the foot of the map here, under the loading view.
    private var loadingView: some View {
        SeatLayerPickerLoadingView()
            .environment(\.seatLayerPickerLoadingFoot, bottomChromeHeight)
    }

    /// Whether the venue is being held back for its first framing.
    ///
    /// Bounded by `seatLayerPickerMapFramingGrace`, because a runtime that
    /// never answers a viewport report must not be able to hold a buyer on a
    /// loading screen.
    private var awaitingFraming: Bool {
        controller.isReady && !controller.mapFramed && !framingGraceLapsed
    }

    /// Immutable inputs for the layout decisions. Everything the ready layout
    /// needs to lay itself out arrives through this one value.
    private var layoutContext: SeatLayerPickerLayoutContext {
        SeatLayerPickerLayoutContext(
            snapshot: controller.snapshot,
            bundle: controller.bundleInfo,
            seatView: controller.seatView,
            phase: controller.phase,
            supportsVenue3D: controller.supportsVenue3D,
            options: style.options,
            pendingSeatId: presentation.pendingSeat?.id,
            hasActivePrompt: presentation.activePrompt != nil,
            isRegularWidth: horizontalSizeClass == .regular,
            isRegularHeight: verticalSizeClass != .compact,
            isAccessibilityTypeSize: dynamicTypeSize.isAccessibilitySize,
            phoneCartHeight: phoneCartHeight,
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            levelsFitTopLine: levelsFitTopLine,
            chipFitsTopLine: chipFitsTopLine,
            railScale: seatLayerPickerRailScale(dynamicTypeSize),
            bottomSafeInset: bottomSafeInset,
            lineSpeaks: controller.lineShape.speaks,
            supportsFloorStack: controller.supportsFloorStack,
            hostFloorStrip: builders[.floorStrip] != nil,
            hostFloorSelector: builders[.floorSelector] != nil,
            hostMapControls: builders[.mapControls] != nil,
            isRightToLeft: layoutDirection == .rightToLeft
        )
    }

    private var cardIsUp: Bool {
        seatLayerPickerCardIsUp(
            presentation: presentation,
            controller: controller,
            options: style.options
        )
    }

    /// The colour-blind toggle, where a host puts it in the phone's leading
    /// corner, or the 3D scene's own row of buttons. The level button stands
    /// over it.
    private var levelButtonLift: Double {
        let chrome = style.options.chrome
        if chromeVisibility.venue3D, !decision.sceneControls {
            return chrome.venue3D
                ? SeatLayerPickerSizeTokens.minimumHitTarget + SeatLayerPickerSizeTokens.mapAnchorGap
                : 0
        }
        guard !usesWideLayout, chrome.mapControls, chrome.showsColorblind(wide: false),
              accessibilityAvailability.colorblind else { return 0 }
        return SeatLayerPickerSizeTokens.minimumHitTarget + SeatLayerPickerSizeTokens.mapAnchorGap
    }

    /// What a message on the map stands over. On a phone it is as wide as the
    /// map, and would cover the words of the level button.
    private func messageFoot(levelButton: Bool) -> Double {
        guard levelButton, !usesWideLayout else { return bottomChromeHeight }
        return bottomChromeHeight + levelButtonLift
            + seatLayerPickerLevelButtonReach
    }

    /// Whether the levels' pill fits on the map's top line, at the widths the
    /// test chip, the Map | 3D control and the pill were last drawn at.
    private var levelsFitTopLine: Bool {
        let rightToLeft = layoutDirection == .rightToLeft
        return seatLayerPickerLevelsFitTopLine(
            mapWidth: mapWidth,
            testChip: connectionAnchors.testChip.map {
                seatLayerPickerLeadingFrame($0, mapWidth: mapWidth, rightToLeft: rightToLeft)
            },
            viewMode: connectionAnchors.viewMode.map {
                seatLayerPickerLeadingFrame($0, mapWidth: mapWidth, rightToLeft: rightToLeft)
            },
            pillWidth: Double(connectionAnchors.floorRail?.width ?? 0)
        )
    }

    private var chipFitsTopLine: Bool {
        seatLayerPickerChipFitsTopLine(
            chipWidth: connectionAnchors.testChip.map { Double($0.width) },
            viewMode: connectionAnchors.viewMode.map {
                seatLayerPickerLeadingFrame(
                    $0,
                    mapWidth: mapWidth,
                    rightToLeft: layoutDirection == .rightToLeft
                )
            }
        )
    }

    /// The room the test chip and the Map | 3D control take at either end of
    /// the top line, in leading-edge terms, so the levels stand between them.
    private var topLineRoom: (leading: Double, trailing: Double) {
        let rightToLeft = layoutDirection == .rightToLeft
        let gap = SeatLayerPickerSizeTokens.mapAnchorGap
        let chip = connectionAnchors.testChip.map {
            seatLayerPickerLeadingFrame($0, mapWidth: mapWidth, rightToLeft: rightToLeft)
        }
        let control = connectionAnchors.viewMode.map {
            seatLayerPickerLeadingFrame($0, mapWidth: mapWidth, rightToLeft: rightToLeft)
        }
        return (
            leading: chip.map { Double($0.maxX) + gap } ?? 10,
            trailing: control.map { mapWidth - Double($0.minX) + gap } ?? 10
        )
    }

    private var decision: SeatLayerPickerLayoutDecision {
        SeatLayerPickerLayoutDecision(layoutContext)
    }

    private var topChromeHeight: Double { decision.topChromeHeight }

    private var primaryChromeHeight: Double { decision.primaryChromeHeight }

    private var bottomChromeHeight: Double { decision.bottomChromeHeight }

    private var viewportInsets: SeatLayerPickerViewportInsets { decision.viewportInsets }

    private var viewportInsetKey: String { decision.viewportInsetKey }

    private var chromeVisibility: SeatLayerPickerChromeVisibility { decision.chromeVisibility }

    private var accessibilityAvailability: SeatLayerPickerAccessibilityAvailability {
        decision.accessibilityAvailability
    }

    private var showsBuyerViewControl: Bool { decision.showsBuyerViewControl }

    private var priceLegendVisible: Bool { decision.priceLegendVisible }

    private var floorRailVisible: Bool { decision.floorRailVisible }

    private var isTestMode: Bool { decision.isTestMode }


    /// Where the 3D scene's own row ends, while the way back from a seat to the
    /// venue stands in it.
    private var sceneRowBottom: Double? {
        guard chromeVisibility.venue3D, style.options.chrome.venue3D,
              controller.snapshot?.map.view3DTargetSeatId != nil else { return nil }
        return decision.sceneTopLine + max(
            SeatLayerPickerSizeTokens.immersiveBackPillHeight,
            SeatLayerPickerSizeTokens.minimumHitTarget
        )
    }

    private var bottomOverlayControlInset: Double { decision.bottomOverlayControlInset }

    private var decisionVisible: Bool { decision.decisionVisible }

    /// Whether the phone's ticket sheet is drawn.
    private var phoneCartSheetVisible: Bool {
        style.options.chrome.cartSheet && chromeVisibility.cart && !usesWideLayout
    }

    /// How tall the picker's own ticket sheet stands at the foot of the map: a
    /// wash over the map ends at it. An app's own sheet has its own shape.
    private var ownSheetHeight: Double {
        phoneCartSheetVisible && builders[.cartSheet] == nil ? phoneCartHeight : 0
    }

    /// The map's own controls stand on the sheet, and go up and down with it.
    private func followSheet(_ rest: SeatLayerPickerCartRest) {
        guard builders[.cartSheet] == nil, rest.height.isFinite, rest.height > 0 else { return }
        let moves = cartRest.height > 0 && rest.place != cartRest.place && !rest.place.held
        cartRest = rest
        withAnimation(moves ? seatLayerPickerSheetSpring(speed: rest.speed, reduceMotion: reduceMotion) : nil) {
            phoneCartHeight = rest.height
        }
    }

    /// The sheet never opens itself and it gives the map back the moment the
    /// buyer goes back to it.
    private func collapseSheetIfMapTakesOver(previousRung: String?, rung: String?) {
        guard seatLayerPickerSheetShouldCollapse(
            detent: presentation.sheetDetent,
            cardIsUp: presentation.pendingSeat != nil || presentation.candidateSeat != nil
                || presentation.receipt != nil || presentation.activePrompt != nil
                || suiteIsAsked,
            previousRung: previousRung,
            rung: rung
        ) else { return }
        presentation.sheetDetent = .peek
    }

    private var statusOverlayVisible: Bool { decision.statusOverlayVisible }

    private var interactionBlocked: Bool { decision.interactionBlocked }

    /// Whether the card of a suite sold on request is up.
    private var suiteIsAsked: Bool {
        seatLayerPickerAskedSuite(controller, options: style.options) != nil
    }

    /// The chrome on the map takes no press while any card is up. The map takes
    /// them still beside a suite's card, which covers nothing.
    private var chromeBlocked: Bool { interactionBlocked || suiteIsAsked }

    private var sceneBlocked: Bool { decision.sceneBlocked || suiteIsAsked }

    private var immersiveInspectionVisible: Bool { decision.immersiveInspectionVisible }

    private var inventoryStatus: SeatLayerPickerInventoryStatus { decision.inventoryStatus }

    private var usesWideLayout: Bool { decision.usesWideLayout }

    private var wideRailWidth: Double { decision.wideRailWidth }

    private func selectionFlightColor(
        _ flight: SeatLayerPickerSelectionFlightMoment,
        palette: SeatLayerPickerPalette
    ) -> Color? {
        guard !reduceMotion else { return nil }
        let hex = controller.snapshot?.categories.first {
            $0.key == flight.categoryKey
        }?.color
        return hex.flatMap(UIColor.init(slHex:)).map(Color.init(uiColor:)) ?? palette.accent
    }

    private func requestClose() {
        Task { @MainActor in
            await presentation.close(using: onClose, reason: .closeButton)
        }
    }

    private func decisionSurface<Content: View>(
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        GeometryReader { geometry in
            if dynamicTypeSize.isAccessibilitySize {
                content()
                    .padding(
                        .top,
                        decisionTruthTopReserve
                    )
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    content()
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: geometry.size.height)
                }
            }
        }
    }

    private var decisionTruthTopReserve: Double { decision.decisionTruthTopReserve }

    private func reportTheme(dark: Bool) {
        let mode: SeatLayerPickerThemeMode = dark ? .dark : .light
        guard reportedTheme != mode else { return }
        reportedTheme = mode
        callbacks.onThemeResolved?(mode)
    }

    private func reportHold(_ hold: SeatLayerPickerHold?) {
        guard hold != reportedHold else { return }
        reportedHold = hold
        if let hold { callbacks.onHoldChanged?(hold) }
        callbacks.onHoldTransition?(hold?.active == true ? hold : nil, nil)
    }

    private func reportReady(_ phase: SeatLayerPickerPhase) {
        guard case .ready(let info) = phase else {
            reportedReady = nil
            return
        }
        guard reportedReady == nil else { return }
        reportedReady = info
        callbacks.onReady?(info)
    }
}

private struct SeatLayerPickerCartHeightPreferenceKey: PreferenceKey {
    static var defaultValue: Double = SeatLayerPickerSizeTokens.peekHeight

    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}
#endif
