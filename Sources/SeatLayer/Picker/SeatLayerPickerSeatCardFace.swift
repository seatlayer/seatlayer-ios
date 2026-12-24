#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// What the phone's and the tablet's seat card share: the line that names the
/// seat and its price, and the one row of answers.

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

/// The category's colour as a dot, with the thin ring that keeps a pale colour
/// visible on the card.
struct SeatLayerPickerCategoryDot: View {
    let color: Color
    let palette: SeatLayerPickerPalette
    var size: Double = SeatLayerPickerSizeTokens.confirmDot

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .background { Circle().fill(palette.surface).padding(-2) }
            .background { Circle().fill(palette.divider.opacity(0.8)).padding(-3) }
            .accessibilityHidden(true)
    }
}

extension View {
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

/// How wide the card's name column was last laid out.
private struct SeatLayerPickerNameWidthKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// The card's first two lines: which seat this is and what it costs, then the
/// category's name.
///
/// The seat is named in one sentence. Where the sentence does not fit, the
/// section keeps the first line and "Row D · Seat 6" moves to the next one
/// whole, so the row and the seat are always read together. Nothing here is
/// ever cut: a longer name takes another line.
struct SeatLayerPickerSeatCardHead: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.layoutDirection) private var layoutDirection

    let place: SeatLayerPickerSeatPlace
    /// The category's own colour, or nil where the page named no category.
    let color: Color?
    /// The category, or what kind of suite it is.
    let categoryName: String?
    /// What the page says the seat costs. Nil draws no price: the page sent
    /// none, or the ticket types under this line each carry their own.
    let price: String?
    let palette: SeatLayerPickerPalette
    let strings: SeatLayerPickerStrings
    /// What the page says in the place of a price, after the category:
    /// "Price on request".
    var priceWords: String?

    @State private var nameWidth: Double?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if let color {
                SeatLayerPickerCategoryDot(color: color, palette: palette)
                    .seatLayerPickerCentredOnFirstLine(textSize: seatLayerPickerCardScaled(
                        SeatLayerPickerSizeTokens.confirmNameFontSize,
                        dynamicTypeSize: dynamicTypeSize
                    ))
                    .padding(.trailing, SeatLayerPickerSizeTokens.confirmHeadGap)
            }
            VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.confirmMetaGap) {
                name
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.confirmNameFontSize,
                        weight: .bold
                    )
                    .foregroundColor(palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let secondLine {
                    secondLine
                        .seatLayerPickerFont(
                            size: SeatLayerPickerSizeTokens.confirmMetaFontSize,
                            weight: .semibold
                        )
                        .foregroundColor(palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                GeometryReader { column in
                    Color.clear.preference(
                        key: SeatLayerPickerNameWidthKey.self,
                        value: Double(column.size.width)
                    )
                }
            }
            if let price {
                Text(price)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.confirmPriceFontSize,
                        weight: .heavy
                    )
                    .monospacedDigit()
                    .foregroundColor(palette.text)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, 10)
            }
        }
        .padding(.horizontal, SeatLayerPickerSizeTokens.confirmHeadPadX)
        .padding(.top, SeatLayerPickerSizeTokens.confirmHeadPadTop)
        .frame(
            maxWidth: .infinity,
            minHeight: SeatLayerPickerSizeTokens.confirmIdentityHeight,
            alignment: .top
        )
        .padding(.bottom, SeatLayerPickerSizeTokens.confirmHeadGapBelow)
        .onPreferenceChange(SeatLayerPickerNameWidthKey.self) { width in
            guard width > 0, abs((nameWidth ?? -1) - width) >= 0.5 else { return }
            nameWidth = width
        }
        // One stop for a screen reader: the seat, its category, its price.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder
    private var name: some View {
        if place.facts.isEmpty || fits(place.sentence) {
            Text(seatLayerPickerLineInOrder(
                place.sentence,
                rightToLeft: layoutDirection == .rightToLeft
            ))
        } else {
            VStack(alignment: .leading, spacing: 1) {
                if !place.section.isEmpty { Text(place.section) }
                Text(seatLayerPickerUnbrokenPlace(place.facts, fits: { fits($0) }))
            }
        }
    }

    /// The category in the muted ink, and the words for a price in the card's.
    private var secondLine: Text? {
        let category = categoryName ?? ""
        guard let priceWords, !priceWords.isEmpty else {
            return category.isEmpty ? nil : Text(category)
        }
        let price = Text(priceWords).foregroundColor(palette.text)
        return category.isEmpty ? price : Text(category + seatLayerPickerFactSeparator) + price
    }

    /// Whether `text` stands on one line of the name's column.
    private func fits(_ text: String) -> Bool {
        guard let nameWidth else { return true }
        let width = seatLayerPickerCardTextWidth(
            text,
            size: SeatLayerPickerSizeTokens.confirmNameFontSize,
            weight: .bold,
            dynamicTypeSize: dynamicTypeSize,
            boldText: legibilityWeight == .bold
        )
        return width.rounded(.up) <= nameWidth
    }

    private var spoken: String {
        let seat = strings.text(
            .seatIdentity,
            replacing: ["parts": place.parts.joined(separator: ", ")]
        )
        return [seat, categoryName ?? "", priceWords ?? "", price ?? ""]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

// MARK: - The answers

/// One of the quiet buttons in the card's answer row: a glyph, and its words
/// where the row has room for them.
///
/// Without `label` the button is a square, and `name` is only spoken.
struct SeatLayerPickerCardAction: View {
    let symbol: String
    let name: String
    var label: String?
    /// Whether the button has a faint ground of its own.
    var filled = false
    let palette: SeatLayerPickerPalette
    var style: SeatLayerPickerPartStyle?
    let action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: SeatLayerPickerSizeTokens.confirm3dGap) {
                Image(systemName: symbol)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.confirmActionIconSize * glyphScale,
                        weight: .semibold
                    )
                if let label {
                    Text(label)
                        .seatLayerPickerFont(
                            size: SeatLayerPickerSizeTokens.confirm3dFontSize,
                            weight: .bold
                        )
                        .lineLimit(1)
                }
            }
            .foregroundColor(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ground)
            .clipShape(shape)
            .overlay { shape.stroke(palette.divider, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityLabel(name)
    }

    /// The size is that of the box a glyph is drawn in. A cross fills the box
    /// where the others leave air, and an eye is wider than it is tall.
    private var glyphScale: Double {
        switch symbol {
        case "xmark": return 0.8
        case "eye": return 0.85
        default: return 1
        }
    }

    private var ink: Color {
        let resting = filled ? palette.mutedText : palette.text
        return action == nil ? resting.opacity(0.5) : resting
    }

    /// The divider's own colour at less than half strength: enough of a ground
    /// to read as a button, never enough to compete with the primary answer.
    private var ground: Color {
        if let styled = style?.background.flatMap({ UIColor(slHex: $0) }) {
            return Color(uiColor: styled)
        }
        return filled ? palette.divider.opacity(0.44) : .clear
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: style?.cornerRadius ?? SeatLayerPickerRadiusTokens.button,
            style: .continuous
        )
    }
}

