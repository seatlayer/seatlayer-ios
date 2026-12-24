import Foundation

// What the prices say, line by line. The chips over the phone's map and the
// list beside the wide one are drawn from the same lines, so they cannot
// disagree.

/// One line of the prices: a category, or the whole suites of one.
struct SeatLayerPickerPriceLine: Sendable, Equatable {
    /// Tells the two lines of one category apart.
    let id: String
    /// The category the line filters the map by.
    let categoryKey: String
    /// The category's colour.
    let colorHex: String
    let label: String
    /// The lowest price, written out; nil where there is none to print.
    let lowest: String?
    /// The highest price, where it is another one.
    let highest: String?
    /// What stands in the place of a price: "On request".
    let words: String?
    /// The ticket offer that sets the price.
    let offer: SeatLayerPriceOffer?
    /// The price before that offer.
    let previousPrice: String?
    let soldOut: Bool

    /// The whole price, for a line with room: "€30–€40".
    var range: String? {
        if let words { return words }
        if let lowest, let highest { return "\(lowest)–\(highest)" }
        return lowest
    }

    /// The price on a chip. A spread does not fit one, so it is its floor:
    /// "€30+".
    var floor: String? {
        if let words { return words }
        if let lowest, highest != nil { return "\(lowest)+" }
        return lowest
    }

    /// What a screen reader says, with the price as it is drawn.
    func spoken(_ amount: String?, soldOutWord: String) -> String {
        let named = amount.map { "\(label) — \($0)" } ?? label
        return [named, offer?.name ?? "", soldOut ? soldOutWord : ""]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

enum SeatLayerPickerPriceLines {
    /// The categories a buyer can take a place in.
    static func onSale(_ snapshot: SeatLayerPickerSnapshot?) -> [SeatLayerPickerCategory] {
        snapshot?.categories.filter { !$0.notForSale } ?? []
    }

    /// Whether nothing on sale costs anything: the prices then name the
    /// categories only, never "Free" five times over.
    static func allFree(_ categories: [SeatLayerPickerCategory]) -> Bool {
        categories.allSatisfy { category in
            category.wholeSuites == nil && (!category.hasPrice || category.priceMax == 0)
        }
    }

    /// The lines for every category on sale. One that sells single seats and
    /// whole suites has a line for each.
    static func lines(
        snapshot: SeatLayerPickerSnapshot?,
        countsSeats: Bool,
        amount: (Double) -> String
    ) -> [SeatLayerPickerPriceLine] {
        let categories = onSale(snapshot)
        let namesOnly = allFree(categories)
        var all: [SeatLayerPickerPriceLine] = []
        for category in categories {
            all += lines(
                of: category,
                namesOnly: namesOnly,
                countsSeats: countsSeats,
                amount: amount
            )
        }
        return all
    }

    /// The line of one category, and after it the one of its whole suites.
    static func lines(
        of category: SeatLayerPickerCategory,
        namesOnly: Bool,
        countsSeats: Bool,
        amount: (Double) -> String
    ) -> [SeatLayerPickerPriceLine] {
        // A zero is believed only from a runtime that says it counts: without
        // `category-availability-v1` an absent or zero figure means "not known
        // yet", and striking a price the buyer can still book would lie.
        let soldOut = countsSeats && SeatLayerPickerLegendModel.isSoldOut(category)
        guard let suites = category.wholeSuites else {
            return [own(category, namesOnly: namesOnly, soldOut: soldOut, amount: amount)]
        }
        let whole = line(of: suites, in: category, soldOut: soldOut, amount: amount)
        guard suites.beside else { return [whole] }
        return [
            own(category, namesOnly: namesOnly, soldOut: soldOut, amount: amount),
            whole,
        ]
    }

    private static func own(
        _ category: SeatLayerPickerCategory,
        namesOnly: Bool,
        soldOut: Bool,
        amount: (Double) -> String
    ) -> SeatLayerPickerPriceLine {
        let priced = category.hasPrice && !namesOnly
        let spread = priced && category.priceMax != category.priceMin
        let offer = namesOnly ? nil : category.onOffer
        let before = priced ? offer?.previousPrice : nil
        return SeatLayerPickerPriceLine(
            id: "category:\(category.key)",
            categoryKey: category.key,
            colorHex: category.color,
            label: category.label,
            lowest: priced ? amount(category.priceMin) : nil,
            highest: spread ? amount(category.priceMax) : nil,
            words: nil,
            offer: offer,
            previousPrice: before.map { amount($0) },
            soldOut: soldOut
        )
    }

    private static func line(
        of suites: SeatLayerCategorySuites,
        in category: SeatLayerPickerCategory,
        soldOut: Bool,
        amount: (Double) -> String
    ) -> SeatLayerPickerPriceLine {
        let lowest = suites.priceMin
        let highest = lowest == nil || suites.priceMax == lowest ? nil : suites.priceMax
        // In the place of the category's own line it is that line.
        let kind = suites.beside ? "suites" : "category"
        return SeatLayerPickerPriceLine(
            id: "\(kind):\(category.key)",
            categoryKey: category.key,
            colorHex: category.color,
            label: suites.beside ? suites.label : category.label,
            lowest: lowest.map { amount($0) },
            highest: highest.map { amount($0) },
            words: lowest == nil ? suites.priceText : nil,
            offer: nil,
            previousPrice: nil,
            soldOut: soldOut
        )
    }
}
