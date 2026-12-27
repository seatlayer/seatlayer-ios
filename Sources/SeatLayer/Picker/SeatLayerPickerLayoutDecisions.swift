import Foundation

/// Fixed chrome band heights the ready layout reserves above and below the map.
enum SeatLayerPickerReadyMetrics {
    static let topRailHeight = 44.0
    static let floorRailHeight = 44.0
    static let truthBandHeight = 26.0
    static let immersiveControlBandHeight = 52.0
    /// A scene's own controls over whatever stands at the screen's foot.
    static let immersiveControlInset = 10.0
    static let accessibilityDockBarHeight = 72.0

    /// The price legend's band: it and its chips grow with the rails' text.
    static func topRailHeight(railScale: Double) -> Double {
        topRailHeight * railScale
    }

    /// The levels' band: the chips grow with the rails' text, and the air
    /// around them stays.
    static func floorRailHeight(railScale: Double) -> Double {
        floorRailHeight + SeatLayerPickerSizeTokens.floorChipHeight * (railScale - 1)
    }
    static let wideRailWidth = SeatLayerPickerSizeTokens.widePanelWidth
    static let accessibilityWideRailWidth = 380.0
}

/// Every immutable fact the ready layout needs in order to decide what the
/// picker shows. Kept free of SwiftUI so the decisions can be exercised by the
/// macOS unit suite, which never compiles a view file.
/// How long the venue may be held back waiting to be framed.
///
/// The insets normally settle on the frame after the first snapshot; this is
/// the backstop for a runtime that never answers.
let seatLayerPickerMapFramingGraceMs = 700

struct SeatLayerPickerLayoutContext: Sendable, Equatable {
    var snapshot: SeatLayerPickerSnapshot?
    var bundle: BundleInfo?
    var seatView: SeatLayerSeatView?
    var phase: SeatLayerPickerPhase
    var supportsVenue3D: Bool
    var options: SeatLayerPickerOptions
    var pendingSeatId: String?
    var hasActivePrompt: Bool
    var isRegularWidth: Bool
    /// The vertical size class. An iPhone held sideways is regular in width
    /// and compact in height; only a box regular both ways is a tablet's.
    var isRegularHeight: Bool
    var isAccessibilityTypeSize: Bool
    var phoneCartHeight: Double
    /// The picker's OWN measured container width, never the device or the
    /// window. Nil before the first layout pass, where the size class is the
    /// only reading there is.
    var containerWidth: Double?
    /// The same box's height, measured with its width.
    var containerHeight: Double?
    /// Whether the levels' pill, at its measured width, fits on the map's top
    /// line between the test chip and the Map | 3D control.
    var levelsFitTopLine: Bool
    /// Whether the test chip, at its measured width, fits on that line beside
    /// the control.
    var chipFitsTopLine: Bool
    /// How far the rails' text has grown (`type.scaleClamp.rail`, 1 at the
    /// platform's default size). The rails' bands grow with it.
    var railScale: Double
    /// The bottom safe inset, absorbed once by whichever surface owns the
    /// bottom edge.
    var bottomSafeInset: Double
    /// Whether the event's waiting line speaks: the map is then not covered by
    /// the word that sales are closed.
    var lineSpeaks: Bool
    /// Whether the page can take a choice from the strip of levels.
    var supportsFloorStack: Bool
    /// Whether the host draws its own strip of levels, and its own button.
    var hostFloorStrip: Bool
    var hostFloorSelector: Bool
    /// Whether the host draws its own map controls. They stay on the map.
    var hostMapControls: Bool
    var isRightToLeft: Bool

