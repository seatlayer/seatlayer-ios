import CoreGraphics
import Foundation

/// Where the connection status stands on the map, in leading-edge terms: `x`
/// from the map's leading edge, `y` from its top.
struct SeatLayerPickerConnectionPlace: Equatable {
    var x: Double
    var y: Double
    var width: Double
    /// Under the top line at the map's whole width, because its words did
    /// not fit beside the chip on one line each.
    var below: Bool
}

/// The longest a status may run on a wide map.
let seatLayerPickerConnectionWideMaxWidth: Double = 360

/// Places the status on the map's top line, after the test chip and short of
/// the Map / 3D switch by `size.connectionStatusSwitchGap`. When its words
/// (`naturalWidth`, one line each) do not fit there, it goes under the chip
/// and the switch and takes the map's whole width between the insets. On a
/// wide map it is at most 360 wide.
///
/// `testChip` and `viewMode` are the controls' frames in leading-edge terms;
/// either may be absent. `fallbackTop` is where the top line starts when
/// neither is drawn. `sceneRow` is where the 3D scene's own row under that line
/// ends, with the way back to the venue: what goes under the line goes under it.
func seatLayerPickerConnectionPlace(
    mapWidth: Double,
    inset: Double = 10,
    testChip: CGRect?,
    viewMode: CGRect?,
    fallbackTop: Double,
    wide: Bool,
    naturalWidth: Double,
    height: Double = SeatLayerPickerSizeTokens.connectionStatusHeight,
    levelsOnLine: Bool = false,
    sceneRow: Double? = nil
) -> SeatLayerPickerConnectionPlace {
    let gap = SeatLayerPickerSizeTokens.connectionStatusSwitchGap
    let lineMiddle: Double = testChip.map { Double($0.midY) }
        ?? viewMode.map { Double($0.midY) }
        ?? (fallbackTop + height / 2)
    let start = testChip.map { Double($0.maxX) + gap } ?? inset
    let end = viewMode.map { Double($0.minX) - gap } ?? (mapWidth - inset)
    var room = end - start
    if wide { room = min(room, seatLayerPickerConnectionWideMaxWidth) }
    // The levels' pill holds the line between the chip and the switch.
    if !levelsOnLine, naturalWidth <= room {
        return SeatLayerPickerConnectionPlace(
            x: start,
            y: lineMiddle - height / 2,
            width: naturalWidth,
            below: false
        )
    }
    let lineBottom = max(
        testChip.map { Double($0.maxY) } ?? fallbackTop,
        viewMode.map { Double($0.maxY) } ?? fallbackTop,
        sceneRow ?? 0
    )
    var width = max(0, mapWidth - inset * 2)
    if wide { width = min(width, seatLayerPickerConnectionWideMaxWidth) }
    return SeatLayerPickerConnectionPlace(x: inset, y: lineBottom + gap, width: width, below: true)
}

/// Whether the levels' pill fits on the map's top line between the test chip
/// and the Map / 3D switch, each `size.mapAnchorGap` away from it, on a map
/// `mapWidth` wide. Frames are in leading-edge terms; an absent chip or switch
/// leaves the map's inset at that end. A pill not measured yet does not fit.
func seatLayerPickerLevelsFitTopLine(
    mapWidth: Double,
    inset: Double = 10,
    testChip: CGRect?,
    viewMode: CGRect?,
    pillWidth: Double
) -> Bool {
    guard mapWidth > 0, pillWidth > 0 else { return false }
    let gap = SeatLayerPickerSizeTokens.mapAnchorGap
    let start = testChip.map { Double($0.maxX) + gap } ?? inset
    let end = viewMode.map { Double($0.minX) - gap } ?? (mapWidth - inset)
    return pillWidth <= end - start
}

/// Whether the test chip stands on the map's top line beside the Map | 3D
/// control, `size.mapAnchorGap` away from it. `viewMode` is the control's frame
/// in leading-edge terms. The two share the line until both are measured.
func seatLayerPickerChipFitsTopLine(
    inset: Double = 10,
    chipWidth: Double?,
    viewMode: CGRect?
) -> Bool {
    guard let chipWidth, chipWidth > 0, let viewMode else { return true }
    return inset + chipWidth + SeatLayerPickerSizeTokens.mapAnchorGap <= Double(viewMode.minX)
}

/// `frame` measured from the map's left edge, turned to leading-edge terms.
func seatLayerPickerLeadingFrame(_ frame: CGRect, mapWidth: Double, rightToLeft: Bool) -> CGRect {
    guard rightToLeft else { return frame }
    return CGRect(
        x: mapWidth - Double(frame.maxX),
        y: frame.minY,
        width: frame.width,
        height: frame.height
    )
}

/// Whether the status's second line, "Your seats are still held.", is said:
/// a hold the server confirmed, with time left on its clock.
func seatLayerPickerConnectionSaysStillHeld(
    shown: SeatLayerConnectionShown,
    hold: SeatLayerPickerHold?,
    now: TimeInterval
) -> Bool {
    guard shown == .offline, let hold, hold.active, let expiresAt = hold.expiresAt else { return false }
    return seatLayerPickerHoldSecondsRemaining(expiresAt: expiresAt, now: now) > 0
}
