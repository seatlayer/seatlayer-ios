import CoreGraphics
import Foundation

/// Protocol-2 picker snapshot schema understood by this SDK.
public let seatLayerPickerSnapshotSchema = "seatlayer.picker.snapshot/1"

/// Runtime floor sentinel meaning that every floor is visible.
public let seatLayerAllFloors = "all"

public struct SeatLayerPickerEventDetails: Sendable, Equatable {
    public let key: String
    public let name: String
    public let mode: EventMode
    public let currency: String
    public let venue: String?
    public let startsAt: Double?
    public let timezone: String?
    public let locale: String?
    public let posterURL: String?
    /// Whether tickets can not be bought online now.
    public let salesClosed: Bool
    /// The event's date as the page writes it, in its own language and time
    /// zone. Shown when sales are closed.
    public var startsAtLabel: String? = nil
    /// Why `salesClosed`, in the map's own word: `setup` or `testable` before
    /// sales have opened, `paused` or `live` once online sales have closed,
    /// `ended` after the event. Nil when the map does not say.
    public var salesState: String? = nil
    /// Whether the box office sells on while `salesClosed` is true.
    public var venueSelling: Bool = false
}

public struct SeatLayerPickerBranding: Sendable, Equatable {
    public let brandName: String?
    public let logoURL: String?
    public let attributionRequired: Bool
    public let accent: String?
    public let accentInk: String?
    public let background: String?
    public let surface: String?
    public let text: String?
    public let muted: String?
    public let line: String?
    public let fontFamily: String?
    public let radius: Double?
}

public struct SeatLayerPickerCategory: Sendable, Equatable {
    public let key: String
    public let label: String
    public let color: String
    /// The lowest price of the places a buyer can take now, every ticket type
    /// of them.
    ///
    /// A page that names `category-prices-v1` counts seats with a price of
    /// their own, private channels and whole suites. An older one gives the
    /// category's own price here.
    public let priceMin: Double
    /// The highest price of those places.
    public let priceMax: Double
    /// Whether the category has a price at all. One at 0 is free; one without
    /// a price has nothing to print.
    public let hasPrice: Bool
    /// What a price list says of the whole suites of this category, where
    /// `priceMin` and `priceMax` are not the whole answer; nil otherwise.
    public let wholeSuites: SeatLayerCategorySuites?
    public let available: Int
    /// Whether the runtime actually reported `available`. A missing future or
    /// legacy field must not be mistaken for positive sold-out evidence.
    public let availabilityReported: Bool
    public let notForSale: Bool
    public let tiers: [CategoryTier]
    /// Seats still free in this category on live inventory, or nil when the
    /// runtime has not said. Sent by a runtime that advertises
    /// `category-availability-v1`. Unlike `available`, which reads zero
    /// before counts arrive, nil here means unknown and a zero means sold out.
    public let free: Int?
    /// The ticket offer that sets this price, or one of its ticket types'
    /// prices; nil without one.
    public let onOffer: SeatLayerPriceOffer?

    init(
        key: String,
        label: String,
        color: String,
        priceMin: Double,
        priceMax: Double,
        available: Int,
        availabilityReported: Bool = true,
        notForSale: Bool,
        tiers: [CategoryTier],
        free: Int? = nil,
        onOffer: SeatLayerPriceOffer? = nil,
        hasPrice: Bool? = nil,
        wholeSuites: SeatLayerCategorySuites? = nil
    ) {
        self.key = key
        self.label = label
        self.color = color
        self.priceMin = priceMin
        self.priceMax = priceMax
        self.hasPrice = hasPrice ?? (priceMin > 0 || priceMax > 0)
        self.wholeSuites = wholeSuites
        self.available = available
        self.availabilityReported = availabilityReported
        self.notForSale = notForSale
        self.tiers = tiers
        self.free = free
        self.onOffer = onOffer
    }
}

/// What a price list says of a category's whole suites: suites that are sold
/// to one buyer, all seats together.
public struct SeatLayerCategorySuites: Sendable, Equatable {
    /// What they are, for a line of their own: "Whole suite".
    public let label: String
    /// Single seats of the category sell too, so the suites have a line of
    /// their own under the category's. Otherwise this stands in the place of
    /// the category's price.
    public let beside: Bool
    /// The lowest price of a suite; nil while buyers ask for all of them.
    public let priceMin: Double?
    /// The highest price of a suite; nil while buyers ask for all of them.
    public let priceMax: Double?
    /// What stands in the place of a price while buyers ask for all of them:
    /// "On request", in the page's language.
    public let priceText: String?

