#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// Scrollable section list for wide or host-owned layouts.
public struct SeatLayerPickerSectionNavigator: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style

    public init() {}

    public var body: some View {
        if controller.snapshot?.map.buyerView == "map" {
            ScrollView {
                LazyVStack(spacing: 4) {
                    Button(style.strings.text(.overview)) {
                        runPickerAction(controller) { _ = try await controller.overview() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    ForEach(controller.snapshot?.sections ?? [], id: \.id) { section in
                        Button {
                            runPickerAction(controller) { _ = try await controller.focusSection(section.id) }
                        } label: {
                            HStack {
                                Text(section.displayLabel ?? section.label).lineLimit(1)
                                Spacer()
                                if let count = section.seatsLeft {
                                    Text(style.strings.seatsLeft(count)).font(.caption)
                                }
                            }
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(
                            controller.snapshot?.map.focusedSectionId == section.id ? .isSelected : []
                        )
                    }
                }
            }
        }
    }
}
#endif
