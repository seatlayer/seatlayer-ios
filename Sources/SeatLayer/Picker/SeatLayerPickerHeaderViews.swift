#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI


enum SeatLayerPickerChromeMetrics {
    static let compactRailHeight = 44.0
    static let compactLegendPaintHeight = 30.0
    static let regularLegendPaintHeight = 40.0
    static let compactViewModePaintHeight = 32.0
    static let regularViewModePaintHeight = 40.0
    static let compactFloorPaintHeight = 30.0
    static let regularFloorPaintHeight = 36.0
    static let compactTruthPaintHeight = 20.0
}

/// Event identity, hold countdown, and optional close control.
public struct SeatLayerPickerHeader: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @State private var width = 0.0
    private let onClose: (() -> Void)?
    private let compact: Bool

    public init(onClose: (() -> Void)? = nil, compact: Bool = false) {
        self.onClose = onClose
        self.compact = compact
    }

    public var body: some View {
        SeatLayerHeaderBar(
            palette: resolveSeatLayerPickerPalette(
                style: style,
                colorScheme: colorScheme,
                snapshot: controller.snapshot
            ),
            title: eventName,
            details: SeatLayerPickerPanelModel.eventLine(controller.snapshot?.event),
            logoURL: controller.snapshot?.branding.logoURL,
            showsDetails: !style.options.hideEventDetails,
            compact: compact,
            onClose: onClose
        ) {
            switch pill {
            case .nothing:
                EmptyView()
            case .salesClosed:
                // Long words leave the event's name the other half of the
                // header. The cart says the same in full.
                SeatLayerPickerSalesClosedPill(room: width > 0 ? width / 2 : nil)
                    .fixedSize(horizontal: true, vertical: false)
            case .hold(let expiry):
                // Never hidden while the hold lives: a lapse ends the hold, and
                // the pill goes with it rather than being suppressed under it.
                SeatLayerPickerPartHost(.holdCountdown) {
                    SeatLayerPickerHoldCountdown(expiresAt: expiry)
                }
                .fixedSize(horizontal: true, vertical: false)
            case .turn:
                SeatLayerPickerLineTurnPill(waitingLine: controller.waitingLine)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .background {
            GeometryReader { geometry in
                Color.clear
                    .onAppear { width = geometry.size.width }
                    .onChange(of: geometry.size.width) { width = $0 }
            }
        }
    }

    private var pill: SeatLayerPickerHeaderPill {
        seatLayerPickerHeaderPill(
            controller.snapshot,
            line: controller.lineShape,
            showsClock: style.options.chrome.holdPill
        )
    }

    /// What the header calls this event.
    ///
    /// The host's own name wins over the chart's: it is the name the buyer
    /// already saw on the page that brought them here, and it is known before
    /// the runtime has answered anything.
    private var eventName: String? {
        if let named = style.options.eventName,
           !named.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return named
        }
        return controller.snapshot?.event.name
    }
}

/// The bar the event picker and the run picker wear: brand mark, name, an
/// optional line under it with the date and the venue, a pill (the hold clock)
/// and close.
struct SeatLayerHeaderBar<Pill: View>: View {
    @Environment(\.seatLayerPickerStyle) private var style
    let palette: SeatLayerPickerPalette
    /// Nil until a name is known: the bar reads "Choose seats".
    let title: String?
    /// When and where. The phone's bar keeps to the name.
    let details: String?
    let logoURL: String?
    let showsDetails: Bool
    let compact: Bool
    let onClose: (() -> Void)?
    @ViewBuilder let pill: () -> Pill