    public init(
        label: String,
        beside: Bool = false,
        priceMin: Double? = nil,
        priceMax: Double? = nil,
        priceText: String? = nil
    ) {
        self.label = label
        self.beside = beside
        self.priceMin = priceMin
        self.priceMax = priceMax
        self.priceText = priceText
    }
}

public struct SeatLayerPickerZone: Sendable, Equatable {
    public let id: String
    public let label: String
    public let color: String?
}

public struct SeatLayerPickerSectionSummary: Sendable, Equatable {
    public let id: String
    public let label: String
    public let displayLabel: String?
    public let zoneId: String?
    public let zoneLabel: String?
    public let entrance: String?
    public let color: String?
    public let dominantCategoryKey: String?
    public let seatsLeft: Int?
    /// Free spaces matching the active accessibility filter, under
    /// `section-access-counts-v1`. Nil means nobody counted — never zero:
    /// chrome that read a missing count as none would tell a buyer a section
    /// is full when the truth is that it was not measured.
    public let accessibleFree: Int?
    public let priceMin: Double?
    public let priceMax: Double?
}

public struct SeatLayerPickerCartLine: Sendable, Equatable {
    public let lineKey: String
    public let label: String
    public let displayLabel: String?
    public let displayType: String?
    public let objectId: String
    public let objectType: String
    public let categoryKey: String
    public let tierId: String?
    /// Runtime-authored ticket tier name, resolved from the authoritative
    /// category catalog when an older protocol payload omits it.
    public let tierName: String?
    public let unitPrice: Double
    public let currency: String
    public internal(set) var quantity: Int
    public let seatId: String?
    public let sectionLabel: String?
    public let rowLabel: String?
    public let seatNumber: String?
    /// The suite this line is a part of, or nil for a ticket of its own. A
    /// suite has one line per seat, and each carries a part of its price.
    public internal(set) var suite: SeatLayerPickerSeatSuite?
    /// While a hold runs, whether this line is on it. A seat the buyer chose
    /// since is not, and nobody keeps it for them until the next hold.
    ///
    /// Nil without a hold, and with a map page that does not name
    /// `cart-line-held-v1`: every line counts as held there.
    public internal(set) var held: Bool?

    public var total: Double { unitPrice * Double(quantity) }
}

/// Opaque checkout capability transferred to the host application.
///
/// The hold id is deliberately absent from ordinary picker snapshots and
/// appears only in this handoff.
public struct SeatLayerPickerCheckoutHandoff: Sendable, Equatable {
    public let holdId: String
    public let expiresAt: Double
    public let currency: String
    public let lineItems: [SeatLayerPickerCartLine]
    public let total: Double
}

public struct SeatLayerPickerHold: Sendable, Equatable {
    public let active: Bool
    public let expiresAt: Double?
    /// `picker`, `host`, or a future additive value.
    public let owner: String?
}

/// How much of an expired hold can be selected again.
public enum SeatLayerPickerRecovery: String, Sendable, Equatable, CaseIterable {
    case all
    case partial
    case none
}

/// Authoritative result of a live availability reconciliation.
public struct SeatLayerPickerAvailabilityOutcome: Sendable, Equatable {
    public let refreshed: Bool
    public let lostLabels: [String]
    public let holdLapsed: Bool
    public let lapsedLabels: [String]
    public let recoverableLabels: [String]
    public let revision: Int?
    public let heldForMs: Int?

    public init(
        refreshed: Bool,
        lostLabels: [String] = [],
        holdLapsed: Bool = false,
        lapsedLabels: [String] = [],
        recoverableLabels: [String] = [],
        revision: Int? = nil,
        heldForMs: Int? = nil
    ) {
        self.refreshed = refreshed
        self.lostLabels = lostLabels
        self.holdLapsed = holdLapsed
        self.lapsedLabels = holdLapsed ? lapsedLabels : []
        self.recoverableLabels = holdLapsed
            ? recoverableLabels.filter(Set(lapsedLabels).contains)
            : []
        self.revision = revision
        self.heldForMs = heldForMs
    }

    public static let unsupported = SeatLayerPickerAvailabilityOutcome(refreshed: false)

