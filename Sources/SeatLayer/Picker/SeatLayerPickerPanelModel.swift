import Foundation

// What the wide layout's side panel decides before it draws anything.

/// One row of the side panel's price list.
struct SeatLayerPickerPriceRow: Sendable, Equatable {
    /// Tells the rows apart: a category and its whole suites have a row each.
    let id: String
    /// The category the row filters the map by.
    let categoryKey: String
    /// The category's name, or that of its whole suites, as the page sent it.
    let name: String
    /// What it costs, a spread with both ends; nil where there is no price to
    /// print.
    let amount: String?
    /// The price before a ticket offer, by the price chips' own rule, or nil.
    let previousAmount: String?
    /// The offer that sets the price, whose mark follows the name; nil without
    /// one, and on a price that is sold out.
    let offer: SeatLayerPriceOffer?
    /// The category's colour.
    let colorHex: String
    /// Whether the map shows only this category now.
    let selected: Bool
    /// Whether the page counts seats and none of this category is left.
    let soldOut: Bool
    /// The full sentence a screen reader hears.
    let accessibilityLabel: String
}

enum SeatLayerPickerPanelModel {
    /// The price list: a row for each line that the price chips have too. A row
    /// has the room for both ends of a spread.
    static func priceRows(
        snapshot: SeatLayerPickerSnapshot?,
        amount: (Double) -> String,
        soldOutSuffix: String,
        countsSeats: Bool
    ) -> [SeatLayerPickerPriceRow] {
        let filter = snapshot?.map.categoryFilter ?? []
        // A list needs no row for "All prices": the row that is on switches
        // itself off.
        return SeatLayerPickerPriceLines.lines(
            snapshot: snapshot,
            countsSeats: countsSeats,
            amount: amount
        ).map { line in
            SeatLayerPickerPriceRow(
                id: line.id,
                categoryKey: line.categoryKey,
                name: line.label,
                amount: line.range,
                previousAmount: line.soldOut ? nil : line.previousPrice,
                offer: line.soldOut ? nil : line.offer,
                colorHex: line.colorHex,
                selected: filter.contains(line.categoryKey),
                soldOut: line.soldOut,
                accessibilityLabel: line.spoken(line.range, soldOutWord: soldOutSuffix)
            )
        }
    }

    /// What stands over the price list: "Seat categories" where nothing on sale
    /// costs anything, for the list then has names only.
    static func pricesHeading(_ snapshot: SeatLayerPickerSnapshot?) -> SeatLayerPickerStringKey {
        SeatLayerPickerPriceLines.allFree(SeatLayerPickerPriceLines.onSale(snapshot))
            ? .seatCategories
            : .ticketPrices
    }

    /// Whether the panel lists the venue's sections: where the app asks for it,
    /// draws the list itself, or a screen reader is on, for which the list is
    /// the way to a section that the map cannot offer.
    static func listsSections(
        _ chrome: SeatLayerPickerChromeOptions,
        hostDraws: Bool,
        screenReader: Bool
    ) -> Bool {
        chrome.sectionNavigator || hostDraws || screenReader
    }

    /// Whether the best-seats card stands under "Your seats". It is the empty
    /// cart's way to seats, so the first ticket takes its place.
    static func offersBestSeats(salesClosed: Bool, tickets: Int) -> Bool {
        !salesClosed && tickets == 0
    }

    /// Whether "Your seats" stands over them. While sales are closed an empty
    /// cart has nothing to stand under it: the foot says why.
    static func headsSeats(salesClosed: Bool, tickets: Int) -> Bool {
        !salesClosed || tickets > 0
    }

    /// Whether the prices, the best-seats card and the tickets scroll as one
    /// list. Large text can give the parts over the tickets the panel's whole
    /// height, and a ticket that cannot be seen cannot be given back.
    static func scrollsAsOneList(textScale: Double) -> Bool {
        textScale > SeatLayerPickerTypeScaleTokens.rail
    }

    /// The wide header's second line: when and where. The date is only ever
    /// the page's own words, written in the venue's time zone.
    static func eventLine(_ event: SeatLayerPickerEventDetails?) -> String? {
        let parts = [event?.startsAtLabel, event?.venue]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: seatLayerPickerFactSeparator)
    }
}
