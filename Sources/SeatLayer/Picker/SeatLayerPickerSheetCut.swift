#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// Where a wash over the map ends: at the top of the picker's own cart sheet,
/// following its rounded corners.
///
/// The sheet is quieter while a question stands over the map, but it keeps its
/// own ground: washed, it would part from the strip of the same colour that
/// stands under it at the foot of the screen.
struct SeatLayerPickerAboveSheet: Shape {
    /// The sheet's top edge, from the top of the wash. Nil covers everything.
    let sheetTop: Double?

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        guard let sheetTop, sheetTop < Double(rect.height) else { return path }
        let top = max(0, CGFloat(sheetTop))
        path.addPath(
            UnevenRoundedRectangleCompat(
                topLeading: SeatLayerPickerRadiusTokens.sheet,
                topTrailing: SeatLayerPickerRadiusTokens.sheet
            )
            .path(in: CGRect(
                x: rect.minX,
                y: rect.minY + top,
                width: rect.width,
                height: rect.height - top
            ))
        )
        return path
    }
}

extension View {
    /// Leaves out what `sheetTop` and everything under it covers.
    func seatLayerPickerEndsAtSheet(top sheetTop: Double?) -> some View {
        mask {
            SeatLayerPickerAboveSheet(sheetTop: sheetTop)
                .fill(Color.black, style: FillStyle(eoFill: true))
        }
    }
}

/// A flat wash over the map, down to the picker's own cart sheet. The sheet
/// under it is covered all the same: nothing on it can be pressed.
struct SeatLayerPickerMapWash: View {
    let color: Color
    /// How much of the foot the sheet takes; 0 where none is drawn.
    let sheetHeight: Double

    var body: some View {
        GeometryReader { area in
            color.seatLayerPickerEndsAtSheet(
                top: sheetHeight > 0 ? Double(area.size.height) - sheetHeight : nil
            )
        }
        .contentShape(Rectangle())
        .accessibilityHidden(true)
    }
}

private struct SeatLayerPickerSheetHeightEnvironmentKey: EnvironmentKey {
    static let defaultValue: Double = 0
}

extension EnvironmentValues {
    /// How tall the picker's own cart sheet stands at the foot of the map, for
    /// the veil over the map to end at. Only the ready-made layout sets it: an
    /// app's own layout, or its own cart sheet, keeps the whole veil.
    var seatLayerPickerOwnSheetHeight: Double {
        get { self[SeatLayerPickerSheetHeightEnvironmentKey.self] }
        set { self[SeatLayerPickerSheetHeightEnvironmentKey.self] = newValue }
    }
}
#endif
