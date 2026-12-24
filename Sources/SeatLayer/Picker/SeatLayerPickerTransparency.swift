import Foundation

/// Pure accessibility policy for chrome layered above renderer-owned pixels.
public enum SeatLayerPickerTransparency {
    public static func surfaceOpacity(
        requested: Double,
        reduceTransparency: Bool
    ) -> Double {
        reduceTransparency ? 1 : min(1, max(0, requested))
    }

    public static func scrimOpacity(
        requested: Double,
        reduceTransparency: Bool
    ) -> Double {
        let clamped = min(1, max(0, requested))
        return reduceTransparency ? max(0.72, clamped) : clamped
    }
}
