import Foundation

/// The levels and areas of the 3D scene while the buyer looks at the venue.
///
/// Nil on the map, with a seat as the target, and with a page that does not
/// name them. While they are there, the map's own column of buttons stands over
/// the scene and the level button lists them.
func seatLayerPickerScenePlaces(
    _ map: SeatLayerPickerMapState?
) -> SeatLayerPickerVenuePlaces? {
    guard let map, map.isVenue3D, map.view3DTargetSeatId == nil else { return nil }
    return map.view3DPlaces
}

/// Whether the filters work in what the buyer looks at: the map, the list of
/// seats, or a scene that names its places.
func seatLayerPickerMapButtonsWork(_ map: SeatLayerPickerMapState?) -> Bool {
    map?.buyerView == "map" || map?.isList == true || seatLayerPickerScenePlaces(map) != nil
}

/// What the level button lists in the 3D scene, and where the buyer is in it.
struct SeatLayerPickerSceneChoice: Equatable, Sendable {
    let floors: [SeatLayerPickerFloorInfo]
    /// Without the sections of a level that is not on show.
    let areas: [SeatLayerPickerVenueArea]
    /// The level shown alone. Nil while all of them are.
    let floor: SeatLayerPickerFloorInfo?
    /// The area last gone to.
    let area: SeatLayerPickerVenueArea?
    /// The name of all there is to choose.
    let word: SeatLayerPickerStringKey

    /// Nil where there is nothing to choose.
    init?(_ places: SeatLayerPickerVenuePlaces?) {
        guard let places, !(places.floors.isEmpty && places.areas.isEmpty) else { return nil }
        let shown = places.floors.first { $0.id == places.floorId }
        floors = places.floors
        floor = shown
        area = places.areas.first { $0.id == places.areaId }
        areas = places.areas.filter { area in
            guard let level = area.floorId, let shown else { return true }
            return level == shown.id
        }
        word = places.areas.isEmpty
            ? .levels
            : places.floors.isEmpty ? .areas : .levelsAndAreas
    }
}
