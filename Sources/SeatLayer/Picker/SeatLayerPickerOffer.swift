import CoreGraphics
import Foundation

// An event's ticket offer: what the page says of it, which prices it sets, and
// what the picker works out before it draws any of that.

/// A price that a ticket offer sets, as the web picker's list marks it.
///
/// Sent by a page that names `ticket-offer-v1`, and there only while an offer
/// sets the price.
public struct SeatLayerPriceOffer: Codable, Sendable, Equatable {
    /// The offer's name, "Early bird"; nil where the organizer gave it none.
    public var name: String?
    /// Whether the organizer calls it an early bird, which has its own mark.
    public var earlyBird: Bool
    /// The price before the offer, to strike through beside the price now. Nil
    /// where it was not higher, and on a category whose ticket types alone are
    /// on offer: each of those has its own.
    public var previousPrice: Double?

    public init(name: String? = nil, earlyBird: Bool = false, previousPrice: Double? = nil) {
        self.name = name
        self.earlyBird = earlyBird
        self.previousPrice = previousPrice
    }
}

extension KeyedDecodingContainer {
    /// An offer that cannot be read is left out, and never costs the ticket
    /// type that carries it.
    func decodeIfPresent(
        _ type: SeatLayerPriceOffer.Type,
        forKey key: Key
    ) throws -> SeatLayerPriceOffer? {
        guard let value = try? decode(JSONValue.self, forKey: key) else { return nil }
        return decodeSeatLayerPriceOffer(value)
    }
}

/// The ticket offer that runs, or the next one.
///
/// The page reads the offer, counts it down and says it in the buyer's
/// language. The words are ready to print.
public struct SeatLayerTicketOffer: Sendable, Equatable {
    /// Whether the offer runs now. False for one that starts later.
    public let running: Bool
    /// Whether the organizer calls it an early bird: its own mark and colour.
    public let earlyBird: Bool
    /// The offer's name, "Early bird".
    public let name: String
    /// What stands over the name, "Current ticket offer". Nil for an offer on
    /// some ticket types only, which says its name and its end.
    public let kicker: String?
    /// Its facts in one line, "€60 · 12 available · 2d 5h left"; empty without
    /// any. While it counts down, a new snapshot comes with each minute.
    public let line: String
    /// How the offer works, for a press on the "i"; nil where `kicker` is.
    public let detail: String?
    /// The name of that "i" for a screen reader; nil where `detail` is.
    public let detailLabel: String?

    public init(
        running: Bool = true,
        earlyBird: Bool = false,
        name: String,
        kicker: String? = nil,
        line: String = "",
        detail: String? = nil,
        detailLabel: String? = nil
    ) {
        self.running = running
        self.earlyBird = earlyBird
        self.name = name
        self.kicker = kicker
        self.line = line
        self.detail = detail
        self.detailLabel = detailLabel
    }