    init(
        snapshot: SeatLayerPickerSnapshot?,
        bundle: BundleInfo?,
        seatView: SeatLayerSeatView?,
        phase: SeatLayerPickerPhase,
        supportsVenue3D: Bool,
        options: SeatLayerPickerOptions,
        pendingSeatId: String?,
        hasActivePrompt: Bool,
        isRegularWidth: Bool,
        isRegularHeight: Bool = true,
        isAccessibilityTypeSize: Bool,
        phoneCartHeight: Double,
        containerWidth: Double? = nil,
        containerHeight: Double? = nil,
        levelsFitTopLine: Bool = false,
        chipFitsTopLine: Bool = true,
        railScale: Double = 1,
        bottomSafeInset: Double = 0,
        lineSpeaks: Bool = false,
        supportsFloorStack: Bool = true,
        hostFloorStrip: Bool = false,
        hostFloorSelector: Bool = false,
        hostMapControls: Bool = false,
        isRightToLeft: Bool = false
    ) {
        self.snapshot = snapshot
        self.bundle = bundle
        self.seatView = seatView
        self.phase = phase
        self.supportsVenue3D = supportsVenue3D
        self.options = options
        self.pendingSeatId = pendingSeatId
        self.hasActivePrompt = hasActivePrompt
        self.isRegularWidth = isRegularWidth
        self.isRegularHeight = isRegularHeight
        self.isAccessibilityTypeSize = isAccessibilityTypeSize
        self.phoneCartHeight = phoneCartHeight
        self.containerWidth = containerWidth
        self.containerHeight = containerHeight
        self.levelsFitTopLine = levelsFitTopLine
        self.chipFitsTopLine = chipFitsTopLine
        self.railScale = max(1, railScale)
        self.bottomSafeInset = max(0, bottomSafeInset)
        self.lineSpeaks = lineSpeaks
        self.supportsFloorStack = supportsFloorStack
        self.hostFloorStrip = hostFloorStrip
        self.hostFloorSelector = hostFloorSelector
        self.hostMapControls = hostMapControls
        self.isRightToLeft = isRightToLeft
    }
}

/// What stands over the map in the place of the venue.
enum SeatLayerPickerStatusPart: Equatable, Sendable {
    case loading
    case error
    case empty

    /// Nil while the venue itself is to be seen, also while sales are closed:
    /// the buyer can look around, and the cart says why nothing can be bought.
    ///
    /// - Parameters:
    ///   - chartFailed: Ready over a venue that never drew. The blank map it
    ///     would otherwise leave is the one state a buyer cannot act on and
    ///     cannot get out of.
    ///   - awaitingFraming: Ready, but the renderer has not been told what the
    ///     chrome covers yet: revealing now shows the venue at one framing and
    ///     re-fits it in front of the buyer, which reads as the screen loading
    ///     twice.
    init?(
        phase: SeatLayerPickerPhase,
        chartFailed: Bool,
        awaitingFraming: Bool,
        inventory: SeatLayerPickerInventoryStatus
    ) {
        switch phase {
        case .idle, .loading:
            self = .loading
        case .failed:
            self = .error
        case .ready:
            if chartFailed {
                self = .error
            } else if awaitingFraming {
                self = .loading
            } else if inventory == .soldOut {
                self = .empty
            } else {
                return nil
            }
        case .destroyed:
            return nil
        }
    }
}

/// Read-only layout facts derived once per body pass. Views read these; no
/// view recomputes them, so a component can be moved between files without
/// carrying layout arithmetic with it.
struct SeatLayerPickerLayoutDecision: Sendable, Equatable {
    let chromeVisibility: SeatLayerPickerChromeVisibility
    let accessibilityAvailability: SeatLayerPickerAccessibilityAvailability
    let usesWideLayout: Bool
    let wideRailWidth: Double
    let isTestMode: Bool
    let priceLegendVisible: Bool
    let showsBuyerViewControl: Bool
    let topRailVisible: Bool
    /// Whether the strip of levels stands on the map.
    let floorRailVisible: Bool
    /// Whether it stands in the wide layout's side panel, and whether the
    /// small button on the map offers the levels.
    let panelFloorStripVisible: Bool
    let levelButtonVisible: Bool
    /// Whether the map's own column of buttons stands over the 3D scene, where
    /// the page names the scene's places and no seat is the target. The scene's
    /// own row of zoom buttons is then left out.
    let sceneControls: Bool
    /// Held sideways the map is short, so the levels stand on its top line,
    /// between the test chip and the Map | 3D control, where all three fit.
    let levelsOnTopLine: Bool
    let truthBandVisibleAtTop: Bool
    /// On a map too narrow for the test chip beside the Map | 3D control, the
    /// chip goes under the control.
    let testChipUnderControl: Bool
    /// The way back out of a section stands in the map's leading corner, where
    /// the test chip would otherwise start.
    let backDiscInCorner: Bool
    let primaryChromeHeight: Double
    let topChromeHeight: Double
    /// Where the 3D scene's own top line starts, with its way back: under the
    /// Map | 3D control and the test badge, which share the line above it.
    let sceneTopLine: Double
    let bottomChromeHeight: Double
    let viewportInsets: SeatLayerPickerViewportInsets
    let viewportInsetKey: String
    /// What `viewportInsets` will say once the map is there, for the blocks the
    /// page draws before it.
    let venueInsets: SeatLayerPickerVenueInsets
    let bottomOverlayControlInset: Double
    let decisionVisible: Bool
    let decisionTruthTopReserve: Double
    let immersiveInspectionVisible: Bool
    let inventoryStatus: SeatLayerPickerInventoryStatus
    let statusOverlayVisible: Bool
    let interactionBlocked: Bool
    /// Whether the controls over the 3D scene take no press. They take them
    /// beside a seat's card: the way back from its view is one press.
    let sceneBlocked: Bool
    /// Whether a host opted into the section dock AND it is drawn right now.
    let dockMounted: Bool
    /// What the map's anchor regions measure against.
    let anchorPlan: SeatLayerPickerAnchorPlan

