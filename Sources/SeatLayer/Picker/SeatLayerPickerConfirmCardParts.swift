#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The seat card's own pieces: its box, its two quiet buttons, the boxes its
/// notes stand in, and what stands on a picture. The lines that name the seat
/// are in `SeatLayerPickerSeatCardFace.swift`, the answers in
/// `SeatLayerPickerConfirmCardActions.swift`.

// MARK: - The card's own box

/// The card's own colour: the app's, where it styles the card, else the surface.
func seatLayerPickerCardGround(
    _ style: SeatLayerPickerPartStyle?,
    palette: SeatLayerPickerPalette
) -> Color {
    style?.background.flatMap { UIColor(slHex: $0) }.map(Color.init(uiColor:)) ?? palette.surface
}

/// The card's outline: round at every corner, or for the sheet at the foot of
/// the screen only at the top.
struct SeatLayerPickerCardShape: InsettableShape {
    let radius: CGFloat
    let docked: Bool
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: inset, dy: inset)
        let corner = max(0, radius - inset)
        guard docked else {
            return RoundedRectangle(cornerRadius: corner, style: .continuous).path(in: box)
        }
        return Path(
            UIBezierPath(
                roundedRect: box,
                byRoundingCorners: [.topLeft, .topRight],
                cornerRadii: CGSize(width: corner, height: corner)
            ).cgPath
        )
    }

    func inset(by amount: CGFloat) -> SeatLayerPickerCardShape {
        var shape = self
        shape.inset += amount
        return shape
    }
}

/// The card's surface, its hairline, and the soft shadow under it.
struct SeatLayerPickerCardSurface<Content: View>: View {
    let palette: SeatLayerPickerPalette
    let style: SeatLayerPickerPartStyle?
    /// Whether the card is the sheet at the foot of the screen, which has a line
    /// along its top edge alone.
    var docked = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        let radius = style?.cornerRadius ?? (docked
            ? SeatLayerPickerRadiusTokens.confirmSheet
            : SeatLayerPickerRadiusTokens.confirmCard)
        let shape = SeatLayerPickerCardShape(radius: radius, docked: docked)
        let ground = seatLayerPickerCardGround(style, palette: palette)
        let line = max(1, style?.borderWidth ?? 0)
        content()
            .background(ground)
            .clipShape(shape)
            .overlay {
                shape
                    .strokeBorder(
                        (style?.border.flatMap { UIColor(slHex: $0) }.map(Color.init(uiColor:)))
                            ?? palette.divider,
                        lineWidth: line
                    )
                    // The sheet's line runs along its top edge and ends where
                    // the corners do: the sides stand on the screen's own.
                    .mask(alignment: .top) {
                        if docked {
                            Rectangle().frame(height: radius)
                        } else {
                            Rectangle()
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            // Deep and soft, and drawn in from the card's sides, so it reads
            // as depth under the card and never as a grey frame around it.
            // SwiftUI has no spread: a smaller shape casts it.
            .background {
                shape
                    .fill(ground)
                    .padding(Self.shadowInset)
                    .shadow(
                        color: .black.opacity(0.5),
                        radius: 24,
                        y: SeatLayerPickerElevationTokens.confirmCard
                    )
            }
    }

    private static var shadowInset: CGFloat { 16 }
}

/// Dims a button of the card while it is pressed. A button that waits keeps the
/// ink it is given: the plain style would grey it out a second time.
struct SeatLayerPickerCardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// A system symbol in a square of `box` points.
///
/// The size of a symbol is that of the letters beside it, and each fills it
/// differently: a cross is smaller than an eye.
struct SeatLayerPickerCardGlyph: View {
    let symbol: String
    let box: Double

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: box * scale, weight: .semibold))
            .frame(width: box, height: box)
            .accessibilityHidden(true)
    }

    private var scale: Double {
        switch symbol {
        case "xmark": return 0.74
        case "eye": return 0.8
        case "plus", "minus": return 0.72
        default: return 0.94
        }
    }
}

// MARK: - On a picture

/// The plate under a button on a picture, dark in both themes: a photograph can
/// be any colour, and white on near black is read on all of them.
let seatLayerPickerPicturePlate = Color(
    red: 0x0F / 255, green: 0x11 / 255, blue: 0x17 / 255
).opacity(SeatLayerPickerOpacityTokens.confirmPlate)