    /// The offer as a screen reader hears it, in one sentence.
    var spoken: String {
        [kicker, name, line].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

public extension SeatLayerPickerSnapshot {
    /// The offer that sets the price of a category, or of its ticket type
    /// `tierId`; nil where the price is not on offer.
    func priceOffer(of categoryKey: String?, tierId: String? = nil) -> SeatLayerPriceOffer? {
        guard let category = categories.first(where: { $0.key == categoryKey }) else { return nil }
        if let tier = category.tiers.first(where: { $0.id == tierId }) { return tier.onOffer }
        return category.onOffer
    }

    /// The offer that sets the price of `line`, or nil. A line of a whole suite
    /// has none: the suite has a price of its own.
    func priceOffer(of line: SeatLayerPickerCartLine) -> SeatLayerPriceOffer? {
        guard line.suite == nil else { return nil }
        return priceOffer(of: line.categoryKey, tierId: line.tierId)
    }
}

// MARK: - Decoding

/// `onOffer`, on a category or a ticket type.
func decodeSeatLayerPriceOffer(_ value: JSONValue?) -> SeatLayerPriceOffer? {
    guard let item = value?.objectValue else { return nil }
    return SeatLayerPriceOffer(
        name: seatLayerPickerPrintable(item["name"]),
        earlyBird: item["earlyBird"]?.boolValue ?? false,
        previousPrice: item["previousPrice"]?.doubleValue.flatMap { $0.isFinite ? $0 : nil }
    )
}

/// `snapshot.offer`. Without a name there is no offer to draw.
func decodeSeatLayerTicketOffer(_ value: JSONValue?) -> SeatLayerTicketOffer? {
    guard let item = value?.objectValue,
          let name = seatLayerPickerPrintable(item["name"]) else { return nil }
    return SeatLayerTicketOffer(
        running: item["running"]?.boolValue ?? true,
        earlyBird: item["earlyBird"]?.boolValue ?? false,
        name: name,
        kicker: seatLayerPickerPrintable(item["kicker"]),
        line: seatLayerPickerPrintable(item["line"]) ?? "",
        detail: seatLayerPickerPrintable(item["detail"]),
        detailLabel: seatLayerPickerPrintable(item["detailLabel"])
    )
}

// MARK: - The banner's colours

/// What the banner of an offer paints.
struct SeatLayerPickerOfferInk: Equatable {
    /// The ground at the top of the reading side, and at the opposite corner.
    let ground: SeatLayerPickerInkColor
    let groundEnd: SeatLayerPickerInkColor
    let border: SeatLayerPickerInkColor
    /// The words over the name, and an ordinary offer's mark.
    let ink: SeatLayerPickerInkColor
}

/// The banner's colours: an early bird's gold, fading, or a wash of the accent.
///
/// - Parameter page: what the gold is mixed into. On light it is the page's own
///   ground, because into the grey of a card gold turns muddy.
func seatLayerPickerOfferInk(
    earlyBird: Bool,
    gold: SeatLayerPickerInkColor,
    accent: SeatLayerPickerInkColor,
    page: SeatLayerPickerInkColor,
    surface: SeatLayerPickerInkColor,
    divider: SeatLayerPickerInkColor,
    text: SeatLayerPickerInkColor
) -> SeatLayerPickerOfferInk {
    let ground: SeatLayerPickerInkColor
    let groundEnd: SeatLayerPickerInkColor
    let border: SeatLayerPickerInkColor
    if earlyBird {
        ground = SeatLayerPickerInk.blend(gold, 0.14, over: page)
        groundEnd = SeatLayerPickerInk.blend(gold, 0.04, over: page)
        border = SeatLayerPickerInk.blend(gold, 0.58, over: page)
    } else {
        ground = SeatLayerPickerInk.blend(accent, 0.08, over: surface)
        groundEnd = ground
        // The divider can be translucent, so it is laid on the ground first.
        border = SeatLayerPickerInk.blend(
            accent,
            0.34,
            over: SeatLayerPickerInk.blend(divider, 1, over: ground)
        )
    }
    return SeatLayerPickerOfferInk(
        ground: ground,
        groundEnd: groundEnd,
        border: border,
        ink: SeatLayerPickerInk.readable(accent, on: [ground, groundEnd], toward: text)
    )
}

// MARK: - The phone's open sheet

/// How tall the open sheet's region wants to be: the banner of the offer over
/// the cards, which take no more than their own bound, or over the empty
/// cart's tray.
func seatLayerPickerOpenRegionHeight(offer: Double, cart: Double, hasTickets: Bool) -> Double {
    max(0, offer) + (hasTickets ? min(cart, SeatLayerPickerCartBar.listMaxHeight) : cart)
}

// MARK: - The marks

/// The web picker's own drawings, each in its own box.
enum SeatLayerPickerOfferArt {
    static let tagBox = 24.0
    static let earlyBirdBox = 32.0
    static let tagStroke = 1.8

    /// An ordinary offer: a ticket tag, to be stroked.
    static let tag: CGPath = {
        let path = CGMutablePath()
        path.addPath(seatLayerParseSVGPath("""
        M20.6 13.6 13.7 20.5a2 2 0 0 1-2.8 0L3.5 13.1A2 2 0 0 1 3 11.7V4h7.7
        a2 2 0 0 1 1.4.6l8.5 8.5a.7.7 0 0 1 0 .5Z
        """))
        path.addEllipse(in: CGRect(x: 6.5, y: 7.5, width: 2, height: 2))
        return path.copy() ?? path
    }()

    /// An early bird: a tag with a per cent sign, to be filled.
    static let earlyBird: CGPath = seatLayerParseSVGPath("""
    M16 22.751a1.071 1.071 0 1 0 0-2.142 1.071 1.071 0 0 0 0 2.142Z
    M16 11.39a1.071 1.071 0 1 0 0-2.141 1.071 1.071 0 0 0 0 2.141Z
    M31.137.863A2.928 2.928 0 0 0 29.054 0H17.836c-.787 0-1.527.307-2.083.863
    L.863 15.753A2.93 2.93 0 0 0 0 17.836c0 .787.307 1.527.863 2.083
    l11.218 11.218A2.927 2.927 0 0 0 14.164 32c.787 0 1.527-.307 2.083-.863
    l14.89-14.89A2.928 2.928 0 0 0 32 14.164V2.946c0-.788-.307-1.527-.863-2.083Z
    M16 7.374a2.946 2.946 0 1 1 0 5.891 2.946 2.946 0 0 1 0-5.891Z
    m0 17.252a2.946 2.946 0 1 1 0-5.891 2.946 2.946 0 0 1 0 5.891Z
    m6.025-7.689H9.975a.938.938 0 0 1 0-1.875h12.05a.938.938 0 0 1 0 1.875Z
    m4.017-10.041a.938.938 0 1 1 0-1.875.938.938 0 0 1 0 1.875Z
    """)
    /// Where the early bird's orange starts and its gold ends, in its box.
    static let earlyBirdFrom = CGPoint(x: 29.492, y: 0)
    static let earlyBirdTo = CGPoint(x: 20.028, y: 36.183)
}