/// A way to look at the seat before answering.
struct SeatLayerPickerCardLook {
    let symbol: String
    let label: String
    let name: String
    let action: (() -> Void)?
}

/// The card's one row of answers: a square to close the card, the way to look
/// at the seat, and the primary answer in what is left.
struct SeatLayerPickerCardAnswers<Primary: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight

    /// What the close button is called.
    let closeName: String
    /// Closes the card; nil while the picker is busy.
    let onClose: (() -> Void)?
    /// The way to look at the seat, with its words where they fit.
    let look: SeatLayerPickerCardLook?
    /// A second way to look, always a square.
    let extra: SeatLayerPickerCardLook?
    /// Every word the primary answer may show, so the row does not change
    /// shape when one replaces another.
    let primaryLabels: [String]
    /// The row's and its squares' height at the buyer's text size.
    let height: Double
    let palette: SeatLayerPickerPalette
    let closeStyle: SeatLayerPickerPartStyle?
    @ViewBuilder let primary: () -> Primary

    /// The row's width as last laid out.
    @State private var width: Double? = nil

    var body: some View {
        let row = seatLayerPickerAnswerRow(
            available: width ?? assumedWidth,
            squares: (extra == nil ? 1 : 2) * (height + seatLayerPickerAnswerGap),
            square: height,
            look: look.map { lookWidth($0) },
            primary: primaryLabels.map { textWidth($0, size: SeatLayerPickerSizeTokens.confirmPrimaryFontSize) }
                .max() ?? 0
        )
        Group {
            if row.stacked {
                VStack(spacing: seatLayerPickerAnswerGap) {
                    primary().frame(height: height)
                    others(row).frame(height: height)
                }
            } else {
                HStack(spacing: seatLayerPickerAnswerGap) {
                    others(row)
                    primary()
                }
                .frame(height: height)
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { geometry in
                Color.clear.preference(
                    key: SeatLayerPickerAnswerRowWidthKey.self,
                    value: Double(geometry.size.width)
                )
            }
        }
        .onPreferenceChange(SeatLayerPickerAnswerRowWidthKey.self) { measured in
            // A pass before the card has its size reports no width at all;
            // only a real width decides the row.
            guard measured > 0, abs((width ?? -1) - measured) >= 0.5 else { return }
            width = measured
        }
    }

    /// A phone card's row, until the row has been measured.
    private var assumedWidth: Double {
        SeatLayerPickerSizeTokens.confirmCardMaxWidth - 20
    }

    private func others(_ row: SeatLayerPickerAnswerRow) -> some View {
        HStack(spacing: seatLayerPickerAnswerGap) {
            SeatLayerPickerCardAction(
                symbol: "xmark",
                name: closeName,
                filled: true,
                palette: palette,
                style: closeStyle,
                action: onClose
            )
            // Alone under the primary answer it takes the whole row.
            .seatLayerPickerAnswerWidth(row.stacked && look == nil && extra == nil ? nil : height)
            if let extra {
                action(extra, words: false)
                    .seatLayerPickerAnswerWidth(row.stacked && look == nil ? nil : height)
            }
            if let look {
                action(look, words: row.words)
                    .seatLayerPickerAnswerWidth(
                        row.stacked ? nil : row.words ? lookWidth(look) : height
                    )
            }
        }
    }

    private func action(_ look: SeatLayerPickerCardLook, words: Bool) -> some View {
        SeatLayerPickerCardAction(
            symbol: look.symbol,
            name: look.name,
            label: words ? look.label : nil,
            palette: palette,
            action: look.action
        )
    }

    /// How wide a quiet button is with its words: its padding, its glyph, the
    /// gap and the words.
    private func lookWidth(_ look: SeatLayerPickerCardLook) -> Double {
        // A symbol is drawn a little wider than its point size.
        let glyph = Double(seatLayerPickerCardScaled(
            SeatLayerPickerSizeTokens.confirmActionIconSize,
            dynamicTypeSize: dynamicTypeSize
        )) * 1.3
        return (2 * SeatLayerPickerSizeTokens.confirm3dPadX
            + glyph
            + SeatLayerPickerSizeTokens.confirm3dGap
            + textWidth(look.label, size: SeatLayerPickerSizeTokens.confirm3dFontSize)).rounded(.up)
    }

    private func textWidth(_ text: String, size: Double) -> Double {
        seatLayerPickerCardTextWidth(
            text,
            size: size,
            weight: .bold,
            dynamicTypeSize: dynamicTypeSize,
            boldText: legibilityWeight == .bold
        ).rounded(.up)
    }
}

private extension View {
    /// `width` points wide, or as wide as the row lets it be for nil.
    func seatLayerPickerAnswerWidth(_ width: Double?) -> some View {
        frame(width: width.map { CGFloat($0) })
            .frame(maxWidth: width == nil ? .infinity : nil)
    }
}

/// The answer row's width, for whether the answers fit side by side.
struct SeatLayerPickerAnswerRowWidthKey: PreferenceKey {
    static let defaultValue: Double = 0
    // The widest report wins: the views inside the row report nothing, which
    // reaches here as the default.
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}
#endif