/// What stands on `seatLayerPickerPicturePlate`.
let seatLayerPickerPlateInk = Color.white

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
            .foregroundColor(seatLayerPickerPlateInk)
            .lineLimit(1)
            .padding(.horizontal, SeatLayerPickerSizeTokens.confirmSightPadX)
            .padding(.vertical, SeatLayerPickerSizeTokens.confirmSightPadY)
            .background(Capsule().fill(seatLayerPickerPicturePlate))
    }
}

// MARK: - The quiet buttons

/// The way out of the card: a round button in its top corner.
///
/// On a picture it carries a dark plate. Without one it is quiet, and a little
/// smaller to the eye than to the finger.
struct SeatLayerPickerCardClose: View {
    /// What a screen reader calls it.
    let name: String
    /// Whether it stands on the view.
    let onPicture: Bool
    let palette: SeatLayerPickerPalette
    /// The app's own secondary button, laid over the quiet one.
    let style: SeatLayerPickerPartStyle?
    /// Closes the card; nil while the picker is busy.
    let action: (() -> Void)?

    /// How much smaller the quiet circle is than its reach, on each side.
    private let air: CGFloat = 4

    var body: some View {
        let ink = onPicture ? seatLayerPickerPlateInk : palette.text
        Button { action?() } label: {
            SeatLayerPickerCardGlyph(
                symbol: "xmark",
                box: SeatLayerPickerSizeTokens.confirmCloseIconSize
            )
            .foregroundColor(action == nil ? ink.opacity(0.5) : ink)
            .frame(
                width: SeatLayerPickerSizeTokens.confirmCloseSize,
                height: SeatLayerPickerSizeTokens.confirmCloseSize
            )
            .background { Circle().fill(ground).padding(onPicture ? 0 : air) }
            .contentShape(Rectangle())
        }
        .buttonStyle(SeatLayerPickerCardPressStyle())
        .disabled(action == nil)
        .accessibilityLabel(name)
        .accessibilityIdentifier("seatlayer-confirmation-close")
    }

    private var ground: Color {
        if onPicture { return seatLayerPickerPicturePlate }
        return style?.background.flatMap { UIColor(slHex: $0) }.map(Color.init(uiColor:))
            ?? palette.quietGround
    }
}

/// What else there is to press on a card: a way to look at the seat before
/// answering, or another answer.
struct SeatLayerPickerCardLook {
    /// The drawing before the words; nil for words alone.
    let symbol: String?
    let label: String
    /// What a screen reader hears, where that is more than `label`.
    let name: String
    var identifier = "seatlayer-confirmation-look"
    /// Nil while the picker is busy.
    let action: (() -> Void)?
}

/// The button for a `SeatLayerPickerCardLook`: a pill on the view, or a quiet
/// button beside the card's answer.
struct SeatLayerPickerCardLookButton: View {
    let look: SeatLayerPickerCardLook
    /// Whether it stands on the view.
    let onPicture: Bool
    let palette: SeatLayerPickerPalette
    /// The app's own pill, or its secondary button beside the answer.
    var style: SeatLayerPickerPartStyle?

