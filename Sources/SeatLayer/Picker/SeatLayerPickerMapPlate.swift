#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The plate every control that floats on the map stands on: white on a light
/// map, raised dark on a dark one, lifted by a soft shadow, with an edge that
/// is hardly there.
///
/// Its colours are its own. The panel's surface and divider are the colours of
/// a plate the map is drawn beside, and over a dark map they disappear into it.
/// Where the platform asks for more contrast the edge is drawn in the ink.
struct SeatLayerPickerMapPlate<PlateShape: InsettableShape>: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    let palette: SeatLayerPickerPalette
    let shape: PlateShape
    /// Whether what the control turns on is on.
    var active = false
    /// Whether the plate is lifted off the map. A control that cannot be
    /// pressed is not.
    var lifted = true

    func body(content: Content) -> some View {
        content
            .background {
                shape
                    .fill(palette.chrome)
                    .overlay { if active { shape.fill(palette.accent.opacity(0.13)) } }
                    .shadow(
                        color: lifted ? palette.chromeShadow : .clear,
                        // A blur is twice the radius of the shadow it draws.
                        radius: SeatLayerPickerSizeTokens.mapControlShadowBlur / 2,
                        y: SeatLayerPickerSizeTokens.mapControlShadowDrop
                    )
                    .shadow(
                        color: lifted ? palette.chromeShadow.opacity(0.5) : .clear,
                        radius: 1,
                        y: 1
                    )
            }
            .overlay { shape.strokeBorder(edge, lineWidth: 1) }
    }

    private var edge: Color {
        if active { return palette.accent.opacity(contrast == .increased ? 1 : 0.52) }
        return contrast == .increased ? palette.text : palette.chromeLine
    }
}

extension View {
    /// Stands this control on the map's plate, drawn as `shape`.
    func seatLayerPickerMapPlate<PlateShape: InsettableShape>(
        _ palette: SeatLayerPickerPalette,
        shape: PlateShape,
        active: Bool = false,
        lifted: Bool = true
    ) -> some View {
        modifier(SeatLayerPickerMapPlate(
            palette: palette,
            shape: shape,
            active: active,
            lifted: lifted
        ))
    }
}

/// A round control on the map's plate, over a full touch target.
struct SeatLayerPickerMapDisc: View {
    let symbol: String
    let palette: SeatLayerPickerPalette
    var size: Double = SeatLayerPickerSizeTokens.mapControlSize
    var active = false
    /// A disc that cannot be pressed fades as a whole and keeps its place, so
    /// it reads as an answer: there is nothing further that way.
    var disabled = false

    var body: some View {
        Image(systemName: symbol)
            // The token is the box a glyph is drawn in; a symbol fills its
            // size. The disc does not grow with the text, so nor does this.
            .font(.system(
                size: SeatLayerPickerSizeTokens.mapControlIconSize * 0.85,
                weight: .semibold
            ))
            .foregroundColor(active ? activeInk : palette.text)
            .frame(width: size, height: size)
            .seatLayerPickerMapPlate(
                palette,
                shape: Circle(),
                active: active,
                lifted: !disabled
            )
            .opacity(disabled ? SeatLayerPickerOpacityTokens.mapControlDisabled : 1)
            .frame(
                width: SeatLayerPickerSizeTokens.minimumHitTarget,
                height: SeatLayerPickerSizeTokens.minimumHitTarget
            )
            .contentShape(Rectangle())
    }

    /// The accent as it is seen on a plate that is tinted with it.
    private var activeInk: Color {
        palette.accentInk(
            on: seatLayerPickerBlend(palette.accent, 0.13, over: palette.chrome),
            floor: 3
        )
    }
}
#endif
