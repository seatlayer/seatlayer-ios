import Foundation

/// Renders one authoritative runtime amount in native picker chrome.
/// A throwing or blank result falls back to the SDK's locale-aware formatter.
public typealias SeatLayerPickerMoneyFormatter = @Sendable (
    _ amount: Double,
    _ currency: String
) throws -> String

/// The page's word for taking the app's prices: in `init.config.pricing` at
/// load, and through `picker.setPricing` while it is open.
let seatLayerHostPricingCapability = "host-pricing-v1"

/// One category's price, or a price for each of its ticket types.
public struct SeatLayerCategoryPricing: Sendable, Equatable {
    /// The price without ticket types, and of a type `tiers` leaves out.
    public var base: Double?
    /// Price by ticket type id.
    public var tiers: [String: Double]

    public init(base: Double? = nil, tiers: [String: Double] = [:]) {
        self.base = base
        self.tiers = tiers
    }

    /// The page's shape: a bare number for one price, else `{ base, tiers }`;
    /// nil when nothing here is a price.
    var bridgeValue: JSONValue? {
        let base = seatLayerHostPrice(base)
        guard let tiers = seatLayerHostPrices(tiers) else { return base.map(JSONValue.double) }
        return .object(compacting: ["base": base.map(JSONValue.double), "tiers": tiers])
    }
}

/// One seat's or table's price, or a price for each ticket type. A seat has no
/// base price.
public struct SeatLayerSeatPricing: Sendable, Equatable {
    /// The seat's price whatever the ticket type.
    public var price: Double?
    /// Price by ticket type id; empty when `price` is set.
    public var tiers: [String: Double]

    /// One price for this seat.
    public init(_ price: Double) {
        self.init(price: price, tiers: [:])
    }

    /// One price for each ticket type of this seat.
    public static func tiers(_ tiers: [String: Double]) -> Self {
        Self(price: nil, tiers: tiers)
    }

    private init(price: Double?, tiers: [String: Double]) {
        self.price = price
        self.tiers = tiers
    }

    /// The page's shape: a bare number, else `{ tiers }`; nil when nothing
    /// here is a price.
    var bridgeValue: JSONValue? {
        if let price = seatLayerHostPrice(price) { return .double(price) }
        return seatLayerHostPrices(tiers).map { .object(["tiers": $0]) }
    }
}

/// The app's own prices and money writing, both for display: the hold is
/// still priced by the server.
///
/// `categories` are the prices the buyer is shown — on the price rail, the
/// seat card, the cart and the checkout handoff — in place of the chart's own;
/// a category left out keeps the chart's price. `objects` price single seats
/// and tables by their `label`, the booking identity, and win over their
/// category's price. A page without `host-pricing-v1` keeps the chart's
/// prices. Change them on the open map with
/// `SeatLayerPickerController.setPricing(_:)`.
public struct SeatLayerPickerPricing: Sendable, Equatable {
    /// Prices by category key.
    public var categories: [String: SeatLayerCategoryPricing]
    /// Prices of single seats and tables, by their `label`.
    public var objects: [String: SeatLayerSeatPricing]
    /// How every amount in the native chrome is written.
    public var formatter: SeatLayerPickerMoneyFormatter? {
        didSet { formatterIdentity = formatter == nil ? nil : UUID() }
    }

    private var formatterIdentity: UUID?

    public init(
        categories: [String: SeatLayerCategoryPricing] = [:],
        objects: [String: SeatLayerSeatPricing] = [:],
        formatter: SeatLayerPickerMoneyFormatter? = nil
    ) {
        self.categories = categories
        self.objects = objects
        self.formatter = formatter
        formatterIdentity = formatter == nil ? nil : UUID()
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.formatterIdentity == rhs.formatterIdentity
            && lhs.categories == rhs.categories
            && lhs.objects == rhs.objects
    }

    /// The page's `pricing` value: `{ prices, objects }`, each only where it
    /// holds a price, or nil when nothing sets one. Anything that is not a
    /// price — negative, not finite, or under an empty key — is left out.
    var bridgeValue: JSONValue? {
        let prices = seatLayerHostEntries(categories.mapValues(\.bridgeValue))
        let seats = seatLayerHostEntries(objects.mapValues(\.bridgeValue))
        guard prices != nil || seats != nil else { return nil }
        return .object(compacting: ["prices": prices, "objects": seats])
    }
}

/// A price the page can use: finite and not negative.
private func seatLayerHostPrice(_ value: Double?) -> Double? {
    guard let value, value.isFinite, value >= 0 else { return nil }
    return value
}