    public var isQuiet: Bool { lostLabels.isEmpty && !holdLapsed }

    public var recovery: SeatLayerPickerRecovery {
        guard !recoverableLabels.isEmpty else { return .none }
        return recoverableLabels.count >= lapsedLabels.count ? .all : .partial
    }
}

/// One expired hold retained until native chrome tells the buyer what happened.
public struct SeatLayerPickerHoldLapse: Sendable, Equatable {
    public let lapsedLabels: [String]
    public let recoverableLabels: [String]
    public let heldForMs: Int?

    public init(
        lapsedLabels: [String],
        recoverableLabels: [String],
        heldForMs: Int? = nil
    ) {
        self.lapsedLabels = lapsedLabels
        self.recoverableLabels = recoverableLabels.filter(Set(lapsedLabels).contains)
        self.heldForMs = heldForMs
    }

    public var recovery: SeatLayerPickerRecovery {
        guard !recoverableLabels.isEmpty else { return .none }
        return recoverableLabels.count >= lapsedLabels.count ? .all : .partial
    }

    public var unrecoverableCount: Int {
        max(0, lapsedLabels.count - recoverableLabels.count)
    }
}

/// Typed result of a lifecycle or explicit availability command.
public struct SeatLayerPickerLifecycleResult: Sendable, Equatable {
    public let snapshot: SeatLayerPickerSnapshot?
    public let outcome: SeatLayerPickerAvailabilityOutcome?

    public init(
        snapshot: SeatLayerPickerSnapshot? = nil,
        outcome: SeatLayerPickerAvailabilityOutcome? = nil
    ) {
        self.snapshot = snapshot
        self.outcome = outcome
    }
}

public struct SeatLayerPickerViewportInsets: Sendable, Equatable {
    public let top: Double
    public let right: Double
    public let bottom: Double
    public let left: Double
    /// What the buttons in the map's bottom right corner cover, measured from
    /// that corner and with the air around them.
    ///
    /// Not a strip the map keeps clear: a venue short enough to fit above the
    /// buttons stands there, and a taller one keeps the whole map. Only in a
    /// venue with levels may they never cover seats, so it stands above them or
    /// beside them. An older map ignores it.
    public let corner: CGSize?

    public init(
        top: Double = 0,
        right: Double = 0,
        bottom: Double = 0,
        left: Double = 0,
        corner: CGSize? = nil
    ) {
        self.top = top
        self.right = right
        self.bottom = bottom
        self.left = left
        self.corner = corner
    }

    public static let zero = SeatLayerPickerViewportInsets(
        top: 0,
        right: 0,
        bottom: 0,
        left: 0
    )
}

public struct SeatLayerPickerFloorInfo: Sendable, Equatable {
    public let id: String
    public let name: String
    public let level: Int?
}

/// A zone, or a section of a venue without zones, that a buyer can go to in
/// the 3D scene.
public struct SeatLayerPickerVenueArea: Sendable, Equatable {
    public let id: String
    public let kind: String
    public let label: String
    /// The level it is on. Nil for a zone, which can be on several.
    public let floorId: String?
    /// What it starts at, in the page's words: "From €140".
    public let note: String?
}

/// Where a buyer can go in the 3D scene. A list that offers no choice is empty.
public struct SeatLayerPickerVenuePlaces: Sendable, Equatable {
    /// Lowest first.
    public let floors: [SeatLayerPickerFloorInfo]
    /// The level shown alone. Nil while all of them are.
    public let floorId: String?
    public let areas: [SeatLayerPickerVenueArea]
    /// The area last gone to. Nil once the camera went elsewhere.
    public let areaId: String?
}

public struct SeatLayerPickerAccessNeed: Sendable, Equatable {
    public let key: String
    /// How many spaces of this kind are free, where the runtime counts them.
    ///
    /// Absent is not zero. A runtime that reports a provision without a figure
    /// is saying the venue has it, not that none is left — dimming that row
    /// like a sold-out one hid provisions the buyer could still ask for.
    public let count: Int?
}

