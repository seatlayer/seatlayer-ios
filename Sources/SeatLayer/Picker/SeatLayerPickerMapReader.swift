import Combine
import Foundation

// The page's own buttons over the map, for VoiceOver.
//
// The page puts one over every section, standing area and free seat when it is
// told that a screen reader is on. Until it says that they are there, and
// wherever it has none, the map is one named element.

let seatLayerScreenReaderCapability = "screen-reader-map-v1"
let seatLayerScreenReaderCommand = "picker.setScreenReader"

@MainActor
extension SeatLayerPickerController {
    /// Whether the page has buttons over the map for a screen reader; see
    /// `setScreenReaderEnabled(_:)`.
    public var supportsScreenReader: Bool {
        supports(
            capability: seatLayerScreenReaderCapability,
            command: seatLayerScreenReaderCommand
        )
    }

    /// Tells the page that VoiceOver is on, or off again.
    ///
    /// While it is on, every section, standing area and free seat of the map is
    /// a button inside the web view, with its row, its price and its notes in
    /// its name; pressing one is a tap on the map. Returns once they are there.
    /// `SeatLayerPickerMap` and `SeatLayerPickerMapView` call this themselves.
    /// A page without `supportsScreenReader` is sent nothing.
    public func setScreenReaderEnabled(_ enabled: Bool) async throws {
        guard supportsScreenReader else { return }
        if !enabled { mapButtonsUp = false }
        try await presentation(seatLayerScreenReaderCommand, ["on": .bool(enabled)])
        mapButtonsUp = enabled
    }

    /// Whether VoiceOver finds buttons in the map now. The list of seats always
    /// has them; 3D and the view from a seat have none.
    var mapIsReadable: Bool {
        (mapButtonsUp || snapshot?.map.isList == true)
            && snapshot?.map.isVenue3D != true
            && seatView?.hasContent != true
    }

    /// Whether the map is one named element. A canvas has nothing to go into.
    /// The view from a seat stays open: the button that closes it is in the
    /// page.
    func mapIsOneElement(voiceOver: Bool) -> Bool {
        voiceOver && !mapIsReadable && seatView?.hasContent != true
    }
}

/// Tells the page about VoiceOver: once the page is ready, and when VoiceOver
/// goes on or off.
@MainActor
final class SeatLayerPickerMapReader {
    private weak var controller: SeatLayerPickerController?
    private let isOn: @MainActor () -> Bool
    /// What the page was told last. A new page knows of no screen reader.
    private var said = false
    private var watching: Set<AnyCancellable> = []

    init(
        controller: SeatLayerPickerController,
        changes: AnyPublisher<Void, Never>,
        isOn: @escaping @MainActor () -> Bool
    ) {
        self.controller = controller
        self.isOn = isOn
        controller.$phase
            .map { phase -> Bool in
                if case .ready = phase { return true }
                return false
            }
            .removeDuplicates()
            .sink { [weak self] _ in self?.pageChanged() }
            .store(in: &watching)
        changes
            .sink { [weak self] in self?.follow() }
            .store(in: &watching)
    }

    private func pageChanged() {
        said = false
        if controller?.mapButtonsUp == true { controller?.mapButtonsUp = false }
        follow()
    }

    /// In a task of its own: a published value is read before it is stored.
    private func follow() {
        Task { @MainActor [weak self] in await self?.tell() }
    }

    private func tell() async {
        guard let controller = controller, controller.supportsScreenReader else { return }
        let on = isOn()
        guard on != said else { return }
        said = on
        // Refused, the map stays one named element: nothing a buyer or an app
        // has to act on.
        try? await controller.setScreenReaderEnabled(on)
    }
}

/// What VoiceOver says of a map it cannot go into.
struct SeatLayerPickerMapWords: Equatable {
    let name: String
    let hint: String

    init(strings: SeatLayerPickerStrings, event: SeatLayerPickerEventDetails?) {
        let venue = event?.venue ?? event?.name ?? ""
        name = strings.text(.venueMap, replacing: ["venue": venue])
            .trimmingCharacters(in: .whitespaces)
        hint = strings.text(.venueMapHint)
    }
}
