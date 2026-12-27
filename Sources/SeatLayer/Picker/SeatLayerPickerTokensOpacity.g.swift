// GENERATED — do not edit.
//
// Source: Design/tokens.json
// Regenerate: node Scripts/generate-picker-tokens.mjs
//
// Opacities that carry a meaning of their own.
import Foundation

/// Opacities that carry a meaning of their own.
/// 
/// Not decoration: each one is a state the buyer is being told about,
/// and it is the same number on every platform.
enum SeatLayerPickerOpacityTokens {
    /// `0.45`
    static let removing: Double = 0.45
    /// `0.42`
    static let mapControlDisabled: Double = 0.42
    /// `0.08`
    static let confirmQuiet: Double = 0.08
    /// `0.72`
    static let confirmPlate: Double = 0.72
    /// `0.18`
    static let warnPillWash: Double = 0.18
    /// `0.55`
    static let legendSoldOut: Double = 0.55
    /// `0.38`
    static let confirmScrim: Double = 0.38
    /// `0.4`
    static let confirmScrimFlat: Double = 0.4

    /// Every value in this group, keyed by its token name.
    static let all: [String: Double] = [
        "removing": removing,
        "mapControlDisabled": mapControlDisabled,
        "confirmQuiet": confirmQuiet,
        "confirmPlate": confirmPlate,
        "warnPillWash": warnPillWash,
        "legendSoldOut": legendSoldOut,
        "confirmScrim": confirmScrim,
        "confirmScrimFlat": confirmScrimFlat,
    ]
}