/// Usable prices by id, or nil when none is usable.
private func seatLayerHostPrices(_ values: [String: Double]) -> JSONValue? {
    seatLayerHostEntries(values.mapValues { seatLayerHostPrice($0).map(JSONValue.double) })
}

/// The entries with a key and a value, or nil when none has both.
private func seatLayerHostEntries(_ values: [String: JSONValue?]) -> JSONValue? {
    var kept: [String: JSONValue] = [:]
    for (key, value) in values where !key.isEmpty {
        if let value { kept[key] = value }
    }
    return kept.isEmpty ? nil : .object(kept)
}

public enum SeatLayerPickerLayoutMode: String, Sendable, Equatable, CaseIterable {
    case adaptive
    case phone
    case wide
}

/// Visibility choices for the ready-made composition. Every part remains
/// public and can also be used independently inside `SeatLayerPickerScope`.
public struct SeatLayerPickerChromeOptions: Sendable, Equatable {
    public var header: Bool
    public var priceLegend: Bool
    /// The level button. It is drawn wherever the strip is not, and in 3D, where
    /// it lists the levels and the zones.
    public var floorSelector: Bool
    /// The strip of levels.
    ///
    /// Left alone, a tablet draws it in the side panel, and a phone draws the
    /// level button instead. Set it to `true` to draw the strip on a phone's
    /// map, and to `false` to draw the level button on a tablet too.
    public var floorStrip: Bool {
        get { storedFloorStrip ?? true }
        set { storedFloorStrip = newValue }
    }
    public var mapControls: Bool
    public var overview: Bool
    public var zoom: Bool
    public var colorblind: Bool
    public var fit: Bool
    public var map3D: Bool
    public var accessibility: Bool
    public var cartSheet: Bool
    /// Off by default at every width: the ticket panel already names the
    /// section the buyer is in, and a second bar under the map takes height
    /// the map needs more.
    public var showDockBar: Bool
    @available(*, deprecated, renamed: "showDockBar")
    public var dock: Bool {
        get { showDockBar }
        set { showDockBar = newValue }
    }
    public var confirmCard: Bool
    public var holdPill: Bool
    public var venue3D: Bool
    public var seatViewChrome: Bool
    public var systemBars: Bool
    /// Whether the map behind an open seat card is put behind blurred glass
    /// with a clear hole around the seat.
    public var seatCardGlass: Bool
    /// Whether a hold running down offers the buyer more time.
    ///
    /// Off on the phone: the countdown itself is the prompt there, and a
    /// second surface over a map the buyer is working in is one interruption
    /// too many. Set `phoneExtendHoldPrompt` to show it anyway.
    public var extendHoldPrompt: Bool
    public var phoneExtendHoldPrompt: Bool
    /// Dense phone chrome keeps these controls in their native sheets by
    /// default. Set the corresponding flag to expose the enabled control on
    /// the map as well; `overview` and `colorblind` switch them off altogether.
    public var phoneOverview: Bool
    public var phoneColorblind: Bool
    /// Whether the wide layout's side panel lists the venue's sections. Off by
    /// default: the map is the way to a section. The list is drawn all the same
    /// where the app builds its own (`SeatLayerPickerBuilders.sectionNavigator`)
    /// and while VoiceOver is on.
    public var sectionNavigator: Bool

    /// Nil until the host says, which is what a layout's own choice needs.
    private var storedFloorStrip: Bool?

    public init(
        header: Bool = true,
        priceLegend: Bool = true,
        floorSelector: Bool = true,
        floorStrip: Bool? = nil,
        mapControls: Bool = true,
        overview: Bool = true,
        zoom: Bool = true,
        colorblind: Bool = true,
        fit: Bool = true,
        map3D: Bool = true,
        accessibility: Bool = true,
        cartSheet: Bool = true,
        showDockBar: Bool = false,
        confirmCard: Bool = true,
        holdPill: Bool = true,
        seatCardGlass: Bool = true,
        extendHoldPrompt: Bool = true,
        phoneExtendHoldPrompt: Bool = false,
        venue3D: Bool = true,
        seatViewChrome: Bool = true,
        systemBars: Bool = true,
        phoneOverview: Bool = false,
        phoneColorblind: Bool = false,
        sectionNavigator: Bool = false
    ) {
        self.header = header
        self.priceLegend = priceLegend
        self.floorSelector = floorSelector
        self.storedFloorStrip = floorStrip
        self.mapControls = mapControls
        self.overview = overview
        self.zoom = zoom
        self.colorblind = colorblind
        self.fit = fit
        self.map3D = map3D
        self.accessibility = accessibility
        self.cartSheet = cartSheet
        self.showDockBar = showDockBar
        self.confirmCard = confirmCard
        self.holdPill = holdPill
        self.seatCardGlass = seatCardGlass
        self.extendHoldPrompt = extendHoldPrompt
        self.phoneExtendHoldPrompt = phoneExtendHoldPrompt
        self.venue3D = venue3D
        self.seatViewChrome = seatViewChrome
        self.systemBars = systemBars
        self.phoneOverview = phoneOverview
        self.phoneColorblind = phoneColorblind
        self.sectionNavigator = sectionNavigator
    }

