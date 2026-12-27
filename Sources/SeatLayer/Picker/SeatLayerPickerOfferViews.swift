#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

// What the picker draws of a ticket offer: its mark, its badge, and the banner
// over the prices. The words are the page's.

private enum SeatLayerPickerOfferMetrics {
    static let kickerSize: Double = 11
    static let nameSize: Double = 14
    static let lineSize: Double = 12
    static let lineGap: Double = 3
    static let markGap: Double = 6
    static let shortPadX: Double = 12
    static let shortPadY: Double = 9
    static let shortGap: Double = 8
    static let shortLineGap: Double = 2
    /// The symbol's circle is about a fifth wider than its size: drawn at 18.
    static let infoSize: Double = 15
    static let detailPadTop: Double = 9
    static let badgeMark: Double = 13
    static let badgeGap: Double = 4
}

/// The mark of an offer: a ticket tag in `ink`, or the early bird's orange tag
/// with a per cent sign.
///
/// It says nothing to a screen reader. Whoever places it reads out the offer's
/// name.
struct SeatLayerPickerOfferMark: View {
    let earlyBird: Bool
    /// The ink of an ordinary offer's tag.
    let ink: Color
    let palette: SeatLayerPickerPalette
    var size: Double = SeatLayerPickerSizeTokens.offerMarkSize

    var body: some View {
        Group {
            if earlyBird {
                Path(SeatLayerPickerOfferArt.earlyBird)
                    .scale(size / SeatLayerPickerOfferArt.earlyBirdBox, anchor: .topLeading)
                    .fill(LinearGradient(
                        colors: [palette.offerGoldDeep, palette.offerGold],
                        startPoint: unitPoint(SeatLayerPickerOfferArt.earlyBirdFrom),
                        endPoint: unitPoint(SeatLayerPickerOfferArt.earlyBirdTo)
                    ))
            } else {
                Path(SeatLayerPickerOfferArt.tag)
                    .scale(size / SeatLayerPickerOfferArt.tagBox, anchor: .topLeading)
                    .stroke(
                        ink,
                        style: StrokeStyle(
                            lineWidth: SeatLayerPickerOfferArt.tagStroke * size
                                / SeatLayerPickerOfferArt.tagBox,
                            lineCap: .round,
                            lineJoin: .round
                        )
                    )
            }
        }
        .frame(width: size, height: size)
        // A per cent sign reads the same way in every language.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    /// A point of the early bird's box, as a share of the drawn one.
    private func unitPoint(_ place: CGPoint) -> UnitPoint {
        let box = CGFloat(SeatLayerPickerOfferArt.earlyBirdBox)
        return UnitPoint(x: place.x / box, y: place.y / box)
    }
}

/// The mark of an offer as a picture, to stand in a line of text.
func seatLayerPickerOfferMarkImage(
    earlyBird: Bool,
    ink: Color,
    palette: SeatLayerPickerPalette,
    size: CGFloat
) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { drawing in
        let context = drawing.cgContext
        let box = CGFloat(
            earlyBird ? SeatLayerPickerOfferArt.earlyBirdBox : SeatLayerPickerOfferArt.tagBox
        )
        context.scaleBy(x: size / box, y: size / box)
        guard earlyBird else {
            context.addPath(SeatLayerPickerOfferArt.tag)
            context.setStrokeColor(UIColor(ink).cgColor)
            context.setLineWidth(CGFloat(SeatLayerPickerOfferArt.tagStroke))
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.strokePath()
            return
        }
        let colors = [UIColor(palette.offerGoldDeep).cgColor, UIColor(palette.offerGold).cgColor]
        guard let gold = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors as CFArray,
            locations: nil
        ) else { return }
        context.addPath(SeatLayerPickerOfferArt.earlyBird)
        context.clip()
        context.drawLinearGradient(
            gold,
            start: SeatLayerPickerOfferArt.earlyBirdFrom,
            end: SeatLayerPickerOfferArt.earlyBirdTo,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }.withRenderingMode(.alwaysOriginal)
}

