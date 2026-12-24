#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The seat card's own pieces: what the buyer reads before deciding.
///
/// Split out of the card itself so that file stays a legible top-to-bottom
/// description of the question it asks: the card's surface, the photo strip and
/// the pills that ride it, the inspection row, the lone ticket type's note and
/// the confidence teaser. The line that names the seat and the answers are in
/// `SeatLayerPickerSeatCardFace.swift`.

// MARK: - The card's own box

/// The card's own colour: the app's, where it styles the card, else the surface.
func seatLayerPickerCardGround(
    _ style: SeatLayerPickerPartStyle?,
    palette: SeatLayerPickerPalette
) -> Color {
    style?.background.flatMap { UIColor(slHex: $0) }.map(Color.init(uiColor:)) ?? palette.surface
}

/// The card's surface, its hairline, and the soft shadow under it.
struct SeatLayerPickerCardSurface<Content: View>: View {
    let palette: SeatLayerPickerPalette
    let style: SeatLayerPickerPartStyle?
    @ViewBuilder let content: () -> Content

    var body: some View {
        let radius = style?.cornerRadius ?? SeatLayerPickerRadiusTokens.confirmCard
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let ground = seatLayerPickerCardGround(style, palette: palette)
        content()
            .background(ground)
            .clipShape(shape)
            .overlay {
                shape.stroke(
                    (style?.border.flatMap { UIColor(slHex: $0) }.map(Color.init(uiColor:)))
                        ?? palette.divider,
                    lineWidth: max(1, style?.borderWidth ?? 0)
                )
            }
            // Deep and soft, and drawn in from the card's sides, so it reads
            // as depth under the card and never as a grey frame around it.
            // SwiftUI has no spread: a smaller shape casts it.
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(ground)
                    .padding(Self.shadowInset)
                    .shadow(
                        color: .black.opacity(0.5),
                        radius: 24,
                        y: SeatLayerPickerElevationTokens.confirmCard
                    )
            }
            .background {
                shape
                    .fill(ground)
                    .shadow(color: .black.opacity(0.1), radius: 3, y: 1)
            }
    }

    private static var shadowInset: CGFloat { 16 }
}

// MARK: - The seat's own photograph

