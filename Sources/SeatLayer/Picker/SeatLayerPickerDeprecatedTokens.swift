import Foundation

// Measures of the cart card of version 0.9.0, which the picker no longer draws
// with. They keep their values, so that an app that reads one still builds.

public extension SeatLayerPickerSizeTokens {
    @available(*, deprecated, message: "The cart card draws with cartLineHeight alone.")
    static let cartCardLineGap: Double = 2
    @available(*, deprecated, message: "The cart card draws with cartLineHeight.")
    static let cartNameLineHeight: Double = 19
    @available(*, deprecated, message: "The cart card draws with cartLineHeight.")
    static let cartFactLineHeight: Double = 18
}

public extension SeatLayerPickerTypeTokens {
    @available(*, deprecated, message: "The cart card draws with cartValue.")
    static let cartCardName = SeatLayerPickerTypeToken(size: 15, weight: 700)
    @available(*, deprecated, message: "The cart card draws with cartText.")
    static let cartCardPosition = SeatLayerPickerTypeToken(size: 13, weight: 500)
    @available(*, deprecated, message: "The cart card draws with cartValue.")
    static let cartCardValue = SeatLayerPickerTypeToken(size: 13, weight: 700)
    @available(*, deprecated, message: "The cart card draws with cartAmount.")
    static let cartCardAmount = SeatLayerPickerTypeToken(size: 15, weight: 800)
}
