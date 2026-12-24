import Foundation

// What the wide layout's side panel decides before it draws anything.

/// One row of the side panel's price list.
struct SeatLayerPickerPriceRow: Sendable, Equatable {
    /// The category the row filters the map by.
    let categoryKey: String
    /// The category's name, as the page sent it.
    let name: String
    /// What it costs, or nil where the page sent no price.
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
    /// The price list: one row per category on sale, by the price chips' own
    /// rules for amounts and sold-out prices.
    static func priceRows(
        snapshot: SeatLayerPickerSnapshot?,
        amount: (Double) -> String,
        soldOutSuffix: String,
        countsSeats: Bool
    ) -> [SeatLayerPickerPriceRow] {
        let categories = snapshot?.categories.filter { !$0.notForSale } ?? []
        let chips = SeatLayerPickerLegendModel.chips(
            snapshot: snapshot,
            compact: true,
            currency: snapshot?.currency ?? "USD",
            allPricesLabel: "",
            amount: amount,
            soldOutSuffix: soldOutSuffix,
            countsSeats: countsSeats
        )
        // The first chip is "All prices". A list needs no such row: the row
        // that is on switches itself off.
        return zip(categories, chips.dropFirst()).map { category, chip in
            SeatLayerPickerPriceRow(
                categoryKey: category.key,
                name: category.label,
                amount: SeatLayerPickerLegendModel.amountText(category, amount: amount),
                previousAmount: chip.previousPrice,
                offer: chip.soldOut ? nil : category.onOffer,
                colorHex: category.color,
                selected: chip.selected,
                soldOut: chip.soldOut,
                accessibilityLabel: chip.accessibilityLabel
            )
        }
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
