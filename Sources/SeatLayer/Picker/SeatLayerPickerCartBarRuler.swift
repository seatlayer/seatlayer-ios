#if canImport(UIKit)
import UIKit

/// How wide the cart row's words are, in the system font the picker draws
/// them in, at the buyer's text size.
enum SeatLayerPickerCartBarRuler {
    /// The text size the picker's scaled fonts use for `size` points.
    static func scaled(_ size: Double, category: UIContentSizeCategory) -> Double {
        UIFontMetrics(forTextStyle: .body).scaledValue(
            for: size,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: category)
        )
    }

    static func width(
        _ text: String,
        size: Double,
        weight: UIFont.Weight,
        category: UIContentSizeCategory,
        evenFigures: Bool = false
    ) -> Double {
        guard !text.isEmpty else { return 0 }
        let points = scaled(size, category: category)
        let font = evenFigures
            ? UIFont.monospacedDigitSystemFont(ofSize: points, weight: weight)
            : UIFont.systemFont(ofSize: points, weight: weight)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    /// `label` whole, and each part a line may not break.
    ///
    /// - Parameter evenFigures: whether the figures are drawn all of one width.
    static func widths(
        _ label: String,
        size: Double,
        weight: UIFont.Weight,
        category: UIContentSizeCategory,
        evenFigures: Bool = false
    ) -> SeatLayerPickerCartBarWidths {
        func measured(_ text: String) -> Double {
            width(text, size: size, weight: weight, category: category, evenFigures: evenFigures)
        }
        return SeatLayerPickerCartBarWidths(
            whole: measured(label),
            parts: seatLayerPickerCartBarParts(label).map(measured)
        )
    }

    static func weight(_ token: Double) -> UIFont.Weight {
        switch token {
        case ..<350: return .light
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        case ..<750: return .bold
        case ..<850: return .heavy
        default: return .black
        }
    }
}
#endif
