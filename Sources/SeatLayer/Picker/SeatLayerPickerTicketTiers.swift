#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// Which ticket the seat is being bought as.
///
/// A labelled set of rows rather than a dropdown: on a card this small the
/// prices are the point of the choice, and a closed menu hides them. The chosen
/// row has a filled mark and a border in the accent, so it is found at a
/// glance; a screen reader hears it as selected.
public struct SeatLayerPickerTicketTierChoices: View {
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let tiers: [CategoryTier]
    private let fallbackCurrency: String
    private let enabled: Bool
    private let offers: [String: SeatLayerPriceOffer]
    private let showPrice: Bool
    /// The colours of the card around it, where that has read the event's own.
    private var palette: SeatLayerPickerPalette?
    @Binding private var selection: String?

    /// - Parameters:
    ///   - compact: Retained for source compatibility; nothing reads it.
    ///   - offers: the ticket offer that sets a type's price, by the type's id.
    ///     A seat's own types do not carry theirs:
    ///     `SeatLayerPickerSnapshot.priceOffer(of:tierId:)` finds it. For a type
    ///     that is not in it, its own `onOffer` is used.
    ///   - showPrice: whether the rows say what each type costs.
    public init(
        tiers: [CategoryTier],
        fallbackCurrency: String,
        selection: Binding<String?>,
        enabled: Bool = true,
        compact: Bool = false,
        offers: [String: SeatLayerPriceOffer] = [:],
        showPrice: Bool = true
    ) {
        self.tiers = tiers
        self.fallbackCurrency = fallbackCurrency
        self.enabled = enabled
        self.offers = offers
        self.showPrice = showPrice
        _selection = selection
    }

    /// The same rows in the colours of the card around them.
    func painted(_ palette: SeatLayerPickerPalette) -> Self {
        var copy = self
        copy.palette = palette
        return copy
    }

    public var body: some View {
        let palette = self.palette ?? resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: nil
        )
        VStack(spacing: SeatLayerPickerSizeTokens.confirmTierGap) {
            ForEach(tiers, id: \.id) { tier in
                let selected = selection == tier.id
                Button { selection = tier.id } label: {
                    row(tier, selected: selected, palette: palette)
                }
                .buttonStyle(SeatLayerPickerCardPressStyle())
                .disabled(!enabled)
                .accessibilityLabel(spoken(tier))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("seatlayer-tier-\(tier.id)")
            }
        }
        .onAppear { normalizeSelection(tiers.map(\.id)) }
        .onChange(of: tiers.map(\.id), perform: normalizeSelection)
    }

    private func row(
        _ tier: CategoryTier,
        selected: Bool,
        palette: SeatLayerPickerPalette
    ) -> some View {
        // What marks the row is seen on its own ground: a pale or a navy accent
        // is walked toward the text until it is.
        let mark = palette.accentInk(on: palette.quietGround, floor: 3)
        let shape = RoundedRectangle(
            cornerRadius: SeatLayerPickerRadiusTokens.confirmTier,
            style: .continuous
        )
        let price = priceText(tier)
        return HStack(spacing: SeatLayerPickerSizeTokens.confirmTierMarkGap) {
            Circle()
                .strokeBorder(
                    selected ? mark : palette.mutedText,
                    lineWidth: selected ? 6 : 2
                )
                .frame(
                    width: SeatLayerPickerSizeTokens.confirmTierMark,
                    height: SeatLayerPickerSizeTokens.confirmTierMark
                )
            VStack(alignment: .leading, spacing: 2) {
                nameAndOffer(tier, palette: palette)
                if let guidance = guidance(tier) {
                    Text(guidance)
                        .seatLayerPickerCardText(.tierNote)
                        .foregroundColor(palette.inkOnQuiet(palette.mutedText))
                }
                // Large letters leave no room for a name beside a price.
                if let price, dynamicTypeSize.isAccessibilitySize {
                    priceLabel(price, palette: palette)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let price, !dynamicTypeSize.isAccessibilitySize {
                priceLabel(price, palette: palette)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, SeatLayerPickerSizeTokens.confirmTierPadX)
        .padding(.vertical, SeatLayerPickerSizeTokens.confirmTierPadY)
        .frame(maxWidth: .infinity, minHeight: SeatLayerPickerSizeTokens.confirmTierHeight)
        .background(palette.quietGround)
        .clipShape(shape)
        .overlay {
            if selected { shape.strokeBorder(mark, lineWidth: 2) }
        }
        .contentShape(shape)
    }

    /// The type's name and the offer that sets its price: on one line, or the
    /// offer under the name where they do not fit on it.
    @ViewBuilder
    private func nameAndOffer(_ tier: CategoryTier, palette: SeatLayerPickerPalette) -> some View {
        let name = Text(tier.name)
            .seatLayerPickerCardText(.tierName)
            .foregroundColor(palette.text)
        if let offer = priceOffer(of: tier), let offerName = offer.name {
            let badge = SeatLayerPickerOfferBadge(
                name: offerName,
                earlyBird: offer.earlyBird,
                ink: palette.inkOnQuiet(palette.accent),
                palette: palette
            )
            let under = VStack(alignment: .leading, spacing: 2) {
                name
                badge
            }
            if #available(iOS 16, macOS 13, *) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        name
                        badge
                    }
                    under
                }
            } else {
                under
            }
        } else {
            name
        }
    }

    private func priceLabel(_ price: String, palette: SeatLayerPickerPalette) -> some View {
        Text(price)
            .seatLayerPickerCardText(.tierPrice)
            .foregroundColor(palette.text)
            .lineLimit(1)
            .fixedSize()
    }

    private func priceOffer(of tier: CategoryTier) -> SeatLayerPriceOffer? {
        offers[tier.id] ?? tier.onOffer
    }

    private func guidance(_ tier: CategoryTier) -> String? {
        SeatLayerPickerTiering.guidance(
            for: tier,
            companionFallback: style.strings.text(.tierCompanionGuidance)
        )
    }

    private func priceText(_ tier: CategoryTier) -> String? {
        guard showPrice, let quote = SeatLayerPickerTiering.quote(
            for: tier,
            fallbackCurrency: fallbackCurrency
        ) else { return nil }
        return seatLayerPickerMoney(
            quote.amount,
            currency: quote.currency ?? fallbackCurrency,
            style: style
        )
    }

    /// Chooses the first type where the chosen one is not among `ids`.
    private func normalizeSelection(_ ids: [String]) {
        guard let first = ids.first, !ids.contains(where: { $0 == selection }) else { return }
        selection = first
    }

    private func spoken(_ tier: CategoryTier) -> String {
        [tier.name, priceOffer(of: tier)?.name, priceText(tier), guidance(tier)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}
#endif
