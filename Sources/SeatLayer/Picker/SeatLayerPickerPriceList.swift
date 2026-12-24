#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

private struct SeatLayerPickerPriceListHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// What each colour on the map costs, as a list: one row per category, its
/// colour, its name and its price. Whole suites have a row of their own where
/// single seats of their category sell too.
///
/// The wide layout draws it in the side panel, where there is room to name
/// every price; the phone keeps the row of chips, `SeatLayerPickerPriceLegend`.
/// A row is the same toggle a chip is: pressed, the map shows only that
/// category's seats; pressed again, everything. A price with nothing left is
/// struck through and stays a toggle.
public struct SeatLayerPickerPriceList: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.seatLayerPickerPanelScrolls) private var panelScrolls

    /// The rows' height, once laid out.
    @State private var height: CGFloat?

    public init() {}

    public var body: some View {
        let snapshot = controller.snapshot
        let currency = snapshot?.currency ?? "USD"
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: snapshot
        )
        let prices = SeatLayerPickerPanelModel.priceRows(
            snapshot: snapshot,
            amount: { seatLayerPickerMoney($0, currency: currency, style: style) },
            soldOutSuffix: style.strings.text(.soldOutTitle),
            countsSeats: controller.supports(capability: "category-availability-v1")
        )
        if !prices.isEmpty {
            Group {
                if panelScrolls {
                    // The whole panel scrolls, and the prices with it.
                    rows(prices, palette: palette)
                } else {
                    ScrollView(.vertical) {
                        rows(prices, palette: palette)
                            .background {
                                GeometryReader { list in
                                    Color.clear.preference(
                                        key: SeatLayerPickerPriceListHeightKey.self,
                                        value: list.size.height
                                    )
                                }
                            }
                    }
                    .seatLayerPickerBouncesOnlyWhenScrollable()
                    // A long list scrolls in its own bound, so that the buyer's
                    // seats stay in view under it.
                    .frame(height: min(
                        height ?? CGFloat(prices.count) * rowHeight,
                        CGFloat(SeatLayerPickerSizeTokens.widePriceListMaxHeight)
                    ))
                    .onPreferenceChange(SeatLayerPickerPriceListHeightKey.self) { measured in
                        guard measured.isFinite, measured > 0 else { return }
                        height = measured
                    }
                }
            }
            // The words line up with the panel's headings; a row's ground
            // reaches past them.
            .padding(
                .horizontal,
                SeatLayerPickerSizeTokens.widePanelPadX - SeatLayerPickerSizeTokens.widePriceRowPadX
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(
                style.strings.text(SeatLayerPickerPanelModel.pricesHeading(snapshot))
            )
            .accessibilityIdentifier("seatlayer-price-list")
        }
    }

    private var rowHeight: CGFloat { CGFloat(SeatLayerPickerSizeTokens.widePriceRowHeight) }

    private func rows(
        _ prices: [SeatLayerPickerPriceRow],
        palette: SeatLayerPickerPalette
    ) -> some View {
        VStack(spacing: 0) {
            ForEach(prices, id: \.id) { price in
                row(price, palette: palette)
            }
        }
    }

    private func row(
        _ price: SeatLayerPickerPriceRow,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let ground = seatLayerPickerBlend(palette.accent, 0.09, over: palette.surface)
        let ink = price.soldOut
            ? palette.mutedText
            : price.selected ? palette.accentInk(on: ground) : palette.text
        return Button {
            runPickerAction(controller) {
                // `focus` both ways: on flies to the category's seats, off
                // answers with the whole venue.
                _ = try await controller.setCategoryFilter(
                    price.selected ? [] : [price.categoryKey],
                    focus: true
                )
            }
        } label: {
            nameAndAmount(price, ink: ink, ground: ground, palette: palette)
            .foregroundColor(ink)
            .padding(.horizontal, SeatLayerPickerSizeTokens.widePriceRowPadX)
            .frame(maxWidth: .infinity, minHeight: rowHeight)
            .background(price.selected ? ground : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!controller.isReady)
        .accessibilityLabel(price.accessibilityLabel)
        .accessibilityAddTraits(price.selected ? .isSelected : [])
    }

    /// The name, and its price at the end of the same line. Where a long price
    /// in large text leaves the name too little of the line, the price goes
    /// under it: a price says nothing without its name.
    @ViewBuilder
    private func nameAndAmount(
        _ price: SeatLayerPickerPriceRow,
        ink: Color,
        ground: Color,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let line = HStack(spacing: SeatLayerPickerSizeTokens.widePriceDotGap) {
            name(price, ground: ground, palette: palette)
                .frame(
                    minWidth: 0,
                    idealWidth: nameLeastWidth,
                    maxWidth: .infinity,
                    alignment: .leading
                )
            amount(price, ink: ink, palette: palette)
                .fixedSize()
        }
        if #available(iOS 16.0, *), price.amount != nil {
            ViewThatFits(in: .horizontal) {
                line
                VStack(spacing: 0) {
                    name(price, ground: ground, palette: palette)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    amount(price, ink: ink, palette: palette)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        } else {
            line
        }
    }

    /// 40 per cent of the panel's row.
    private var nameLeastWidth: CGFloat {
        0.4 * CGFloat(
            SeatLayerPickerSizeTokens.widePanelWidth - 2 * SeatLayerPickerSizeTokens.widePanelPadX
        )
    }

    private func name(
        _ price: SeatLayerPickerPriceRow,
        ground: Color,
        palette: SeatLayerPickerPalette
    ) -> some View {
        HStack(spacing: SeatLayerPickerSizeTokens.widePriceDotGap) {
            Circle()
                .fill(price.soldOut
                    ? palette.mutedText
                    : Color(uiColor: UIColor(slHex: price.colorHex) ?? .systemIndigo))
                .frame(
                    width: SeatLayerPickerSizeTokens.widePriceDotSize,
                    height: SeatLayerPickerSizeTokens.widePriceDotSize
                )
                .opacity(price.soldOut ? SeatLayerPickerOpacityTokens.legendSoldOut : 1)
            HStack(spacing: 5) {
                Text(price.name)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.widePriceFontSize,
                        weight: .semibold
                    )
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let offer = price.offer, offer.name != nil {
                    SeatLayerPickerOfferMark(
                        earlyBird: offer.earlyBird,
                        ink: palette.accentInk(on: price.selected ? ground : palette.surface),
                        palette: palette
                    )
                }
            }
        }
    }

    private func amount(
        _ price: SeatLayerPickerPriceRow,
        ink: Color,
        palette: SeatLayerPickerPalette
    ) -> some View {
        HStack(spacing: SeatLayerPickerSizeTokens.widePriceDotGap) {
            if let previous = price.previousAmount {
                Text(previous)
                    .strikethrough(true, color: palette.mutedText)
                    .seatLayerPickerFont(size: 11)
                    .foregroundColor(palette.mutedText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            if let amount = price.amount {
                Text(amount)
                    .strikethrough(price.soldOut, color: ink)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.widePriceFontSize,
                        weight: .heavy
                    )
                    .monospacedDigit()
            }
        }
    }
}

private struct SeatLayerPickerPanelScrollsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the side panel, or the phone's sheet, scrolls as one list, so
    /// that the lists in it do not scroll on their own.
    var seatLayerPickerPanelScrolls: Bool {
        get { self[SeatLayerPickerPanelScrollsKey.self] }
        set { self[SeatLayerPickerPanelScrollsKey.self] = newValue }
    }
}
#endif