    init(_ context: SeatLayerPickerLayoutContext) {
        let snapshot = context.snapshot
        let options = context.options
        let chrome = options.chrome

        let immersive = SeatLayerPickerImmersive.availability(
            snapshot: snapshot,
            bundle: context.bundle,
            seatView: context.seatView,
            touchNavigation3D: options.touchNavigation3D
        )
        let visibility = SeatLayerPickerImmersive.chromeVisibility(immersive)
        chromeVisibility = visibility

        let access = SeatLayerPickerAccessibility.availability(
            snapshot: snapshot,
            bundle: context.bundle
        )
        accessibilityAvailability = access

        switch options.layout {
        case .wide: usesWideLayout = true
        case .phone: usesWideLayout = false
        case .adaptive:
            // The PICKER'S OWN container, not the device and not the window: a
            // picker in a split view, a sheet or an iPad sidebar is exactly as
            // wide as the box it was given, and a size class describes the
            // window. Below `phoneBreakpoint` is compact, at or above
            // `wideBreakpoint` is wide, and between the two the compact
            // composition holds.
            //
            // Width alone is not enough: a phone held sideways is 852 to 956
            // wide but only 375 to 440 tall, and the wide composition is built
            // for a tablet's height. So the box's shorter side must also reach
            // `tabletShortestSide`; a phone is a phone however it is held.
            // The size classes only decide before the first layout pass has
            // measured anything, and an iPhone held sideways is compact in
            // height there.
            if let width = context.containerWidth, width > 0 {
                let height = context.containerHeight.flatMap { $0 > 0 ? $0 : nil } ?? width
                usesWideLayout = width >= SeatLayerPickerSizeTokens.wideBreakpoint
                    && min(width, height) >= SeatLayerPickerSizeTokens.tabletShortestSide
            } else {
                usesWideLayout = context.isRegularWidth && context.isRegularHeight
            }
        }
        wideRailWidth = context.isAccessibilityTypeSize
            ? SeatLayerPickerReadyMetrics.accessibilityWideRailWidth
            : SeatLayerPickerReadyMetrics.wideRailWidth

        var testMode = false
        if let mode = snapshot?.event.mode, case .test = mode { testMode = true }
        isTestMode = testMode

        priceLegendVisible = chrome.priceLegend
            && visibility.priceLegend
            && !(snapshot?.categories.filter { !$0.notForSale }.isEmpty ?? true)

        var buyerViewControl = false
        if chrome.mapControls, !visibility.panorama {
            buyerViewControl = SeatLayerPickerBuyerViews(
                snapshot: snapshot,
                options: options,
                supportsVenue3D: context.supportsVenue3D,
                supportsSeatList: context.bundle?.supports(capability: "seat-list-v1") == true
                    && context.bundle?.supports(command: "picker.setBuyerView") == true
            ).any
        }
        showsBuyerViewControl = buyerViewControl

        // The wide layout's prices stand in the side panel, and take no band
        // over the map.
        topRailVisible = (priceLegendVisible && !usesWideLayout) || buyerViewControl
        let levels = SeatLayerPickerLevelPlacement(
            chrome: chrome,
            wide: usesWideLayout,
            offered: visibility.floors
                && snapshot?.map.buyerView == "map"
                && (snapshot?.map.floors.count ?? 0) > 1,
            supportsFloorStack: context.supportsFloorStack,
            hostStrip: context.hostFloorStrip,
            hostButton: context.hostFloorSelector
        )
        let scenePlaces = visibility.venue3D ? seatLayerPickerScenePlaces(snapshot?.map) : nil
        floorRailVisible = levels.stripOnMap
        panelFloorStripVisible = levels.stripInPanel
        // The strip is the map's alone, so in the scene the button is there
        // beside it too.
        levelButtonVisible = levels.button
            || (chrome.floorSelector && SeatLayerPickerSceneChoice(scenePlaces) != nil)
        let columnInScene = scenePlaces != nil && chrome.mapControls && !context.hostMapControls
        sceneControls = columnInScene
        truthBandVisibleAtTop = !visibility.panorama && testMode

        var sideways = false
        if let width = context.containerWidth, let height = context.containerHeight,
           width > 0, height > 0 {
            sideways = width > height
        }
        levelsOnTopLine = floorRailVisible
            && !usesWideLayout
            && !visibility.venue3D
            && sideways
            && context.levelsFitTopLine

        let chipUnder = truthBandVisibleAtTop
            && buyerViewControl
            && !floorRailVisible
            && !usesWideLayout
            && !context.chipFitsTopLine
        testChipUnderControl = chipUnder
        backDiscInCorner = chrome.mapControls
            && !context.hostMapControls
            && chrome.showsOverview(wide: usesWideLayout)
            && !visibility.panorama
            && !visibility.venue3D
            && snapshot?.map.focusedSectionId != nil

        var primary = topRailVisible
            ? SeatLayerPickerReadyMetrics.topRailHeight(railScale: context.railScale)
            : 0
        // On the top line the levels share the band the Map | 3D control
        // already takes; with nothing else on that line they need their own.
        if floorRailVisible, !(levelsOnTopLine && topRailVisible) {
            primary += SeatLayerPickerReadyMetrics.floorRailHeight(railScale: context.railScale)
        }
        primaryChromeHeight = primary

        var top = primary
        if visibility.venue3D, chrome.venue3D {
            if truthBandVisibleAtTop { top += SeatLayerPickerReadyMetrics.truthBandHeight }
            // With the map's buttons over the scene, its own top line has only
            // the way to the map, where that is not on the Map | 3D control, and
            // the earlier gestures' Rotate and Move.
            if !columnInScene || !buyerViewControl || immersive.navigationMode {
                top += SeatLayerPickerReadyMetrics.immersiveControlBandHeight
            }
        } else if truthBandVisibleAtTop {
            top += SeatLayerPickerReadyMetrics.truthBandHeight
        }
        let chipTop = SeatLayerPickerSizeTokens.mapAnchorInset
            + (chipUnder
                ? SeatLayerPickerSizeTokens.viewModeControlHeight + SeatLayerPickerSizeTokens.mapAnchorGap
                : 0)
        let chipBottom = truthBandVisibleAtTop ? chipTop + SeatLayerPickerSizeTokens.testChipHeight : 0
        if chipUnder {
            top += max(0, chipBottom - primary - SeatLayerPickerReadyMetrics.truthBandHeight)
        }
        topChromeHeight = top
        sceneTopLine = 6 + max(primary, chipBottom)

        // ONE surface absorbs the bottom safe inset (§2.5). The cart sheet's
        // own container carries it where the sheet is drawn; the dock carries
        // it where a host mounted one; with neither, the bottom anchors sit at
        // the map's own edge and nothing is reported.
        var bottom = chrome.cartSheet && !usesWideLayout
            ? max(SeatLayerPickerSizeTokens.peekHeight, context.phoneCartHeight)
            : 0
        if visibility.dock,
           chrome.showDockBar,
           snapshot?.map.rung == "seats",
           snapshot?.map.focusedSectionId != nil {
            bottom += (context.isAccessibilityTypeSize
                ? SeatLayerPickerReadyMetrics.accessibilityDockBarHeight
                : SeatLayerPickerSizeTokens.dockBarHeight) + context.bottomSafeInset
            dockMounted = true
        } else {
            dockMounted = false
        }
        bottomChromeHeight = bottom

        // What covers the map, from the map's own edges. The side panel does
        // not: the map ends where the panel starts. The buttons in the map's
        // corner are no strip from top to bottom, which would make the whole
        // venue small: the map stands clear of them where there is room. A
        // host's own controls stand where the host puts them.
        let corner = usesWideLayout || context.hostMapControls
            ? nil
            : SeatLayerPickerMapControlModel.phoneCorner(
                chrome: chrome,
                rightToLeft: context.isRightToLeft
            )
        let insets = SeatLayerPickerViewportInsets(top: top, bottom: bottom, corner: corner)
        viewportInsets = insets
        // Never include the snapshot revision here. `setViewportInsets` may
        // itself publish a newer snapshot, so revision-keying the task that
        // reads this forms a native→runtime→snapshot feedback loop.
        viewportInsetKey = "\(snapshot?.sessionId ?? "-")"
            + ":\(Int(insets.top)):\(Int(insets.right))"
            + ":\(Int(insets.bottom)):\(Int(insets.left))"
            + ":\(Int(corner?.width ?? 0)):\(Int(corner?.height ?? 0))"

        // Whether the event has prices, and a 3D view, is only known with the
        // first snapshot, and the blocks are there before it. The page picks
        // the insets of the venue it has.
        let railBand = SeatLayerPickerReadyMetrics.topRailHeight(railScale: context.railScale)
        func expected(top: Double) -> SeatLayerPickerViewportInsets {
            SeatLayerPickerViewportInsets(top: top, bottom: insets.bottom, corner: corner)
        }
        venueInsets = SeatLayerPickerVenueInsets(
            onMap: expected(top: chrome.priceLegend && !usesWideLayout ? railBand : 0),
            with3D: chrome.mapControls && chrome.map3D && options.enable3D
                ? expected(top: railBand)
                : nil
        )

        // Only the seat's own view takes the card off the screen: it answers the
        // same question. In the 3D venue the buyer still looks at the seat from
        // outside, and a seat tapped there has no other way into the cart.
        let inspection = context.pendingSeatId.map { pendingSeatId in
            context.seatView?.hasContent == true
                && context.seatView?.seatId == pendingSeatId
        } ?? false
        immersiveInspectionVisible = inspection

        decisionVisible = (context.pendingSeatId != nil && !inspection)
            || context.hasActivePrompt

        bottomOverlayControlInset = bottom + SeatLayerPickerReadyMetrics.immersiveControlInset

        decisionTruthTopReserve = truthBandVisibleAtTop
            ? max(primary + SeatLayerPickerReadyMetrics.truthBandHeight, chipBottom) + 8
            : primary + 8

        let status = snapshot.map {
            seatLayerPickerInventoryStatus($0, lineSpeaks: context.lineSpeaks)
        } ?? .availableOrUnknown
        inventoryStatus = status

        switch context.phase {
        case .idle, .loading, .failed, .destroyed:
            statusOverlayVisible = true
        case .ready:
            statusOverlayVisible = status != .availableOrUnknown
        }
        interactionBlocked = decisionVisible || statusOverlayVisible
        sceneBlocked = context.hasActivePrompt || statusOverlayVisible

        // Only a mounted dock lifts the bottom anchors, and it lifts them by
        // its own height plus the same safe inset it absorbed. With no dock —
        // the default at every width — they sit at `mapAnchorInset` from the
        // map's own bottom edge.
        anchorPlan = SeatLayerPickerAnchorPlan(
            bottomLift: dockMounted
                ? (context.isAccessibilityTypeSize
                    ? SeatLayerPickerReadyMetrics.accessibilityDockBarHeight
                    : SeatLayerPickerSizeTokens.dockBarHeight) + context.bottomSafeInset
                : 0,
            topTrailingControlHeight: buyerViewControl && !usesWideLayout
                ? SeatLayerPickerSizeTokens.viewModeControlHeight
                : 0,
            backPillHeight: visibility.venue3D && chrome.venue3D
                ? SeatLayerPickerSizeTokens.immersiveBackPillHeight
                : 0
        )
    }
}