/// The seat photograph, with both ways into it riding its bottom corners.
///
/// The photograph is authored: the runtime names it as an event-scoped API path
/// on the seat, and the bytes come back through `SeatLayerBuyerAssetLoader`
/// because a private event answers that path only for the buyer's own bearer.
/// Until they land the strip is a neutral gradient; if they never land the card
/// drops the strip entirely and the 3D way in moves into the decision row.
///
/// Full-bleed inside the card's own radius — a photograph inset from the card's
/// edge reads as an illustration in an article rather than as the view being
/// sold.
struct SeatLayerPickerPhotoStrip: View {
    @Environment(\.seatLayerBuyerAssetLoader) private var loader
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let reference: String
    let palette: SeatLayerPickerPalette
    let strings: SeatLayerPickerStrings
    let sightlineMetres: Double?
    let onMissed: () -> Void
    let onViewFromSeat: (() -> Void)?
    let onShow3D: (() -> Void)?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            SeatLayerPickerPhotoGround(palette: palette)
            if let image {
                // Drawn as an overlay on a view that takes the strip's own
                // size. `scaledToFill` on a bare Image makes the picture's own
                // aspect the stack's height, and the strip's clip then took
                // the difference off the pills — the sightline badge lost its
                // top and the two ways in lost their bottom the moment a
                // photograph actually arrived.
                Color.clear
                    .overlay {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    }
                    .clipped()
                    // The picture is what the pills open, and the pills say
                    // what they open: a second name would be read out twice.
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
            if let sightlineMetres {
                // Padded first, THEN expanded: padding a view that already
                // fills the strip pushes it 6 pt past both edges, and the
                // strip's own clip took that 6 pt off the pills.
                SeatLayerPickerSightlinePill(metres: sightlineMetres, strings: strings)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            HStack {
                SeatLayerPickerPhotoPill(
                    symbol: "eye",
                    label: strings.text(.viewFromHere),
                    spoken: strings.text(.viewFromHere),
                    action: onViewFromSeat
                )
                Spacer(minLength: 8)
                if let onShow3D {
                    SeatLayerPickerPhotoPill(
                        symbol: "cube",
                        label: strings.text(.venue3D),
                        // The pill says "3D"; a screen reader hears the
                        // sentence.
                        spoken: strings.text(.seeItIn3D),
                        action: onShow3D
                    )
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: SeatLayerPickerSizeTokens.confirmPhotoHeight)
        .clipped()
        .task(id: reference) { await fetch() }
        .animation(
            reduceMotion ? nil : seatLayerPickerAnimation(.crossfade, reduceMotion: false),
            value: image != nil
        )
    }

    /// Ask for this seat's photograph, once per reference.
    ///
    /// Started when the card opens rather than when it settles: the runtime
    /// resolves the seat after the card is already mounted, and a buyer looking
    /// at a card should not wait for an animation to end before the picture
    /// starts arriving.
    private func fetch() async {
        image = nil
        let bytes = await loader.load(reference)
        guard let bytes, let decoded = UIImage(data: bytes) else {
            // A miss is evicted so the next open of the same seat tries again:
            // the usual reason for one is a bearer that had just expired.
            loader.evict(reference)
            onMissed()
            return
        }
        image = decoded
    }
}

/// What a view's frame shows until its picture is there.
struct SeatLayerPickerPhotoGround: View {
    let palette: SeatLayerPickerPalette

    var body: some View {
        LinearGradient(
            colors: [
                seatLayerPickerBlend(palette.accent, 0.22, over: palette.surface),
                seatLayerPickerBlend(palette.text, 0.12, over: palette.surface),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// The photo scrim, dark in both themes because a photograph can be anything.
let seatLayerPickerPhotoPlate = Color(
    red: 0x0A / 255, green: 0x0E / 255, blue: 0x16 / 255
).opacity(0xB8 / 255.0)

/// Its ink. Measured at 7.5:1 over a pure-white photograph.
let seatLayerPickerPhotoPlateInk = Color.white

/// One pill on the photo strip.
struct SeatLayerPickerPhotoPill: View {
    let symbol: String
    let label: String
    let spoken: String
    let action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            SeatLayerPickerPhotoPillFace(symbol: symbol, label: label)
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// How a pill on a photograph looks.
///
/// It takes a dark plate and white ink in both themes: a photograph can be any
/// colour, and the one pairing that survives all of them is white on near-black.
struct SeatLayerPickerPhotoPillFace: View {
    let symbol: String
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
            Text(label)
                .seatLayerPickerFont(size: 11, weight: .heavy)
                .lineLimit(1)
        }
        .foregroundColor(seatLayerPickerPhotoPlateInk)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(minHeight: SeatLayerPickerSizeTokens.confirmPillHeight)
        .background(
            Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
        )
        .background(Capsule().fill(seatLayerPickerPhotoPlate))
    }
}

/// The distance to the stage, on the plate the photograph gives it.
struct SeatLayerPickerSightlinePill: View {
    let metres: Double
    let strings: SeatLayerPickerStrings

    var body: some View {
        Text(strings.text(.sightline, replacing: ["m": seatLayerPickerSightlineFigure(metres)]))
            .seatLayerPickerFont(
                size: SeatLayerPickerSizeTokens.confirmSightFont,
                weight: .bold
            )
            .foregroundColor(seatLayerPickerPhotoPlateInk)
            .lineLimit(1)
            .padding(.horizontal, SeatLayerPickerSizeTokens.confirmSightPadX)
            .padding(.vertical, SeatLayerPickerSizeTokens.confirmSightPadY)
            .background(Capsule().fill(seatLayerPickerPhotoPlate))
    }
}

// MARK: - The ways further in

/// The card's inspection row inside the 3D venue.
///
/// One line of compact chips, not a stack of full-width rows. The passport and
/// the view from the seat used to be two 44 pt bars above the two answers,
/// which put the card over the very section the buyer had just flown into.
///
/// The web's third chip, `Save to compare`, is absent: nothing in the snapshot
/// carries a compare set, and a control that cannot say anything true is worse
/// than an absent one.
struct SeatLayerPickerInspectionRow: View {
    let palette: SeatLayerPickerPalette
    let strings: SeatLayerPickerStrings
    let onPassport: (() -> Void)?
    let onViewFromSeat: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            if let onPassport {
                SeatLayerPickerInspectChip(
                    palette: palette,
                    // The accent dot is the passport's mark on the web chip;
                    // the word beside it is the whole label at this size.
                    dot: true,
                    label: strings.text(.passport),
                    spoken: strings.text(.passport),
                    action: onPassport
                )
            }
            if let onViewFromSeat {
                SeatLayerPickerInspectChip(
                    palette: palette,
                    dot: false,
                    // The seat is named twice directly above this chip, so the
                    // visible word is the short one.
                    label: strings.text(.viewFromHere),
                    spoken: strings.text(.viewFromThisSeat),
                    action: onViewFromSeat
                )
            }
        }
    }
}

/// One chip on the 3D card's inspection row.
struct SeatLayerPickerInspectChip: View {
    let palette: SeatLayerPickerPalette
    let dot: Bool
    let label: String
    let spoken: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if dot {
                    Circle().fill(palette.accent).frame(width: 7, height: 7)
                }
                Text(label)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.confirmInspectChipFontSize,
                        weight: .heavy
                    )
                    .lineLimit(1)
            }
            .foregroundColor(palette.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(
                maxWidth: .infinity,
                minHeight: SeatLayerPickerSizeTokens.confirmInspectChipHeight
            )
            // The accent, held back to a tint: these are ways further in, and
            // the answer is the only filled button on the card.
            .background(seatLayerPickerBlend(palette.accent, 0.12, over: palette.surface))
            .clipShape(RoundedRectangle(
                cornerRadius: SeatLayerPickerRadiusTokens.button,
                style: .continuous
            ))
            .overlay {
                RoundedRectangle(
                    cornerRadius: SeatLayerPickerRadiusTokens.button,
                    style: .continuous
                ).stroke(palette.divider, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
    }
}

/// What the runtime is willing to say about how this seat's view was made.
///
/// 3D only, as on the web: outside the scene there is no model on screen to be
/// honest about. It is the teaser, not the passport — the passport itself is
/// the runtime's own surface and the bridge exposes no command to open it — so
/// this is a BUTTON only where a host has taken the confidence callback and can
/// show something. With no callback it stays an information row: a control that
/// opens nothing is worse than a line of text.
struct SeatLayerPickerConfidenceTeaser: View {
    let disclosure: SeatConfidenceDisclosure
    let palette: SeatLayerPickerPalette
    let strings: SeatLayerPickerStrings
    let onOpen: (() -> Void)?

    var body: some View {
        let row = content
        Group {
            if let onOpen {
                Button(action: onOpen) { row }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isButton)
            } else {
                // Not focusable, not a button, and not announced as one: there
                // is nothing behind it to press.
                row.accessibilityElement(children: .combine)
            }
        }
        .padding(.top, SeatLayerPickerSizeTokens.confidenceTeaserTop)
    }

    private var content: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(disclosure.headline ?? "")
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.confidenceTeaserHeadFont,
                        weight: .bold
                    )
                    .foregroundColor(palette.text)
                    .lineLimit(1)
                let detail = disclosure.modeledTarget ?? disclosure.reality ?? ""
                if !detail.isEmpty {
                    Text(detail)
                        .seatLayerPickerFont(
                            size: SeatLayerPickerSizeTokens.confidenceTeaserDetailFont
                        )
                        .foregroundColor(palette.mutedText)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(strings.text(.passport))
                .seatLayerPickerFont(
                    size: SeatLayerPickerSizeTokens.confidenceTeaserBadgeFont,
                    weight: .bold
                )
                .foregroundColor(seatLayerPickerReadableAccent(palette))
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, SeatLayerPickerSizeTokens.confidenceTeaserPadX)
        .padding(.vertical, SeatLayerPickerSizeTokens.confidenceTeaserPadY)
        .frame(
            maxWidth: .infinity,
            minHeight: SeatLayerPickerSizeTokens.confidenceTeaserMinHeight
        )
        .background(seatLayerPickerBlend(palette.accent, 0.07, over: palette.surface))
        .clipShape(RoundedRectangle(
            cornerRadius: SeatLayerPickerSizeTokens.confidenceTeaserRadius,
            style: .continuous
        ))
        .overlay {
            // The divider is see-through, so the accent is laid over it rather
            // than mixed with it.
            let edge = RoundedRectangle(
                cornerRadius: SeatLayerPickerSizeTokens.confidenceTeaserRadius,
                style: .continuous
            )
            edge.stroke(palette.divider, lineWidth: 1)
            edge.stroke(palette.accent.opacity(0.35), lineWidth: 1)
        }
    }
}

