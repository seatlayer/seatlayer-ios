import Foundation

/// What the Map | 3D | List control offers beside the map.
struct SeatLayerPickerBuyerViews: Equatable, Sendable {
    /// The venue in 3D, where the event has it and the page can draw it.
    let venue3D: Bool
    /// The seats as a list, where the page has one and the app lets it be offered.
    /// One that is up always counts, so the buyer can leave a list the app has opened.
    let list: Bool

    /// Whether there is a control at all.
    var any: Bool { venue3D || list }

    init(
        snapshot: SeatLayerPickerSnapshot?,
        options: SeatLayerPickerOptions,
        supportsVenue3D: Bool,
        supportsSeatList: Bool
    ) {
        guard let snapshot, options.chrome.map3D,
              ["map", "venue3d", "list"].contains(snapshot.map.buyerView) else {
            venue3D = false
            list = false
            return
        }
        venue3D = options.enable3D
            && supportsVenue3D
            && snapshot.capabilities.contains("venue3d")
        list = supportsSeatList
            && (options.enableList || snapshot.map.buyerView == "list")
    }
}