    var body: some View {
        HStack(spacing: 10) {
            SeatLayerHeaderLogo(logoURL: logoURL, palette: palette)
                .fixedSize()
            if showsDetails {
                VStack(alignment: .leading, spacing: 2) {
                    // The host's own name for the event first: it is known
                    // before the chart is, so the header reads as this event
                    // from the first frame rather than as a generic heading
                    // that changes under the buyer.
                    Text(title ?? style.strings.text(.chooseSeats))
                        .seatLayerPickerFont(size: compact ? 14 : 16, weight: compact ? .bold : .heavy)
                        .foregroundColor(palette.text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityAddTraits(.isHeader)
                    if !compact, let details {
                        Text(details)
                            .seatLayerPickerFont(size: 12)
                            .foregroundColor(palette.mutedText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            } else {
                Spacer(minLength: 0)
            }
            pill()
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .seatLayerPickerFont(size: 15, weight: .bold)
                        .frame(
                            width: SeatLayerPickerSizeTokens.minimumHitTarget,
                            height: SeatLayerPickerSizeTokens.minimumHitTarget
                        )
                }
                .foregroundColor(palette.text)
                .buttonStyle(.plain)
                .accessibilityLabel(style.strings.text(.close))
            }
        }
        .padding(.leading, compact ? 12 : 16)
        .padding(.trailing, 4)
        .padding(.vertical, compact ? 0 : 6)
        .frame(minHeight: SeatLayerPickerSizeTokens.headerHeight)
        .background(palette.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.divider).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(headerReadingOrder)
    }

    /// §4.10 reading order: the header is read first, at 800.
    private let headerReadingOrder = 800.0
}

/// The neutral pill that says why tickets can not be bought now.
///
/// Neutral, never the accent: this is a fact about the event, not a warning
/// about the buyer's own time.
public struct SeatLayerPickerSalesClosedPill: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let room: Double?

    public init() { self.room = nil }

    /// - Parameter room: the most the pill may take; its words end in an
    ///   ellipsis past that.
    init(room: Double?) { self.room = room }

    public var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        let words = SeatLayerPickerSalesClosedWords(controller.snapshot, strings: style.strings).pill
        HStack(spacing: gap) {
            Image(systemName: "lock.fill").accessibilityHidden(true)
            Text(words)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: cutWidth(words), alignment: .leading)
        }
        .seatLayerPickerFont(size: 12, weight: .bold)
        .foregroundColor(palette.mutedText)
        .padding(.horizontal, padding)
        .frame(minHeight: pillHeight)
        .background(palette.text.opacity(neutralWash))
        .clipShape(Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("seatlayer-sales-closed-pill")
    }

    /// The width the words are cut to, or nil where they fit.
    private func cutWidth(_ words: String) -> CGFloat? {
        guard let room else { return nil }
        let category = UIContentSizeCategory(dynamicTypeSize)
        let lock = SeatLayerPickerCartBarRuler.scaled(fontSize, category: category)
        let left = max(0, room - 2 * padding - gap - lock)
        let whole = SeatLayerPickerCartBarRuler.width(
            words, size: fontSize, weight: .bold, category: category
        )
        return whole > left ? left : nil
    }

    // tokens.json gap: the header pill's own height, insets and neutral ground.
    private let pillHeight = 28.0
    private let padding = 10.0
    private let gap = 5.0
    private let fontSize = 12.0
    private let neutralWash = 0.08
}

public struct SeatLayerPickerLogo: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        SeatLayerHeaderLogo(
            logoURL: controller.snapshot?.branding.logoURL,
            palette: resolveSeatLayerPickerPalette(
                style: style,
                colorScheme: colorScheme,
                snapshot: controller.snapshot
            )
        )
    }
}

/// The brand mark: the organizer's logo, or a seat on the accent.
struct SeatLayerHeaderLogo: View {
    let logoURL: String?
    let palette: SeatLayerPickerPalette

    var body: some View {
        Group {
            if let raw = logoURL,
               let url = URL(string: raw) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    ProgressView().tint(palette.onAccent)
                }
            } else {
                Image(systemName: "chair.lounge.fill")
                    .seatLayerPickerFont(size: 15, weight: .bold)
                    .foregroundColor(palette.onAccent)
            }
        }
        .frame(
            width: SeatLayerPickerSizeTokens.headerLogoSize,
            height: SeatLayerPickerSizeTokens.headerLogoSize
        )
        .background(palette.accent)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The picker's only clock.