public struct SeatLayerPickerMapState: Sendable, Equatable {
    public let rung: String
    public let viewMode: String
    public let buyerView: String
    public let view3DNavigationMode: String
    public let view3DTargetSeatId: String?
    /// Buyer-display identity under the 3D camera, selected or not.
    public let view3DTargetSeat: SelectedSeat?
    /// Same-row neighbours in authored inventory order.
    public let view3DPreviousSeatId: String?
    public let view3DNextSeatId: String?
    /// Section framed by the 3D scene, independent of 2D map focus.
    public let view3DFocusedSectionId: String?
    /// Whether the runtime emitted the additive 3D position contract.
    ///
    /// A reported null neighbour is a real row boundary. `false` means an
    /// older runtime omitted the contract and permits the bounded selection
    /// fallback used during rollout.
    public let reportsView3DPosition: Bool
    /// The 3D scene's levels and areas, from a page that names
    /// `venue-3d-places-v1`. Nil while the map is up.
    public let view3DPlaces: SeatLayerPickerVenuePlaces?
    /// Where the way back from 3D leads, when it is not the map: "list" after
    /// a look from a seat of the list.
    public let view3DReturnsTo: String?
    /// The section whose rows are open, while the list of seats is up in two
    /// steps. Nil on the list of sections, and where both stand side by side.
    public let listSectionId: String?
    public let activeFloorId: String?
    public let focusedSectionId: String?
    public let focusedSection: SeatLayerPickerSectionSummary?
    public let colorblindSafe: Bool
    public let hideLimitedView: Bool
    public let canZoomIn: Bool
    public let canZoomOut: Bool
    /// Whether the camera is already showing the whole venue, so a fit control
    /// can rest rather than repeat a move that changes nothing.
    ///
    /// Absent on a runtime that does not report its pose at all, which is not
    /// the same fact as a runtime saying the camera is somewhere else.
    public let atVenueFit: Bool?
    public let categoryFilter: [String]
    public let accessibilityFilter: [String]
    public let accessNeeds: [SeatLayerPickerAccessNeed]
    public let floors: [SeatLayerPickerFloorInfo]
    public let floorMode: String?
    public let floorLabelStyle: String?
    public let viewportInsets: SeatLayerPickerViewportInsets?

    public var isVenue3D: Bool { buyerView == "venue3d" }
    /// Whether the seats are up as a list, over the map.
    public var isList: Bool { buyerView == "list" }
    public var showsAllFloors: Bool { floorMode == "all" }
}

/// One immutable, revision-ordered native picker state.
public struct SeatLayerPickerSnapshot: Sendable, Equatable {
    public let schema: String
    public let sessionId: String
    public let revision: Int
    public let event: SeatLayerPickerEventDetails
    public let branding: SeatLayerPickerBranding
    public let categories: [SeatLayerPickerCategory]
    public let zones: [SeatLayerPickerZone]
    public let sections: [SeatLayerPickerSectionSummary]
    public let generalAdmissionAreas: [GAArea]
    public let bestAvailableZones: [SeatLayerPickerZone]
    public let map: SeatLayerPickerMapState
    public let selection: [SelectedSeat]
    /// The seats a seat card asks about together, or nil where it asks about
    /// one, and on a page without `seats-together-v1`.
    public let together: SeatLayerSeatsTogether?
    public let selectionValidity: SelectionValidity?
    public let maxSelection: Int
    public let ticketCount: Int
    public let cartLines: [SeatLayerPickerCartLine]
    /// The page's own count of the cart ("1 suite · 8 guests"), ready to print
    /// in the place of a ticket count, or nil on a cart without a suite.
    public let cartCountText: String?
    public let cartTotal: Double
    public let currency: String
    public let hold: SeatLayerPickerHold
    public let accessConfigured: Bool
    public let accessStatus: String
    public let accessReason: String?
    /// The event's waiting line as this snapshot carried it, or nil on an
    /// event without one. The line can say something newer since:
    /// `controller.waitingLine` has what it says now.
    public let line: SeatLayerPickerLine?
    /// Each whole suite that is chosen or held; empty otherwise.
    public let suites: [SeatLayerPickerSuite]
    /// The ticket offer that runs, or the next one, in the page's words; nil
    /// without one, and on a page without `ticket-offer-v1`.
    public let offer: SeatLayerTicketOffer?
    public let capabilities: Set<String>
    /// The complete additive payload for diagnostics and future projections.
    public let raw: JSONValue
}

public struct SeatLayerSeatView: Sendable, Equatable {
    public let seatId: String?
    public let title: String?
    public let caption: String?
    public let badge: String?
    public let real: Bool
    public let generated: Bool
    public let dragHint: String?
}