    @available(*, deprecated, message: "`dock` is now called `showDockBar`.")
    public init(
        header: Bool = true,
        priceLegend: Bool = true,
        floorSelector: Bool = true,
        floorStrip: Bool? = nil,
        mapControls: Bool = true,
        overview: Bool = true,
        zoom: Bool = true,
        colorblind: Bool = true,
        fit: Bool = true,
        map3D: Bool = true,
        accessibility: Bool = true,
        cartSheet: Bool = true,
        dock: Bool,
        confirmCard: Bool = true,
        holdPill: Bool = true,
        seatCardGlass: Bool = true,
        extendHoldPrompt: Bool = true,
        phoneExtendHoldPrompt: Bool = false,
        venue3D: Bool = true,
        seatViewChrome: Bool = true,
        systemBars: Bool = true,
        phoneOverview: Bool = false,
        phoneColorblind: Bool = false,
        sectionNavigator: Bool = false
    ) {
        self.init(
            header: header,
            priceLegend: priceLegend,
            floorSelector: floorSelector,
            floorStrip: floorStrip,
            mapControls: mapControls,
            overview: overview,
            zoom: zoom,
            colorblind: colorblind,
            fit: fit,
            map3D: map3D,
            accessibility: accessibility,
            cartSheet: cartSheet,
            showDockBar: dock,
            confirmCard: confirmCard,
            holdPill: holdPill,
            seatCardGlass: seatCardGlass,
            extendHoldPrompt: extendHoldPrompt,
            phoneExtendHoldPrompt: phoneExtendHoldPrompt,
            venue3D: venue3D,
            seatViewChrome: seatViewChrome,
            systemBars: systemBars,
            phoneOverview: phoneOverview,
            phoneColorblind: phoneColorblind,
            sectionNavigator: sectionNavigator
        )
    }

    /// Whether a layout draws the strip of levels. Where the host has not said,
    /// a phone draws it only when it has no level button, so a venue with
    /// levels always has a way to change them.
    public func showsFloorStrip(wide: Bool) -> Bool { storedFloorStrip ?? (wide || !floorSelector) }
    public func showsOverview(wide: Bool) -> Bool { overview && (wide || phoneOverview) }
    /// The phone's column carries zoom and the whole venue too, so the width
    /// does not change these two.
    public func showsZoom(wide: Bool) -> Bool { zoom }
    public func showsColorblind(wide: Bool) -> Bool { colorblind && (wide || phoneColorblind) }
    public func showsFit(wide: Bool) -> Bool { fit }
    public func showsExtendHoldPrompt(wide: Bool) -> Bool {
        extendHoldPrompt && (wide || phoneExtendHoldPrompt)
    }
}

/// What the picker opens on.
public enum SeatLayerInitialBuyerView: String, Sendable, Equatable {
    /// The view the chart's author chose: "Opens in", under Venue look in the
    /// Designer. The default.
    case chart
    /// The seat map, whatever the chart says.
    case map
    /// The venue in 3D, whatever the chart says. Where 3D cannot be shown the
    /// map stays.
    case venue3D = "venue3d"
    /// The list of sections, rows and seats. A page that does not name
    /// `first-view-list-v1` opens on the map.
    case list
}

/// How fingers move the 3D venue.
public enum SeatLayer3DTouchNavigation: String, Sendable, Equatable {
    /// One finger moves the view, a pinch zooms, a two-finger twist turns the
    /// venue and a two-finger drag tilts it. The map's default.
    case map
    /// The earlier gestures, with the Rotate / Move control they need.
    case classic
}