/// The mark and the name of an offer in one line, where it says that a price
/// is on offer.
struct SeatLayerPickerOfferBadge: View {
    let name: String
    let earlyBird: Bool
    /// The ink of the name and of an ordinary offer's tag.
    let ink: Color
    let palette: SeatLayerPickerPalette

    var body: some View {
        HStack(spacing: SeatLayerPickerOfferMetrics.badgeGap) {
            SeatLayerPickerOfferMark(
                earlyBird: earlyBird,
                ink: ink,
                palette: palette,
                size: SeatLayerPickerOfferMetrics.badgeMark
            )
            Text(name)
                .seatLayerPickerFont(size: SeatLayerPickerOfferMetrics.kickerSize, weight: .bold)
                .foregroundColor(ink)
                .multilineTextAlignment(.leading)
        }
    }
}

/// The banner of the ticket offer that runs, or of the next one: its name, its
/// price, how many tickets are left and when it ends.
///
/// Draws nothing while the event has no offer, so it can be placed
/// unconditionally. The words are the page's.
public struct SeatLayerPickerOfferBanner: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the words behind the "i" are shown. The view keeps it while the
    /// page counts down, so a new minute does not close them.
    @State private var explaining = false

    public init() {}

    public var body: some View {
        if let offer = controller.snapshot?.offer {
            let palette = resolveSeatLayerPickerPalette(
                style: style,
                colorScheme: colorScheme,
                snapshot: controller.snapshot
            )
            let paint = resolvedPaint(offer, palette: palette)
            let shape = RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.peekButton)
            Group {
                if let kicker = offer.kicker {
                    whole(offer, kicker: kicker, ink: paint.ink.color, palette: palette)
                } else {
                    short(offer, ink: paint.ink.color, palette: palette)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { shape.fill(ground(paint)) }
            .overlay { shape.strokeBorder(paint.border.color, lineWidth: 1) }
            .animation(
                seatLayerPickerAnimation(.crossfade, reduceMotion: reduceMotion),
                value: explaining
            )
        }
    }

    // MARK: - The two forms

    /// An offer on the event's prices: its words, and the "i" beside them.
    private func whole(
        _ offer: SeatLayerTicketOffer,
        kicker: String,
        ink: Color,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let pad = SeatLayerPickerSizeTokens.offerPad
        // The "i" brings its own room.
        let trailing = offer.detail == nil ? pad : 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: SeatLayerPickerOfferMetrics.lineGap) {
                    Text(kicker)
                        .seatLayerPickerFont(
                            size: SeatLayerPickerOfferMetrics.kickerSize,
                            weight: .bold
                        )
                        .foregroundColor(ink)
                        .fixedSize(horizontal: false, vertical: true)
                    name(offer, ink: ink, palette: palette)
                    if !offer.line.isEmpty { line(offer, palette: palette) }
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, pad)
                .padding(.leading, pad)
                .padding(.trailing, trailing)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(SeatLayerPickerOfferSpoken(words: offer.spoken))
                if let detail = offer.detail {
                    info(offer, detail: detail, palette: palette)
                }
            }
            if explaining, let detail = offer.detail {
                VStack(alignment: .leading, spacing: SeatLayerPickerOfferMetrics.detailPadTop) {
                    Rectangle().fill(palette.divider).frame(height: 1)
                    Text(detail)
                        .seatLayerPickerFont(size: SeatLayerPickerOfferMetrics.lineSize)
                        .lineSpacing(2.5)
                        .foregroundColor(palette.mutedText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, pad)
                .padding(.bottom, pad)
                .transition(.opacity)
            }
        }
    }

    /// An offer on some ticket types: its name, and its end at the other side,
    /// or under the name where both do not fit.
    private func short(
        _ offer: SeatLayerTicketOffer,
        ink: Color,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let stacked = VStack(
            alignment: .leading,
            spacing: SeatLayerPickerOfferMetrics.shortLineGap
        ) {
            name(offer, ink: ink, palette: palette)
            line(offer, palette: palette)
        }
        return Group {
            if offer.line.isEmpty {
                name(offer, ink: ink, palette: palette)
            } else if #available(iOS 16.0, *) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        name(offer, ink: ink, palette: palette)
                        Spacer(minLength: SeatLayerPickerOfferMetrics.shortGap)
                        line(offer, palette: palette)
                    }
                    stacked
                }
            } else {
                stacked
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, SeatLayerPickerOfferMetrics.shortPadX)
        .padding(.vertical, SeatLayerPickerOfferMetrics.shortPadY)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SeatLayerPickerOfferSpoken(words: offer.spoken))
    }

    // MARK: - The words

    private func name(
        _ offer: SeatLayerTicketOffer,
        ink: Color,
        palette: SeatLayerPickerPalette
    ) -> some View {
        HStack(spacing: SeatLayerPickerOfferMetrics.markGap) {
            SeatLayerPickerOfferMark(
                earlyBird: offer.earlyBird,
                ink: ink,
                palette: palette,
                size: offer.earlyBird
                    ? SeatLayerPickerSizeTokens.offerMarkLargeSize
                    : SeatLayerPickerSizeTokens.offerMarkSize
            )
            Text(offer.name)
                .seatLayerPickerFont(size: SeatLayerPickerOfferMetrics.nameSize, weight: .heavy)
                .foregroundColor(palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func line(
        _ offer: SeatLayerTicketOffer,
        palette: SeatLayerPickerPalette
    ) -> some View {
        Text(offer.line)
            .seatLayerPickerFont(size: SeatLayerPickerOfferMetrics.lineSize)
            .foregroundColor(palette.mutedText)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
    }

    /// How the offer works, behind an "i". A screen reader hears the words as
    /// the button's value once it is pressed.
    private func info(
        _ offer: SeatLayerTicketOffer,
        detail: String,
        palette: SeatLayerPickerPalette
    ) -> some View {
        Button {
            explaining.toggle()
        } label: {
            Image(systemName: explaining ? "info.circle.fill" : "info.circle")
                .seatLayerPickerFont(size: SeatLayerPickerOfferMetrics.infoSize)
                .foregroundColor(explaining ? palette.text : palette.mutedText)
                .frame(
                    width: SeatLayerPickerSizeTokens.minimumHitTarget,
                    height: SeatLayerPickerSizeTokens.minimumHitTarget
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(offer.detailLabel ?? offer.name)
        .accessibilityValue(explaining ? detail : "")
        .accessibilityIdentifier("seatlayer-offer-about")
    }

    // MARK: - The ground

    private func resolvedPaint(
        _ offer: SeatLayerTicketOffer,
        palette: SeatLayerPickerPalette
    ) -> SeatLayerPickerOfferInk {
        seatLayerPickerOfferInk(
            earlyBird: offer.earlyBird,
            gold: SeatLayerPickerInkColor(palette.offerGold),
            accent: SeatLayerPickerInkColor(palette.accent),
            page: SeatLayerPickerInkColor(palette.dark ? palette.surface : palette.background),
            surface: SeatLayerPickerInkColor(palette.surface),
            divider: SeatLayerPickerInkColor(palette.divider),
            text: SeatLayerPickerInkColor(palette.text)
        )
    }

    private func ground(_ paint: SeatLayerPickerOfferInk) -> LinearGradient {
        let mirrored = layoutDirection == .rightToLeft
        return LinearGradient(
            colors: [paint.ground.color, paint.groundEnd.color],
            startPoint: mirrored ? .topTrailing : .topLeading,
            endPoint: mirrored ? .bottomLeading : .bottomTrailing
        )
    }
}

/// The words of a banner, heard as one. They are not said again with each
/// minute of the countdown.
private struct SeatLayerPickerOfferSpoken: ViewModifier {
    let words: String

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(words)
            .accessibilityIdentifier("seatlayer-offer-banner")
    }
}

/// How tall the banner of the event's ticket offer is on the phone's sheet,
/// with the room around it.
struct SeatLayerPickerOfferHeightKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}
#endif
