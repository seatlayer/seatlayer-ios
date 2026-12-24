import Foundation

/// One line of the list of levels.
struct SeatLayerPickerLevel: Equatable, Identifiable {
    /// The floor's own id, or `seatLayerAllFloors`. For an area of the 3D
    /// scene, the area's.
    let id: String
    let name: String
    /// What stands at the end of its line: "From €140".
    var note: String?

    init(id: String, name: String, note: String? = nil) {
        self.id = id
        self.name = name
        self.note = note
    }

    /// The line as a screen reader says it.
    var spoken: String { note.map { "\(name), \($0)" } ?? name }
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

/// One group of the list: the levels, or the areas of the 3D scene.
struct SeatLayerPickerLevelGroup: Equatable, Identifiable {
    enum Kind: Equatable, Sendable { case floors, areas }

    let id: Kind
    /// Stands over the group where the list has more than one.
    let title: String
    let levels: [SeatLayerPickerLevel]
    /// The one the buyer is at.
    let chosen: String?
}

/// What the level button says, and what its list holds.
struct SeatLayerPickerLevelMenu: Equatable {
    /// What there is to choose, for a screen reader.
    let word: String
    /// Where the buyer is. Nil in the 3D scene while they look at all of it.
    let place: String?
    let groups: [SeatLayerPickerLevelGroup]
    /// Whether the line the buyer is at sends its choice again. In the 3D scene
    /// they may have turned the venue since, and the press brings it back.
    let repeats: Bool

    /// The word on the button.
    var name: String { place ?? word }
    /// The button as a screen reader says it.
    var spoken: String { place.map { "\(word), \($0)" } ?? word }
    var titled: Bool { groups.count > 1 }

    /// Whether a press on `level` asks the page for anything.
    func sends(_ level: SeatLayerPickerLevel, in group: SeatLayerPickerLevelGroup) -> Bool {
        repeats || level.id != group.chosen
    }
}

/// The levels of the map, or the levels and areas of the 3D scene. Nil where
/// there is nothing to choose.
func seatLayerPickerLevelMenu(
    _ map: SeatLayerPickerMapState?,
    supportsFloorStack: Bool,
    strings: SeatLayerPickerStrings
) -> SeatLayerPickerLevelMenu? {
    let allLevels = strings.text(.allFloors)
    if let scene = SeatLayerPickerSceneChoice(seatLayerPickerScenePlaces(map)) {
        let floors = scene.floors.isEmpty
            ? []
            : [SeatLayerPickerLevel(id: seatLayerAllFloors, name: allLevels)]
                + scene.floors.map { SeatLayerPickerLevel(id: $0.id, name: $0.name) }
        return SeatLayerPickerLevelMenu(
            word: strings.text(scene.word),
            place: scene.area?.label ?? scene.floor?.name,
            groups: [
                SeatLayerPickerLevelGroup(
                    id: .floors,
                    title: strings.text(.levels),
                    levels: floors,
                    chosen: scene.floor?.id ?? seatLayerAllFloors
                ),
                SeatLayerPickerLevelGroup(
                    id: .areas,
                    title: strings.text(.areas),
                    levels: scene.areas.map {
                        SeatLayerPickerLevel(id: $0.id, name: $0.label, note: $0.note)
                    },
                    chosen: scene.area?.id
                ),
            ].filter { !$0.levels.isEmpty },
            repeats: true
        )
    }
    let levels = seatLayerPickerLevels(
        map,
        supportsFloorStack: supportsFloorStack,
        allLevels: allLevels
    )
    guard !levels.isEmpty else { return nil }
    let word = strings.text(.floorWord)
    return SeatLayerPickerLevelMenu(
        word: word,
        place: seatLayerPickerLevelName(map, allLevels: allLevels, levelWord: word),
        groups: [
            SeatLayerPickerLevelGroup(
                id: .floors,
                title: word,
                levels: levels,
                chosen: seatLayerPickerChosenLevel(map)
            ),
        ],
        repeats: false
    )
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
/// asks for it. Neither is drawn over a seat's own view. In the 3D scene the
/// button alone is drawn, on both, where the page names the scene's places.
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
