#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// Draws nothing. Kept so an app that places it still builds.
@available(*, deprecated, message: "The picker draws no SeatLayer credit. Remove it.")
public struct SeatLayerPickerAttribution: View {
    public init() {}

    public var body: some View {
        EmptyView()
    }
}

#endif
