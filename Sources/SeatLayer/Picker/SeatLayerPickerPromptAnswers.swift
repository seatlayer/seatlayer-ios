#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

private struct SeatLayerPickerPromptAnswersWidthKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// The two answers under a question about a standing area or a table.
///
/// They share a row. Where a word of either does not fit its half, as at a
/// large text size, they stand one over the other, the primary answer first.
struct SeatLayerPickerPromptAnswers: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight

    let dismissTitle: String
    let confirmTitle: String
    let confirmEnabled: Bool
    /// Whether the primary answer turns a spinner beside its words.
    let waiting: Bool
    let palette: SeatLayerPickerPalette
    let dismiss: () -> Void
    let confirm: () -> Void
    /// How tall each answer is at least.
    var minHeight: Double = SeatLayerPickerSizeTokens.minimumHitTarget

    @State private var width: Double?

    var body: some View {
        Group {
            if stacked {
                VStack(spacing: gap) {
                    confirmButton
                    dismissButton
                }
            } else {
                HStack(spacing: gap) {
                    dismissButton
                    confirmButton
                }
            }
        }
        // The two are of one height where only one takes a second line.
        .fixedSize(horizontal: false, vertical: true)
        .seatLayerPickerFont(size: textSize, weight: .heavy)
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { row in
                Color.clear.preference(
                    key: SeatLayerPickerPromptAnswersWidthKey.self,
                    value: Double(row.size.width)
                )
            }
        }
        .onPreferenceChange(SeatLayerPickerPromptAnswersWidthKey.self) { measured in
            guard measured > 0, abs((width ?? -1) - measured) >= 0.5 else { return }
            width = measured
        }
        // The pair owns the bottom edge, so it absorbs the safe inset.
        .padding(.bottom, 4)
    }

    private var dismissButton: some View {
        Button(action: dismiss) {
            words(dismissTitle)
                .foregroundColor(palette.text)
                .background(palette.background)
                .clipShape(shape)
        }
        .buttonStyle(.plain)
    }

    private var confirmButton: some View {
        Button(action: confirm) {
            HStack(spacing: 7) {
                if waiting { ProgressView().tint(palette.onAccent) }
                label(confirmTitle)
            }
            .modifier(SeatLayerPickerPromptAnswerBox(padding: padding, minHeight: minHeight))
            .foregroundColor(palette.onAccent)
            .background(palette.accent)
            .clipShape(shape)
            .opacity(confirmEnabled || waiting ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!confirmEnabled)
    }

    private func words(_ title: String) -> some View {
        label(title).modifier(SeatLayerPickerPromptAnswerBox(padding: padding, minHeight: minHeight))
    }

    private func label(_ title: String) -> some View {
        Text(title)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var stacked: Bool {
        guard let width else { return false }
        let category = UIContentSizeCategory(dynamicTypeSize)
        return seatLayerPickerAnswersStack(
            [dismissTitle, confirmTitle],
            width: width,
            gap: gap,
            padding: padding,
            measure: {
                SeatLayerPickerCartBarRuler.width(
                    $0,
                    size: textSize,
                    weight: legibilityWeight == .bold ? .black : .heavy,
                    category: category
                )
            }
        )
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.button)
    }

    private let textSize: Double = 14
    private let gap: Double = 10
    private let padding: Double = 10
}

/// One answer's box: as wide as its place, and as tall as its neighbour.
private struct SeatLayerPickerPromptAnswerBox: ViewModifier {
    let padding: Double
    let minHeight: Double

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, padding)
            .padding(.vertical, 6)
            .frame(
                maxWidth: .infinity,
                minHeight: minHeight,
                maxHeight: .infinity
            )
            .contentShape(Rectangle())
    }
}
#endif
