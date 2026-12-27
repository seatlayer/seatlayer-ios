#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The wide layout's side panel, top to bottom: the ticket offer, what each
/// price is, the levels of the venue, the buyer's seats, and the way on at its
/// foot.
///
/// The foot always stands, with an empty cart too, so nothing in the panel
/// moves when the first ticket lands.
struct SeatLayerPickerWidePanel: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerBuilders) private var builders
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    let palette: SeatLayerPickerPalette
    let pricesVisible: Bool
    let floorStripVisible: Bool
    /// Whether the flat map stands beside the panel, and not a scene.
    let besideMap: Bool
    let onCheckout: SeatLayerPickerCheckoutHandler

    var body: some View {
        VStack(spacing: 0) {
            if controller.phase == .idle || controller.phase == .loading {
                SeatLayerPickerWidePanelLoading(palette: palette)
            } else {
                if scrollsAsOneList {
                    ScrollView(.vertical) {
                        VStack(spacing: 0) {
                            choices
                            tickets
                        }
                    }
                    .seatLayerPickerBouncesOnlyWhenScrollable()
                    .frame(maxHeight: .infinity)
                    .environment(\.seatLayerPickerPanelScrolls, true)
                } else {
                    choices
                    tickets
                    if presentation.confirmedCartLines.isEmpty { Spacer(minLength: 0) }
                }
                if controller.holdLapse != nil {
                    SeatLayerPickerPartHost(.holdLapse) { SeatLayerHoldLapseNotice() }
                        .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
                }
                if presentation.lastActionError != nil {
                    SeatLayerPickerPartHost(.actionError) { SeatLayerPickerActionError() }
                }
                foot
            }
        }
        // Text here grows as far as a sheet's does.
        .dynamicTypeSize(...seatLayerPickerSheetTypeCeiling)
    }

    private var scrollsAsOneList: Bool {
        SeatLayerPickerPanelModel.scrollsAsOneList(
            textScale: seatLayerPickerTypeScale(dynamicTypeSize)
        )
    }

    /// Everything over the tickets.
    @ViewBuilder
    private var choices: some View {
        if controller.snapshot?.offer != nil {
            SeatLayerPickerOfferBanner()
                .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
                .padding(.top, SeatLayerPickerSizeTokens.widePanelPadX)
        }
        if pricesVisible {
            SeatLayerPickerPanelHeading(
                style.strings.text(SeatLayerPickerPanelModel.pricesHeading(controller.snapshot)),
                palette: palette
            )
            // An app's own legend stands in the list's place.
            SeatLayerPickerPartHost(.legend) { SeatLayerPickerPriceList() }
        }
        if floorStripVisible {
            SeatLayerPickerPartHost(.floorStrip) {
                SeatLayerPickerFloorStrip(compact: false)
            }
            .dynamicTypeSize(...seatLayerPickerRailTypeCeiling)
            .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        if besideMap, SeatLayerPickerPanelModel.listsSections(
            style.options.chrome,
            hostDraws: builders[.sectionNavigator] != nil,
            screenReader: voiceOver
        ) {
            SeatLayerPickerPartHost(.sectionNavigator) {
                SeatLayerPickerSectionNavigator()
            }
            .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
            .frame(maxHeight: 190)
        }
        if SeatLayerPickerPanelModel.headsSeats(
            salesClosed: controller.saysSalesClosed,
            tickets: presentation.confirmedCartLines.count
        ) {
            SeatLayerPickerPanelHeading(
                style.strings.text(.yourSeats),
                palette: palette,
                top: SeatLayerPickerSizeTokens.widePanelSeatsHeadingPadTop
            )
        }
        if SeatLayerPickerPanelModel.offersBestSeats(
            salesClosed: controller.saysSalesClosed,
            tickets: presentation.confirmedCartLines.count
        ) {
            SeatLayerPickerPartHost(.bestAvailable) { SeatLayerBestSeatsForm() }
                .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
                .padding(.top, 8)
        }
    }

    /// What the buyer waits for, and the tickets chosen so far.
    @ViewBuilder
    private var tickets: some View {
        if controller.lineShape.hasNote {
            SeatLayerPickerLineNoteCard(waitingLine: controller.waitingLine)
                .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
                .padding(.vertical, 8)
        }
        if !presentation.confirmedCartLines.isEmpty {
            SeatLayerPickerPartHost(.cartList) { SeatLayerPickerCartList() }
                // The tickets take, and scroll in, the height the parts over
                // them leave.
                .frame(maxHeight: scrollsAsOneList ? nil : .infinity, alignment: .top)
        }
    }

    private var foot: some View {
        VStack(spacing: SeatLayerPickerSizeTokens.footTotalGap) {
            if controller.saysSalesClosed { SeatLayerPickerSalesClosedStatement() }
            SeatLayerPickerPanelTotalLine(palette: palette)
            SeatLayerPickerPartHost(.checkoutBar) {
                SeatLayerPickerCheckoutBar(onCheckout: onCheckout)
            }
        }
        .environment(\.seatLayerPickerCheckoutInPanel, true)
        .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

/// A heading in the side panel: "Ticket prices", "Your seats".
///
/// Drawn as given. Capitals are a language's own (a Turkish `i` becomes `İ`),
/// and a screen reader steps from one heading to the next.
struct SeatLayerPickerPanelHeading: View {
    let text: String
    let palette: SeatLayerPickerPalette
    let top: Double

    init(
        _ text: String,
        palette: SeatLayerPickerPalette,
        top: Double = SeatLayerPickerSizeTokens.widePanelHeadingPadTop
    ) {
        self.text = text
        self.palette = palette
        self.top = top
    }

    var body: some View {
        Text(text)
            .seatLayerPickerFont(
                size: SeatLayerPickerSizeTokens.widePanelHeadingFontSize,
                weight: .bold
            )
            .foregroundColor(palette.mutedText)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
            .padding(.top, top)
            .padding(.bottom, SeatLayerPickerSizeTokens.widePanelHeadingPadBottom)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The line over the panel's button: "No seats selected", or how many tickets
/// and what they come to.
struct SeatLayerPickerPanelTotalLine: View {
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swollen = false

    let palette: SeatLayerPickerPalette

    var body: some View {
        let ink = swollen ? palette.accentInk(on: palette.surface) : palette.text
        HStack(alignment: .firstTextBaseline, spacing: SeatLayerPickerSizeTokens.widePriceDotGap) {
            Text(summary)
                .seatLayerPickerFont(SeatLayerPickerTypeTokens.footTotalLabel)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let total {
                Text(total)
                    .seatLayerPickerFont(SeatLayerPickerTypeTokens.footTotalAmount)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .seatLayerPickerFlightTarget()
            }
        }
        .foregroundColor(ink)
        .animation(seatLayerPickerAnimation(.bump, reduceMotion: reduceMotion), value: swollen)
        .overlay(alignment: .trailing) {
            // The first ticket leaves before there is an amount: it lands where
            // that will stand.
            if total == nil {
                Color.clear.frame(width: 56, height: 1).seatLayerPickerFlightTarget()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([summary, total].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("seatlayer-panel-total-line")
        // The line answers a ticket landing in the cart, as the phone's does.
        .onChange(of: presentation.cartLanding) { landing in
            guard landing == .chipLanded, !reduceMotion else { return }
            swollen = true
            Task { @MainActor in
                try? await Task.sleep(
                    nanoseconds: UInt64(SeatLayerPickerMotionDurationTokens.bump) * 1_000_000
                )
                swollen = false
            }
        }
    }

    private var summary: String {
        let quantity = presentation.confirmedCartTotals.quantity
        guard quantity > 0 else { return style.strings.text(.noSeatsSelected) }
        return presentation.confirmedCountText ?? style.strings.ticketCount(quantity)
    }

    private var total: String? {
        let totals = presentation.confirmedCartTotals
        guard totals.quantity > 0,
              !totals.hasMixedCurrencies,
              let currency = totals.currency else { return nil }
        return seatLayerPickerMoney(totals.total, currency: currency, style: style)
    }
}

/// The panel while the event loads: the shape it is about to have, in grey
/// bars, so that nothing jumps when the prices land.
///
/// The bars breathe with the venue on the map beside them, and stand still
/// where less motion is asked for. The map already says that it loads, so a
/// screen reader is told nothing here.
struct SeatLayerPickerWidePanelLoading: View {
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var faint = false

    let palette: SeatLayerPickerPalette

    /// The panel's width inside its padding.
    private let inner = SeatLayerPickerSizeTokens.widePanelWidth
        - 2 * SeatLayerPickerSizeTokens.widePanelPadX

    var body: some View {
        VStack(spacing: 0) {
            SeatLayerPickerPanelHeading(style.strings.text(.ticketPrices), palette: palette)
            VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.widePanelPlaceholderBarGap) {
                bar(0.70)
                bar(0.55)
                bar(0.62)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
            .opacity(faint ? 0.55 : 1)
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.widePanelPlaceholderBarGap) {
                bar(0.40)
                RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.peekButton)
                    .fill(palette.divider)
                    .frame(height: SeatLayerPickerSizeTokens.widePanelPlaceholderButtonHeight)
            }
            .padding(.horizontal, SeatLayerPickerSizeTokens.widePanelPadX)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .opacity(faint ? 0.55 : 1)
            .accessibilityHidden(true)
        }
        .onAppear {
            guard !reduceMotion, !SeatLayerPickerMotion.capturing else { return }
            withAnimation(
                .easeInOut(duration: Double(SeatLayerPickerMotionDurationTokens.loadingBreath) / 1_000)
                    .repeatForever(autoreverses: true)
            ) {
                faint = true
            }
        }
        .accessibilityIdentifier("seatlayer-panel-loading")
    }

    private func bar(_ share: Double) -> some View {
        Capsule()
            .fill(palette.divider)
            .frame(
                width: inner * share,
                height: SeatLayerPickerSizeTokens.widePanelPlaceholderBarHeight
            )
    }
}

private struct SeatLayerPickerCheckoutInPanelKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the checkout button stands at the foot of the side panel. With an
    /// empty cart the best-seats card is in view above it there, so the button
    /// does not offer a second door to it, and its words may take a second line.
    var seatLayerPickerCheckoutInPanel: Bool {
        get { self[SeatLayerPickerCheckoutInPanelKey.self] }
        set { self[SeatLayerPickerCheckoutInPanelKey.self] = newValue }
    }
}
#endif
