import Foundation

/// One line of the list of levels.
struct SeatLayerPickerLevel: Equatable, Identifiable {
    /// The floor's own id, or `seatLayerAllFloors`.
    let id: String
    let name: String
}

/// The levels a buyer can choose from, in the order the list shows them.
///
/// Every level at once comes first, where the page can draw them stacked and
/// says which way it draws them now. The floors keep the page's own order. A
/// venue with one floor, or none, has nothing to choose.
func seatLayerPickerLevels(
    _ map: SeatLayerPickerMapState?,
    supportsFloorStack: Bool,
    allLevels: String
) -> [SeatLayerPickerLevel] {
    guard let map, map.buyerView == "map", map.floors.count > 1 else { return [] }
    let all = supportsFloorStack && map.floorMode != nil
        ? [SeatLayerPickerLevel(id: seatLayerAllFloors, name: allLevels)]
        : []
    return all + map.floors.map { SeatLayerPickerLevel(id: $0.id, name: $0.name) }
}

/// The level the map shows now.
func seatLayerPickerChosenLevel(_ map: SeatLayerPickerMapState?) -> String? {
    map?.showsAllFloors == true ? seatLayerAllFloors : map?.activeFloorId
}

/// What the level button is called: the level the map shows, or the word for a
/// level where the page names none.
func seatLayerPickerLevelName(
    _ map: SeatLayerPickerMapState?,
    allLevels: String,
    levelWord: String
) -> String {
    if map?.showsAllFloors == true { return allLevels }
    return map?.floors.first { $0.id == map?.activeFloorId }?.name ?? levelWord
}

/// How tall the list of levels is: as tall as its rows, each at least a full
/// touch target, or the room the map has over the button, where it scrolls.
///
/// - Parameter rows: the rows' height together. A name on two lines makes its
///   row taller. Nil before they have been laid out.
func seatLayerPickerLevelListHeight(
    levels: Int,
    rows: Double? = nil,
    room: Double
) -> (height: Double, scrolls: Bool) {
    let row = SeatLayerPickerSizeTokens.minimumHitTarget
    let whole = max(rows ?? 0, Double(levels) * row) + seatLayerPickerLevelListPadding * 2
    let height = min(whole, max(row + seatLayerPickerLevelListPadding * 2, room))
    return (height, height < whole)
}

/// The air over the first level of the list and under the last.
let seatLayerPickerLevelListPadding: Double = 8

/// Which way a venue's levels are offered, and where.
///
/// A phone has a small button in the corner of its map, and a tablet the strip
/// in its side panel. The strip stands on a phone's map only where the host
/// asks for it. Neither is drawn in the 3D scene or over a seat's own view.
struct SeatLayerPickerLevelPlacement: Equatable, Sendable {
    let stripOnMap: Bool
    let stripInPanel: Bool
    let button: Bool

    /// - Parameters:
    ///   - offered: whether the venue has levels to choose from, on the map.
    ///   - supportsFloorStack: whether the page can take the strip's choices.
    ///   - hostStrip: whether the host draws its own strip.
    ///   - hostButton: whether the host draws its own button.
    init(
        chrome: SeatLayerPickerChromeOptions,
        wide: Bool,
        offered: Bool,
        supportsFloorStack: Bool,
        hostStrip: Bool = false,
        hostButton: Bool = false
    ) {
        let own = supportsFloorStack && chrome.showsFloorStrip(wide: wide)
        let strip = offered && (own || (hostStrip && chrome.floorStrip))
        stripOnMap = strip && !wide
        stripInPanel = strip && wide
        button = offered && chrome.floorSelector && (!strip || hostStrip || hostButton)
    }
}