/// Runtime behaviour shared by the ready-made and headless picker surfaces.
public struct SeatLayerPickerOptions: Sendable, Equatable {
    public var layout: SeatLayerPickerLayoutMode
    public var chrome: SeatLayerPickerChromeOptions
    public var readOnly: Bool
    public var confirmSelection: Bool
    public var enableBestAvailable: Bool
    public var enable3D: Bool
    /// Whether the Map | 3D | List control offers the list.
    ///
    /// `false` makes a picker with only the map and 3D, and an
    /// ``initialBuyerView`` of `.list` then opens the map.
    /// ``SeatLayerPickerController/setBuyerView(_:flyToSeatId:resetView:)`` still opens the list, and
    /// the control names it for as long as it is up.
    public var enableList: Bool
    /// What the picker opens on: the view the chart's author chose, the map, the
    /// venue in 3D, or the list of seats. The buyer can always go to the map. A
    /// page without `first-view-v1` opens on the map.
    public var initialBuyerView: SeatLayerInitialBuyerView
    public var enableSeatView: Bool
    public var holdTtlMs: Int?
    public var initialHoldId: String?
    public var max3DSeats: Int?
    /// From how many seats on a chart opens in 3D whose author left "Opens in" on
    /// Automatic. Standing places are not counted. `nil` opens such a chart in the
    /// map.
    ///
    /// It decides only while ``initialBuyerView`` is `.chart`. Needs a page that
    /// names `first-view-by-size-v1`; an older one opens the map.
    public var open3DFromSeats: Int?
    /// Whether the 3D venue draws its standing crowd.
    public var enable3DCrowd: Bool
    /// Whether the venue in 3D is made ready while the buyer looks at the map,
    /// so that a press on 3D shows it at once.
    ///
    /// It begins a few seconds after the last touch on the map, never while
    /// seats are held, and is let go after three minutes. The first time it
    /// downloads about 330 kB, also for a buyer who never opens 3D; `false`
    /// waits for the press, as a page without `prepare-3d-v1` always does.
    public var prepare3D: Bool
    /// Whether a picker that opened in 3D goes back to the map on a device that
    /// draws 3D too slowly: fewer than 8 pictures in each of the first 3 seconds
    /// of movement.
    ///
    /// A buyer who chose a seat there, or pressed 3D, stays in it. A message
    /// says that 3D is slow either way, once. Needs a page that names
    /// `leave-slow-3d-v1`; an older one does nothing.
    public var leaveSlow3D: Bool
    /// How fingers move the 3D venue. `nil` takes the map's default, `.map`.
    /// `.classic` keeps the earlier gestures and draws the Rotate / Move
    /// control they need.
    public var touchNavigation3D: SeatLayer3DTouchNavigation?
    public var hideEventDetails: Bool
    /// The event's name, for chrome that has nothing else to print while the
    /// first snapshot is still on its way.
    public var eventName: String?
    /// Whether a seat someone else has already booked is drawn as booked
    /// rather than simply absent.
    public var showBookedOverlay: Bool
    /// Whether the buyer's colourblind-safe choice is remembered between
    /// sessions rather than asked for again each time.
    public var persistColorblindPreference: Bool
    public var panelInitiallyCollapsed: Bool
    public var refreshOnResume: Bool
    public var announceHoldLapse: Bool
    public var haptics: Bool
    public var languages: [String]
    public var pricing: SeatLayerPickerPricing?
    /// Whether a buyer can ask the organizer for a whole suite that shows no
    /// price.
    ///
    /// Left alone, the ready-made picker asks as long as its seat card is on,
    /// and a layout of your own does not: set it to `true` and put a
    /// `SeatLayerSuiteRequestCard` over the map, or draw
    /// `SeatLayerPickerController.suiteRequest` yourself. With `false` a press
    /// on such a suite does nothing. A picker with `readOnly` never asks.
    public var suiteRequests: Bool?
    /// What the seat card shows, and your own words on it.
    public var seatCard: SeatLayerSeatCardOptions

