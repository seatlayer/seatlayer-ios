#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// The type of one line on the seat card, at the default text size.
struct SeatLayerPickerCardType: Equatable {
    enum Weight: Equatable {
        case regular, medium, semibold, bold

        var font: Font.Weight {
            switch self {
            case .regular: return .regular
            case .medium: return .medium
            case .semibold: return .semibold
            case .bold: return .bold
            }
        }

        var uiFont: UIFont.Weight {
            switch self {
            case .regular: return .regular
            case .medium: return .medium
            case .semibold: return .semibold
            case .bold: return .bold
            }
        }
    }

    let size: Double
    let weight: Weight
    /// How tall a line is, as a multiple of its letters' size.
    var line = 1.2
    /// Whether its figures are all equally wide.
    var tabular = false
    /// The space between two letters, as a share of their size.
    var tracking = 0.0

    /// Where the seat is.
    static let place = Self(
        size: SeatLayerPickerSizeTokens.confirmMetaFontSize, weight: .medium, line: 1.3
    )
    /// What one of several seats costs, at the end of that line.
    static let each = Self(
        size: SeatLayerPickerSizeTokens.confirmMetaFontSize, weight: .regular, line: 1.3, tabular: true
    )
    /// What the seat is called.
    static let title = Self(
        size: SeatLayerPickerSizeTokens.confirmNameFontSize, weight: .bold, tracking: -0.015
    )
    /// A name that does not fit beside its price.
    static let longTitle = Self(
        size: SeatLayerPickerSizeTokens.confirmNameLongFontSize,
        weight: .bold,
        line: 25 / SeatLayerPickerSizeTokens.confirmNameLongFontSize,
        tracking: -0.015
    )
    static let price = Self(
        size: SeatLayerPickerSizeTokens.confirmPriceFontSize, weight: .bold, tabular: true, tracking: -0.015
    )
    /// The line of a box that is read at a glance.
    static let noteTitle = Self(
        size: SeatLayerPickerSizeTokens.confirmNoteFontSize, weight: .semibold, line: 1.4
    )
    /// The softer line under it.
    static let noteDetail = Self(
        size: SeatLayerPickerSizeTokens.confirmNoteFontSize, weight: .regular, line: 1.4
    )
    /// The small line under a question that counts.
    static let countDetail = Self(
        size: SeatLayerPickerSizeTokens.confirmMetaFontSize, weight: .regular, line: 1.3
    )
    static let tierName = Self(
        size: SeatLayerPickerSizeTokens.confirmTierFontSize, weight: .semibold, line: 1.3
    )
    static let tierPrice = Self(
        size: SeatLayerPickerSizeTokens.confirmTierFontSize, weight: .semibold, line: 1.3, tabular: true
    )
    static let tierNote = Self(
        size: SeatLayerPickerSizeTokens.confirmTierNoteFontSize, weight: .regular, line: 1.3
    )
    static let together = Self(
        size: SeatLayerPickerSizeTokens.confirmTogetherFontSize, weight: .medium
    )
    static let count = Self(
        size: SeatLayerPickerSizeTokens.confirmTogetherCountFontSize, weight: .bold, tabular: true
    )
    /// The card's answer.
    static let primary = Self(
        size: SeatLayerPickerSizeTokens.confirmPrimaryFontSize, weight: .bold
    )
    /// The way to look, beside the answer.
    static let quiet = Self(
        size: SeatLayerPickerSizeTokens.confirmQuietFontSize, weight: .semibold
    )
    /// The way to look, on the view.
    static let look = Self(
        size: SeatLayerPickerSizeTokens.confirmLookFontSize, weight: .semibold
    )

    /// How large the letters are drawn at the buyer's text size.
    func points(_ dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        seatLayerPickerCardScaled(size, dynamicTypeSize: dynamicTypeSize)
    }

