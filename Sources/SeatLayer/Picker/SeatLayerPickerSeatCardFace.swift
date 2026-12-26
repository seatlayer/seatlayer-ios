#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// The category's colour as a dot, with the thin ring that keeps a pale colour
/// visible.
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

/// The card's first two lines: where the seat is, then what it is called and
/// what it costs.
///
/// Nothing here is ever cut. A name that does not fit beside its price is drawn
/// smaller and takes another line; the price gives up nothing.
struct SeatLayerPickerSeatCardHead: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.layoutDirection) private var layoutDirection

    let names: SeatLayerPickerSeatCardNames
    /// The category's own colour, or nil for a card that leaves it out.
    let color: Color?
    /// What the page says the card's seats cost together. Nil where it says
    /// nothing.
    let price: String?
    /// What one of several costs, where they all cost the same.
    var each: String?
    /// What the page says in the place of a price: "Price on request".
    var priceWords: String?
    /// Whether the way out of the card stands at the end of the first line.
    let besideClose: Bool
    /// How wide these lines are, once the card has been laid out.
    let width: Double?
    let palette: SeatLayerPickerPalette

    var body: some View {
        VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.confirmMetaGap) {
            if !names.place.isEmpty || each != nil {
                placeLine
                    .padding(.trailing, besideClose ? closeRoom : 0)
            }
            nameLine
                .padding(.trailing, nameBesideClose ? closeRoom : 0)
            if let priceWords, !priceWords.isEmpty {
                Text(inOrder(priceWords))
                    .seatLayerPickerCardText(.place)
                    .foregroundColor(palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        // One stop for a screen reader: the seat, where it is, its price.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("seatlayer-confirmation-name")
        // The buyer who takes one more seat hears which they are now.
        .onChange(of: names.title) { title in
            UIAccessibility.post(notification: .announcement, argument: title)
        }
    }

    private var closeRoom: Double {
        SeatLayerPickerSizeTokens.confirmCloseSize - SeatLayerPickerSizeTokens.confirmViewInset
    }

    /// Without a line over it the name stands beside the way out.
    private var nameBesideClose: Bool {
        besideClose && names.place.isEmpty && each == nil
    }

    private var placeLine: some View {
        HStack(alignment: .lastTextBaseline, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: SeatLayerPickerSizeTokens.confirmHeadGap) {
                if !names.place.isEmpty {
                    if let color {
                        Circle()
                            .fill(color)
                            .frame(
                                width: SeatLayerPickerSizeTokens.confirmDot,
                                height: SeatLayerPickerSizeTokens.confirmDot
                            )
                            .seatLayerPickerCentred(onFirstLineOf: .place, dynamicTypeSize: dynamicTypeSize)
                    }
                    Text(inOrder(names.place))
                        .seatLayerPickerCardText(.place)
                        .foregroundColor(palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let each {
                Text(each)
                    .seatLayerPickerCardText(.each)
                    .foregroundColor(palette.mutedText)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, SeatLayerPickerSizeTokens.confirmPriceGap)
            }
        }
    }

    private var nameLine: some View {
        let type = nameFits ? SeatLayerPickerCardType.title : .longTitle
        return HStack(alignment: .lastTextBaseline, spacing: 0) {
            Text(inOrder(names.title))
                .kerning(type.points(dynamicTypeSize) * CGFloat(type.tracking))
                .seatLayerPickerCardText(type)
                .foregroundColor(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let price {
                Text(price)
                    .kerning(
                        SeatLayerPickerCardType.price.points(dynamicTypeSize)
                            * CGFloat(SeatLayerPickerCardType.price.tracking)
                    )
                    .seatLayerPickerCardText(.price)
                    .foregroundColor(palette.text)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, SeatLayerPickerSizeTokens.confirmPriceGap)
            }
        }
    }

    /// Whether the name stands on one line beside the price at its full size.
    private var nameFits: Bool {
        guard let width else { return true }
        let taken = price.map {
            textWidth($0, .price) + SeatLayerPickerSizeTokens.confirmPriceGap
        } ?? 0
        return textWidth(names.title, .title) <= width - taken - (nameBesideClose ? closeRoom : 0)
    }

    private func textWidth(_ text: String, _ type: SeatLayerPickerCardType) -> Double {
        type.width(
            of: text,
            dynamicTypeSize: dynamicTypeSize,
            boldText: legibilityWeight == .bold
        )
    }

    private func inOrder(_ line: String) -> String {
        seatLayerPickerLineInOrder(line, rightToLeft: layoutDirection == .rightToLeft)
    }

    private var spoken: String {
        [names.title, names.place, price ?? "", each ?? "", priceWords ?? ""]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

/// How many the card asks about: seats beside each other, standing tickets, or
/// guests at a table.
struct SeatLayerPickerCardCountRow: View {
    let row: SeatLayerPickerCountRow
    /// What the names of its parts begin with, for a test.
    let identifier: String
    let palette: SeatLayerPickerPalette
    /// Asks for one more or one fewer, 1 or -1; nil while the picker is busy.
    let onStep: ((Int) -> Void)?

    var body: some View {
        HStack(spacing: SeatLayerPickerSizeTokens.confirmStepGap) {
            VStack(alignment: .leading, spacing: 2) {
                // The row carries these words for a screen reader.
                Text(row.title)
                    .seatLayerPickerCardText(.together)
                    .foregroundColor(palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
                if let detail = row.detail {
                    Text(detail)
                        .seatLayerPickerCardText(.countDetail)
                        .foregroundColor(palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("\(identifier)-detail")
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if row.chooses {
                step("minus", name: row.fewer, by: -1, allowed: row.canTakeFewer)
                    .accessibilityIdentifier("\(identifier)-fewer")
            }
            Text(String(row.count))
                .seatLayerPickerCardText(.count)
                .foregroundColor(palette.text)
                .fixedSize()
                .frame(minWidth: SeatLayerPickerSizeTokens.confirmTogetherCountWidth)
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier("\(identifier)-count")
            if row.chooses {
                step("plus", name: row.more, by: 1, allowed: row.canTakeMore)
                    .accessibilityIdentifier("\(identifier)-more")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(row.title)
        .onChange(of: row.count) { count in
            UIAccessibility.post(notification: .announcement, argument: String(count))
        }
    }

    private func step(_ symbol: String, name: String, by step: Int, allowed: Bool) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: SeatLayerPickerRadiusTokens.confirmTier,
            style: .continuous
        )
        let action = allowed ? onStep : nil
        return Button { action?(step) } label: {
            SeatLayerPickerCardGlyph(
                symbol: symbol,
                box: SeatLayerPickerSizeTokens.confirmStepFontSize
            )
            .foregroundColor(action == nil ? palette.text.opacity(0.45) : palette.text)
            .frame(
                width: SeatLayerPickerSizeTokens.confirmStepSize,
                height: SeatLayerPickerSizeTokens.confirmStepSize
            )
            .background(palette.quietGround)
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(SeatLayerPickerCardPressStyle())
        .disabled(action == nil)
        .accessibilityLabel(name)
    }
}
#endif
