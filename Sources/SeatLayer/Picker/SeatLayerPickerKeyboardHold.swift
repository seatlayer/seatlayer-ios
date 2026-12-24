#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// How long the keyboard may take to leave after the form has gone.
private let seatLayerKeyboardLeavesNanoseconds: UInt64 = 700_000_000

/// Keeps the picker at its size while a form of its own is up, however much the
/// keyboard takes.
///
/// The map would fit itself to the strip over the keyboard and back again
/// behind the form, and the buyer would find another picture than the one they
/// left.
struct SeatLayerPickerKeyboardHold: ViewModifier {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @State private var holding = false

    func body(content: Content) -> some View {
        let held = controller.suiteFormOpen || holding
        content
            .environment(\.seatLayerPickerKeyboardHeld, held)
            .ignoresSafeArea(.keyboard, edges: held ? .bottom : [])
            .onChange(of: controller.suiteFormOpen) { open in
                if open { holding = true }
            }
            .task(id: controller.suiteFormOpen) {
                guard holding, !controller.suiteFormOpen else { return }
                try? await Task.sleep(nanoseconds: seatLayerKeyboardLeavesNanoseconds)
                if !Task.isCancelled { holding = false }
            }
    }
}

private struct SeatLayerPickerKeyboardHeldKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether the keyboard on the screen is none of the picker's: what it
    /// takes from the safe area is not to be laid out by.
    var seatLayerPickerKeyboardHeld: Bool {
        get { self[SeatLayerPickerKeyboardHeldKey.self] }
        set { self[SeatLayerPickerKeyboardHeldKey.self] = newValue }
    }
}
#endif