    /// What a line has over the font's own, at the buyer's text size.
    func leading(_ dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let points = points(dynamicTypeSize)
        let own = UIFont.systemFont(ofSize: points, weight: weight.uiFont).lineHeight
        return max(0, points * CGFloat(line) - own)
    }

    /// How wide `text` draws on one line.
    func width(of text: String, dynamicTypeSize: DynamicTypeSize, boldText: Bool) -> Double {
        let points = Double(points(dynamicTypeSize))
        // Bold Text draws a weight one step heavier.
        let drawn: UIFont.Weight
        switch weight {
        case .regular: drawn = boldText ? .semibold : .regular
        case .medium: drawn = boldText ? .bold : .medium
        case .semibold: drawn = boldText ? .bold : .semibold
        case .bold: drawn = boldText ? .black : .bold
        }
        let font = tabular
            ? UIFont.monospacedDigitSystemFont(ofSize: CGFloat(points), weight: drawn)
            : UIFont.systemFont(ofSize: CGFloat(points), weight: drawn)
        let letters = Double((text as NSString).size(withAttributes: [.font: font]).width)
        return (letters + Double(text.count) * points * tracking).rounded(.up)
    }
}

private struct SeatLayerPickerCardTextModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let type: SeatLayerPickerCardType

    func body(content: Content) -> some View {
        let font = Font.system(size: type.points(dynamicTypeSize), weight: type.weight.font)
        let leading = type.leading(dynamicTypeSize)
        content
            .font(type.tabular ? font.monospacedDigit() : font)
            // A line keeps its height alone too, so that one line and two stand
            // in the same rhythm.
            .lineSpacing(leading)
            .padding(.vertical, leading / 2)
    }
}

extension View {
    /// Draws text as `type` says, at the buyer's text size.
    func seatLayerPickerCardText(_ type: SeatLayerPickerCardType) -> some View {
        modifier(SeatLayerPickerCardTextModifier(type: type))
    }

    /// Centres this view on the first line of text drawn beside it as `type`,
    /// in a stack aligned on the first baseline.
    func seatLayerPickerCentred(
        onFirstLineOf type: SeatLayerPickerCardType,
        dynamicTypeSize: DynamicTypeSize
    ) -> some View {
        seatLayerPickerCentredOnFirstLine(textSize: type.points(dynamicTypeSize))
    }

    /// Centres this view on the first line of text drawn beside it at `size`
    /// points, in a stack aligned on the first baseline.
    func seatLayerPickerCentredOnFirstLine(textSize size: CGFloat) -> some View {
        alignmentGuide(.firstTextBaseline) { mark in
            // Half the height of a capital over the baseline.
            mark[VerticalAlignment.center]
                + UIFont.systemFont(ofSize: size, weight: .bold).capHeight / 2
        }
    }
}

/// How wide `text` draws on one line at the card's type size: `size` points,
/// grown with Dynamic Type up to the card's ceiling, as
/// `seatLayerPickerFont(size:weight:)` draws it.
func seatLayerPickerCardTextWidth(
    _ text: String,
    size: Double,
    weight: UIFont.Weight,
    dynamicTypeSize: DynamicTypeSize,
    boldText: Bool = false
) -> Double {
    // Bold Text draws a weight one step heavier.
    let font = UIFont.systemFont(
        ofSize: seatLayerPickerCardScaled(size, dynamicTypeSize: dynamicTypeSize),
        weight: boldText ? .black : weight
    )
    return Double((text as NSString).size(withAttributes: [.font: font]).width)
}

/// `size` points as the card draws them at the buyer's text size.
func seatLayerPickerCardScaled(_ size: Double, dynamicTypeSize: DynamicTypeSize) -> CGFloat {
    let category = UIContentSizeCategory(min(dynamicTypeSize, seatLayerPickerCardTypeCeiling))
    return UIFontMetrics(forTextStyle: .body).scaledValue(
        for: CGFloat(size),
        compatibleWith: UITraitCollection(preferredContentSizeCategory: category)
    )
}
#endif
