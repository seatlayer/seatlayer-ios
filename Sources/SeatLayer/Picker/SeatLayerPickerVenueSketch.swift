import Foundation

// The venue's own blocks, on the page while it builds the map.
//
// The chart reaches the page a good second before a phone can show its map:
// every seat is worked out in between. The picker covers the page in that time
// and cannot know the venue, so the page draws it and says so.

/// The capability of a page that shows the venue before its map.
let seatLayerVenueSketchCapability = "venue-sketch-v1"

/// The event that says the blocks are on the page.
let seatLayerVenueShownEvent = "picker.venueShown"

/// `init.config.venueSketch`: what the blocks stand on, and what will cover
/// them. An earlier page ignores it.
struct SeatLayerPickerVenueSketch: Sendable, Equatable {
    static let configKey = "venueSketch"

    /// The colour under the map.
    let ground: String
    /// The colour of the picker's text. The blocks are a light tone of it.
    let ink: String
    /// What the ready-made layout covers of the map. Nil in any other layout.
    let insets: SeatLayerPickerVenueInsets?

    /// Nil where `ground` lets the app's own picture through: the blocks need a
    /// ground to stand on until the map takes their place.
    init?(ground: String, ink: String, insets: SeatLayerPickerVenueInsets? = nil) {
        guard SeatLayerPickerInkColor(hex: ground)?.alpha == 1,
              let groundColor = SeatLayerPickerRGB(hex: ground),
              let inkColor = SeatLayerPickerRGB(hex: ink) else { return nil }
        // A theme may spell a colour in other ways. The page takes `#rrggbb`
        // and does not start on anything else.
        self.ground = groundColor.hex.lowercased()
        self.ink = inkColor.hex.lowercased()
        self.insets = insets
    }

    var bridgeValue: JSONValue {
        .object(compacting: [
            "ground": .string(ground),
            "ink": .string(ink),
            "insets": insets?.onMap.bridgeValue,
            "insets3D": insets?.with3D?.bridgeValue,
        ])
    }
}

/// What the ready-made layout will cover of the map once it is there: the
/// numbers `picker.setViewportInsets` reports then.
struct SeatLayerPickerVenueInsets: Sendable, Equatable {
    /// On a venue that has only a map.
    let onMap: SeatLayerPickerViewportInsets
    /// On a venue that can be shown in 3D, where the Map | 3D control stands on
    /// the map. Nil where the picker has no such control.
    let with3D: SeatLayerPickerViewportInsets?
}

extension SeatLayerPickerViewportInsets {
    var bridgeValue: JSONValue {
        .object(compacting: [
            "top": .double(top),
            "right": .double(right),
            "bottom": .double(bottom),
            "left": .double(left),
            "corner": corner.map { size -> JSONValue in
                ["width": .double(Double(size.width)), "height": .double(Double(size.height))]
            },
        ])
    }
}

extension SeatLayerBridgeProfile {
    /// The same profile, with a page that is asked for `sketch` or for none.
    func asking(for sketch: SeatLayerPickerVenueSketch?) -> SeatLayerBridgeProfile {
        guard let sketch else {
            return removingConfig(SeatLayerPickerVenueSketch.configKey)
        }
        return settingConfig([SeatLayerPickerVenueSketch.configKey: sketch.bridgeValue])
    }
}

/// What the loading surface draws over the page.
enum SeatLayerPickerLoadingLook: Sendable, Equatable {
    /// The silhouette on its own ground, with the words of a slow opening under
    /// it once they are due.
    case silhouette(slow: Bool)
    /// Nothing: the venue itself stands on the page.
    case venue
    /// The words of a slow opening alone, at the foot of the map.
    case slowWords

    init(venueShown: Bool, slow: Bool) {
        if venueShown {
            self = slow ? .slowWords : .venue
        } else {
            self = .silhouette(slow: slow)
        }
    }
}

#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

private struct SeatLayerPickerVenueShownKey: EnvironmentKey {
    static let defaultValue = false
}

private struct SeatLayerPickerLoadingFootKey: EnvironmentKey {
    static let defaultValue: Double = 0
}

extension EnvironmentValues {
    /// `SeatLayerPickerController.venueShown`, for the loading view, which can
    /// also stand outside a `SeatLayerPickerScope`.
    var seatLayerPickerVenueShown: Bool {
        get { self[SeatLayerPickerVenueShownKey.self] }
        set { self[SeatLayerPickerVenueShownKey.self] = newValue }
    }

    /// How tall the picker's own chrome stands at the foot of the loading view,
    /// set by the ready-made layout: its cart row is on the map.
    var seatLayerPickerLoadingFoot: Double {
        get { self[SeatLayerPickerLoadingFootKey.self] }
        set { self[SeatLayerPickerLoadingFootKey.self] = newValue }
    }
}
#endif