    var body: some View {
        let resting = onPicture ? seatLayerPickerPlateInk : palette.text
        Button { look.action?() } label: {
            HStack(spacing: SeatLayerPickerSizeTokens.confirmLookGap) {
                if let symbol = look.symbol {
                    SeatLayerPickerCardGlyph(
                        symbol: symbol,
                        box: SeatLayerPickerSizeTokens.confirmLookIconSize
                    )
                }
                // In very large text a long word for it takes a second line.
                Text(look.label)
                    .seatLayerPickerCardText(onPicture ? .look : .quiet)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundColor(look.action == nil ? resting.opacity(0.5) : resting)
            .padding(.horizontal, onPicture
                ? SeatLayerPickerSizeTokens.confirmLookPadX
                : SeatLayerPickerSizeTokens.confirmBodyPadX)
            .frame(
                maxWidth: onPicture ? nil : .infinity,
                minHeight: onPicture
                    ? SeatLayerPickerSizeTokens.confirmPillHeight
                    : SeatLayerPickerSizeTokens.confirmActionHeight
            )
            .background(ground)
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(SeatLayerPickerCardPressStyle())
        .disabled(look.action == nil)
        .accessibilityLabel(look.name)
        .accessibilityIdentifier(look.identifier)
    }

    private var ground: Color {
        if let styled = style?.background.flatMap({ UIColor(slHex: $0) }) {
            return Color(uiColor: styled)
        }
        return onPicture ? seatLayerPickerPicturePlate : palette.quietGround
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: style?.cornerRadius ?? (onPicture
                ? SeatLayerPickerRadiusTokens.pill
                : SeatLayerPickerRadiusTokens.confirmPrimary),
            style: .continuous
        )
    }

    /// How wide it is beside the card's answer, with its words on one line.
    static func widthBeside(
        _ look: SeatLayerPickerCardLook,
        dynamicTypeSize: DynamicTypeSize,
        boldText: Bool
    ) -> Double {
        2 * SeatLayerPickerSizeTokens.confirmBodyPadX
            + (look.symbol == nil
                ? 0
                : SeatLayerPickerSizeTokens.confirmLookIconSize
                    + SeatLayerPickerSizeTokens.confirmLookGap)
            + SeatLayerPickerCardType.quiet.width(
                of: look.label,
                dynamicTypeSize: dynamicTypeSize,
                boldText: boldText
            )
    }
}

// MARK: - Boxes

/// A quiet box on the card: a line in the text's own weight, and a softer one
/// under it.
struct SeatLayerPickerCardBox<Icon: View>: View {
    /// The line read at a glance.
    let title: String
    /// What there is to add.
    let detail: String?
    let palette: SeatLayerPickerPalette
    /// The word at the end, which says that a press opens more.
    var trailing: String?
    /// Opens what `trailing` names.
    var action: (() -> Void)?
    /// The drawing before the words.
    @ViewBuilder var icon: () -> Icon

    var body: some View {
        if let action {
            Button(action: action) { words.contentShape(shape) }
                .buttonStyle(SeatLayerPickerCardPressStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { action() }
        } else {
            words
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private var words: some View {
        HStack(alignment: .firstTextBaseline, spacing: SeatLayerPickerSizeTokens.confirmNoteGap) {
            icon()
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .seatLayerPickerCardText(.noteTitle)
                    .foregroundColor(palette.text)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .seatLayerPickerCardText(.noteDetail)
                        .foregroundColor(palette.inkOnQuiet(palette.mutedText))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing {
                Text(trailing)
                    .seatLayerPickerCardText(.noteTitle)
                    .foregroundColor(palette.inkOnQuiet(palette.accent))
                    .fixedSize()
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, SeatLayerPickerSizeTokens.confirmNotePadX)
        .padding(.vertical, SeatLayerPickerSizeTokens.confirmNotePadY)
        .frame(minHeight: action == nil ? nil : SeatLayerPickerSizeTokens.minimumHitTarget)
        .background(palette.quietGround)
        .clipShape(shape)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: SeatLayerPickerRadiusTokens.confirmNote,
            style: .continuous
        )
    }

    private var spoken: String {
        [title, detail ?? "", trailing ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

extension SeatLayerPickerCardBox where Icon == EmptyView {
    /// A box of words alone.
    init(
        words title: String,
        detail: String?,
        palette: SeatLayerPickerPalette,
        trailing: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.init(
            title: title,
            detail: detail,
            palette: palette,
            trailing: trailing,
            action: action,
            icon: { EmptyView() }
        )
    }
}

/// The accent, walked toward the text until it can be read on the surface.
///
/// A host's brand accent is chosen to be pressed, not to be read at 11 pt, and
/// the same hex that carries white on a button can measure 2:1 as small bold
/// type. Rather than refuse the brand, small words borrow the text's ink one
/// step at a time until they clear the bar.
func seatLayerPickerReadableAccent(_ palette: SeatLayerPickerPalette) -> Color {
    SeatLayerPickerInk.readable(
        SeatLayerPickerInkColor(palette.accent),
        on: [SeatLayerPickerInkColor(palette.surface)],
        toward: SeatLayerPickerInkColor(palette.text)
    ).color
}
#endif