/// The accent, walked toward the text until it can be read on the surface.
///
/// A host's brand accent is chosen to be pressed, not to be read at 11 pt, and
/// the same hex that carries white on a button can measure 2:1 as small bold
/// type. Rather than refuse the brand, the badge borrows the text's ink one
/// step at a time until it clears the bar.
func seatLayerPickerReadableAccent(_ palette: SeatLayerPickerPalette) -> Color {
    let surface = SeatLayerPickerInkColor(palette.surface)
    let accent = SeatLayerPickerInkColor(palette.accent)
    let text = SeatLayerPickerInkColor(palette.text)
    if SeatLayerPickerInk.contrastRatio(accent, surface) >= 4.5 { return palette.accent }
    for step in stride(from: 0.1, through: 1.0, by: 0.1) {
        let candidate = SeatLayerPickerInk.lerp(accent, text, step)
        if SeatLayerPickerInk.contrastRatio(candidate, surface) >= 4.5 {
            return candidate.color
        }
    }
    return palette.text
}

/// The one thing a single ticket type has to say for itself.
struct SeatLayerPickerTierNote: View {
    let note: String
    let palette: SeatLayerPickerPalette

    var body: some View {
        Text(note)
            .seatLayerPickerFont(size: 11)
            .lineSpacing(4)
            .foregroundColor(palette.mutedText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