    public init(
        layout: SeatLayerPickerLayoutMode = .adaptive,
        chrome: SeatLayerPickerChromeOptions = .init(),
        readOnly: Bool = false,
        confirmSelection: Bool = true,
        enableBestAvailable: Bool = true,
        enable3D: Bool = true,
        enableList: Bool = true,
        initialBuyerView: SeatLayerInitialBuyerView = .chart,
        enableSeatView: Bool = true,
        holdTtlMs: Int? = nil,
        initialHoldId: String? = nil,
        max3DSeats: Int? = nil,
        open3DFromSeats: Int? = nil,
        enable3DCrowd: Bool = true,
        prepare3D: Bool = true,
        leaveSlow3D: Bool = false,
        touchNavigation3D: SeatLayer3DTouchNavigation? = nil,
        hideEventDetails: Bool = false,
        eventName: String? = nil,
        showBookedOverlay: Bool = true,
        persistColorblindPreference: Bool = true,
        panelInitiallyCollapsed: Bool = true,
        refreshOnResume: Bool = true,
        announceHoldLapse: Bool = true,
        haptics: Bool = true,
        languages: [String] = [],
        pricing: SeatLayerPickerPricing? = nil,
        suiteRequests: Bool? = nil,
        seatCard: SeatLayerSeatCardOptions = .init()
    ) {
        self.layout = layout
        self.chrome = chrome
        self.readOnly = readOnly
        self.confirmSelection = confirmSelection
        self.enableBestAvailable = enableBestAvailable
        self.enable3D = enable3D
        self.enableList = enableList
        self.initialBuyerView = initialBuyerView
        self.enableSeatView = enableSeatView
        self.holdTtlMs = holdTtlMs
        self.initialHoldId = initialHoldId
        self.max3DSeats = max3DSeats
        self.open3DFromSeats = open3DFromSeats
        self.enable3DCrowd = enable3DCrowd
        self.prepare3D = prepare3D
        self.leaveSlow3D = leaveSlow3D
        self.touchNavigation3D = touchNavigation3D
        self.hideEventDetails = hideEventDetails
        self.eventName = eventName
        self.showBookedOverlay = showBookedOverlay
        self.persistColorblindPreference = persistColorblindPreference
        self.panelInitiallyCollapsed = panelInitiallyCollapsed
        self.refreshOnResume = refreshOnResume
        self.announceHoldLapse = announceHoldLapse
        self.haptics = haptics
        self.languages = languages
        self.pricing = pricing
        self.suiteRequests = suiteRequests
        self.seatCard = seatCard
    }

    /// Whether the page is told that this picker has the card of a suite sold
    /// on request.
    func asksForSuites(readyMadeLayout: Bool) -> Bool {
        !readOnly && (suiteRequests ?? (readyMadeLayout && chrome.confirmCard))
    }

    var bridgeConfig: [String: JSONValue] {
        var config: [String: JSONValue] = [
            "readOnly": .bool(readOnly),
            "confirmSelection": .bool(confirmSelection),
            "enableBestAvailable": .bool(enableBestAvailable),
            "enable3D": .bool(enable3D),
            "enableSeatView": .bool(enableSeatView),
            "hideEventDetails": .bool(hideEventDetails),
            "panelCollapsed": .bool(panelInitiallyCollapsed),
        ]
        if !enableList { config["enableList"] = .bool(false) }
        if !enableList && initialBuyerView == .list {
            config["initialBuyerView"] = .string(SeatLayerInitialBuyerView.map.rawValue)
        } else if enable3D || initialBuyerView == .list {
            config["initialBuyerView"] = .string(initialBuyerView.rawValue)
        }
        if let normalizedHoldTtlMs { config["holdTtlMs"] = .int(normalizedHoldTtlMs) }
        if let normalizedInitialHoldId { config["initialHoldId"] = .string(normalizedInitialHoldId) }
        if let normalizedMax3DSeats { config["max3DSeats"] = .int(normalizedMax3DSeats) }
        if enable3D, let open3DFromSeats { config["open3DFromSeats"] = .int(open3DFromSeats) }
        if !enable3DCrowd { config["enable3DCrowd"] = .bool(false) }
        if enable3D && prepare3D { config["prepare3D"] = .bool(true) }
        if enable3D && leaveSlow3D { config["leaveSlow3D"] = .bool(true) }
        if let touchNavigation3D { config["touchNavigation3D"] = .string(touchNavigation3D.rawValue) }
        if !normalizedLanguages.isEmpty {
            config["languages"] = .array(normalizedLanguages.map(JSONValue.string))
        }
        if let pricing = pricing?.bridgeValue { config["pricing"] = pricing }
        if asksForSuites(readyMadeLayout: false) { config["askForSuites"] = .bool(true) }
        return config
    }

    var normalizedHoldTtlMs: Int? {
        holdTtlMs.flatMap { $0 > 0 ? $0 : nil }
    }

    private var normalizedInitialHoldId: String? {
        guard let initialHoldId else { return nil }
        let normalized = initialHoldId.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }

    private var normalizedMax3DSeats: Int? {
        max3DSeats.flatMap { $0 > 0 ? $0 : nil }
    }

    private var normalizedLanguages: [String] {
        guard languages.count <= 64 else { return [] }
        var seen: Set<String> = []
        return languages.compactMap { language in
            let normalized = language.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "_", with: "-")
            let key = normalized.lowercased()
            guard !normalized.isEmpty, normalized.count <= 128, seen.insert(key).inserted else {
                return nil
            }
            return normalized
        }
    }
}
