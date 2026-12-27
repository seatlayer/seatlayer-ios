import Foundation

/// The mode and the colours of the map, as the page is told of them.
///
/// A page opens with them, so it draws its map and its 3D view once. An open
/// page builds its 3D view anew for a change. The organizer's accent is known
/// only once the page is open, and all it colours there is the mark of a chosen
/// seat: a change of that colour alone waits until the 3D view is closed.
struct SeatLayerPickerPageTheme: Sendable, Equatable {
    var mode: SeatLayerPickerThemeMode?
    var mapTheme: SeatLayerPickerMapTheme?

    /// Whether an open page that has this theme is told of `next` now.
    func hears(of next: SeatLayerPickerPageTheme, in3D: Bool) -> Bool {
        guard next != self else { return false }
        guard in3D, var marked = mapTheme, next.mapTheme != nil else { return true }
        marked.selectionColor = next.mapTheme?.selectionColor
        return next != SeatLayerPickerPageTheme(mode: mode, mapTheme: marked)
    }

    /// Only what a page takes: it does not open at all with a colour it cannot
    /// read. A null is left out.
    var pageConfig: [String: JSONValue] {
        [
            "theme": mode.map { ["mode": .string($0.rawValue)] } ?? .null,
            "mapTheme": readableMapTheme?.jsonValue ?? .null,
        ]
    }

    private var readableMapTheme: SeatLayerPickerMapTheme? {
        guard let mapTheme, mapTheme.colors.allSatisfy(Self.isReadable) else { return nil }
        return mapTheme
    }

    private static func isReadable(_ color: String) -> Bool {
        color.count == 7 && color.first == "#" && color.dropFirst().allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}

extension SeatLayerBridgeProfile {
    /// The same profile, with a page that opens in `theme`.
    func opening(in theme: SeatLayerPickerPageTheme) -> SeatLayerBridgeProfile {
        theme.pageConfig.reduce(self) { profile, entry in
            entry.value.isNull
                ? profile.removingConfig(entry.key)
                : profile.settingConfig([entry.key: entry.value])
        }
    }
}