///
/// Ticks twice a second so a second never appears to skip, floors at zero, and
/// inverts to a full accent with a breathing status light for the last minute
/// — which it also counts out, second by second, to a screen reader. It stops
/// the moment a read finds the hold gone, even when the snapshot in hand still
/// describes a live one: a clock still running over released seats is the one
/// thing that can leave a buyer reassured right up to a failed checkout.
public struct SeatLayerPickerHoldCountdown: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    private let expiresAt: Double

    public init(expiresAt: Double) {
        self.expiresAt = expiresAt
    }

    public var body: some View {
        if controller.snapshot?.hold.active == true, controller.holdLapse == nil {
            SeatLayerHoldClock(
                expiresAt: expiresAt,
                palette: resolveSeatLayerPickerPalette(
                    style: style,
                    colorScheme: colorScheme,
                    snapshot: controller.snapshot
                ),
                awaitingServer: controller.connection?.lineDown == true
            )
        }
    }
}

/// The hold clock: the event picker's and the run's.
struct SeatLayerHoldClock: View {
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Epoch milliseconds.
    let expiresAt: Double
    let palette: SeatLayerPickerPalette
    /// The line is down: at 0:00 the clock waits for the server's word.
    let awaitingServer: Bool
    /// Words before the clock, for a clock that does not count a hold.
    var words: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: tickSeconds)) { context in
            let remaining = seatLayerPickerHoldSecondsRemaining(
                expiresAt: expiresAt,
                now: context.date.timeIntervalSince1970
            )
            // With the line down, a clock at 0:00 waits there in grey: the
            // hold's end is the server's to say once the line is back.
            let waiting = remaining == 0 && awaitingServer
            let expiring = remaining <= seatLayerPickerHoldExpiringSeconds && !waiting
            let clock = seatLayerPickerHoldClock(remaining)
            HStack(spacing: 5) {
                statusLight(expiring: expiring, palette: palette, date: context.date)
                if let words {
                    Text(words)
                        .lineLimit(1)
                        .frame(maxWidth: wordsLimit(words))
                }
                Text(clock).monospacedDigit().fixedSize()
            }
            .seatLayerPickerFont(size: letters, weight: .bold)
            .foregroundColor(expiring ? palette.onAccent : waiting ? palette.mutedText : palette.text)
            .padding(.horizontal, 10)
            .frame(minHeight: pillHeight)
            .background(
                expiring
                    ? palette.accent
                    : waiting ? palette.mutedText.opacity(0.12) : palette.background
            )
            .clipShape(Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                words.map { "\($0) \(clock)" }
                    ?? style.strings.text(.heldFor, replacing: ["clock": clock])
            )
            // Announced politely on the minute, and every second of the
            // last one — an interruption a buyer cannot silence would be
            // worse than the deadline it describes.
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier("seatlayer-hold-countdown")
        }
    }

    /// The page's words can be long in some languages: past this share of the
    /// screen they are cut, before the clock is. Nil where they are shorter.
    private func wordsLimit(_ words: String) -> CGFloat? {
        let most: CGFloat = UIScreen.main.bounds.width * wordsShare
        let width = SeatLayerPickerCartBarRuler.width(
            words,
            size: letters,
            weight: .bold,
            category: UIContentSizeCategory(dynamicTypeSize)
        )
        return CGFloat(width) > most ? most : nil
    }

    @ViewBuilder
    private func statusLight(
        expiring: Bool,
        palette: SeatLayerPickerPalette,
        date: Date
    ) -> some View {
        if expiring {
            let breathe = !reduceMotion && Int(date.timeIntervalSince1970 * 2) % 2 == 0
            Circle()
                .fill(palette.onAccent)
                .frame(width: statusLightSize, height: statusLightSize)
                .opacity(breathe ? 1 : breathedOpacity)
                .animation(
                    seatLayerPickerAnimation(.crossfade, reduceMotion: reduceMotion),
                    value: breathe
                )
                .accessibilityHidden(true)
        } else {
            Image(systemName: "timer").accessibilityHidden(true)
        }
    }

    // tokens.json gap: the pill's height and its status light, both Dart-local
    // constants in `picker_header.dart`.
    private let tickSeconds = 0.5
    private let pillHeight = 28.0
    private let letters = 12.0
    private let wordsShare: CGFloat = 0.4
    private let statusLightSize = 7.0
    private let breathedOpacity = 0.35
}
#endif
