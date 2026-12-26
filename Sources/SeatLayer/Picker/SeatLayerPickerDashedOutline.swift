import Foundation

/// A dash and the gap after it, along a line of `length`. Whole dashes go along
/// it, so that round a box the last one and the first one do not meet in the
/// middle of a dash.
func seatLayerPickerDashes(along length: Double) -> [Double] {
    let dash = 3.0
    let gap = 2.0
    let step = max(length, 1) / max(1, (length / (dash + gap)).rounded())
    return [step * dash / (dash + gap), step * gap / (dash + gap)]
}

#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The dashed hairline round a ticket that nobody keeps for the buyer yet.
struct SeatLayerPickerDashedOutline: View {
    let radius: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let width = Double(geometry.size.width) - 1
            let height = Double(geometry.size.height) - 1
            let corner = min(radius, min(width, height) / 2)
            RoundedRectangle(cornerRadius: radius)
                .strokeBorder(color, style: StrokeStyle(
                    lineWidth: 1,
                    dash: seatLayerPickerDashes(
                        along: 2 * (width + height) - (8 - 2 * .pi) * corner
                    ).map { CGFloat($0) }
                ))
        }
        .allowsHitTesting(false)
    }
}

/// A dashed hairline from side to side.
struct SeatLayerPickerDashedLine: View {
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            Path { path in
                path.move(to: CGPoint(x: 0, y: geometry.size.height / 2))
                path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height / 2))
            }
            .stroke(color, style: StrokeStyle(
                lineWidth: geometry.size.height,
                dash: seatLayerPickerDashes(along: Double(geometry.size.width)).map { CGFloat($0) }
            ))
        }
    }
}
#endif
