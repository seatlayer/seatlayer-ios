#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// The face of the level button: stacked layers, the name of the level the map
/// shows, and a mark that says there is a list behind it.
struct SeatLayerPickerLevelButtonFace: View {
    let name: String
    let palette: SeatLayerPickerPalette

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "square.3.stack.3d")
                .font(.system(
                    size: SeatLayerPickerSizeTokens.levelButtonIconSize * 0.85,
                    weight: .semibold
                ))
                .foregroundColor(palette.text)
                .accessibilityHidden(true)
            HStack(spacing: 5) {
                Text(name)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.levelButtonFontSize,
                        weight: .semibold
                    )
                    .foregroundColor(palette.text)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(
                        size: SeatLayerPickerSizeTokens.levelButtonIconSize * 0.6,
                        weight: .semibold
                    ))
                    .foregroundColor(palette.mutedText)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 9)
        .frame(minHeight: SeatLayerPickerSizeTokens.levelButtonHeight)
        .seatLayerPickerMapPlate(palette, shape: Capsule())
        .frame(minHeight: SeatLayerPickerSizeTokens.minimumHitTarget)
        .contentShape(Rectangle())
        .dynamicTypeSize(...seatLayerPickerRailTypeCeiling)
    }
}

/// Names the level the map shows, and opens the list of levels.
///
/// It draws nothing on a venue with fewer than two levels. Every level at once
/// is offered where the page can draw them stacked. The ready-made picker
/// draws this button in the map's bottom leading corner on a phone; placed by
/// hand it opens the system's own menu, which finds its room by itself.
public struct SeatLayerPickerFloorSelector: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        let map = controller.snapshot?.map
        let levels = seatLayerPickerLevels(
            map,
            supportsFloorStack: controller.supportsFloorStack,
            allLevels: style.strings.text(.allFloors)
        )
        if !levels.isEmpty {
            let chosen = seatLayerPickerChosenLevel(map)
            let name = seatLayerPickerLevelName(
                map,
                allLevels: style.strings.text(.allFloors),
                levelWord: style.strings.text(.floorWord)
            )
            Menu {
                ForEach(levels) { level in
                    Button {
                        guard level.id != chosen else { return }
                        runPickerAction(controller) {
                            _ = try await controller.setFloor(level.id)
                        }
                    } label: {
                        if level.id == chosen {
                            Label(level.name, systemImage: "checkmark")
                        } else {
                            Text(level.name)
                        }
                    }
                }
            } label: {
                SeatLayerPickerLevelButtonFace(
                    name: name,
                    palette: resolveSeatLayerPickerPalette(
                        style: style,
                        colorScheme: colorScheme,
                        snapshot: controller.snapshot
                    )
                )
            }
            .accessibilityLabel("\(style.strings.text(.floorWord)), \(name)")
            .accessibilityIdentifier("seatlayer-floor-selector")
        }
    }
}

private struct SeatLayerPickerLevelRowsHeightKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// The level button where the ready-made picker puts it, and the list it opens
/// over itself, away from the cart.
///
/// The list is drawn in the picker's own tree, so the whole map is a blocked
/// region while it is open: a press on a level, or beside the list to close
/// it, is never a press on a seat under it.
struct SeatLayerPickerLevelLayer: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open: Bool
    /// The rows' height together, once laid out.
    @State private var rowsHeight: Double?

    /// What else stands on the map's foot, up from its bottom edge.
    let bottomLift: Double
    /// Whether a card is asking: the button leaves with the map's others.
    let asking: Bool

    init(bottomLift: Double, asking: Bool, open: Bool = false) {
        self.bottomLift = bottomLift
        self.asking = asking
        _open = State(initialValue: open)
    }

    var body: some View {
        let map = controller.snapshot?.map
        let levels = seatLayerPickerLevels(
            map,
            supportsFloorStack: controller.supportsFloorStack,
            allLevels: style.strings.text(.allFloors)
        )
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        let listed = open && !asking && !levels.isEmpty
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                // Keeps the button in its corner whatever else is drawn.
                Color.clear.allowsHitTesting(false)
                if listed {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { close() }
                        .accessibilityHidden(true)
                }
                if !levels.isEmpty {
                    SeatLayerPickerPartHost(.floorSelector) {
                        button(name: seatLayerPickerLevelName(
                            map,
                            allLevels: style.strings.text(.allFloors),
                            levelWord: style.strings.text(.floorWord)
                        ), palette: palette)
                    }
                    .seatLayerPickerMapChromeRegion(SeatLayerPickerMapChromeKey.floorSelector)
                    .padding(.bottom, foot)
                    .padding(.leading, inset)
                    // Clear of the column opposite. A name too long for the
                    // room between ends in an ellipsis.
                    .padding(.trailing, inset + target + SeatLayerPickerSizeTokens.mapAnchorGap)
                    .opacity(asking ? 0 : 1)
                    .allowsHitTesting(!asking)
                    .accessibilityHidden(asking || listed)
                }
                if listed {
                    list(
                        levels,
                        chosen: seatLayerPickerChosenLevel(map),
                        area: geometry.size,
                        palette: palette
                    )
                    .padding(.bottom, foot + target + listGap)
                    .padding(.leading, inset)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottomLeading)))
                }
                SeatLayerPickerMapCover(key: "levels", active: listed)
            }
        }
        .animation(
            seatLayerPickerAnimation(.enter, reduceMotion: reduceMotion),
            value: listed
        )
        .onChange(of: asking) { if $0 { open = false } }
        .onChange(of: levels.isEmpty) { if $0 { open = false } }
    }

    private func button(name: String, palette: SeatLayerPickerPalette) -> some View {
        Button { open = true } label: {
            SeatLayerPickerLevelButtonFace(name: name, palette: palette)
        }
        .buttonStyle(.plain)
        .disabled(!controller.isReady)
        .accessibilityLabel("\(style.strings.text(.floorWord)), \(name)")
        .accessibilityIdentifier("seatlayer-floor-selector")
    }

    private func list(
        _ levels: [SeatLayerPickerLevel],
        chosen: String?,
        area: CGSize,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let size = seatLayerPickerLevelListHeight(
            levels: levels.count,
            rows: rowsHeight,
            room: Double(area.height) - foot - target - listGap - inset
        )
        let shape = RoundedRectangle(
            cornerRadius: SeatLayerPickerSizeTokens.levelListRadius,
            style: .continuous
        )
        return ScrollView(.vertical, showsIndicators: size.scrolls) {
            VStack(spacing: 0) {
                ForEach(levels) { level in
                    row(level, active: level.id == chosen, palette: palette)
                }
            }
            .background {
                GeometryReader { rows in
                    Color.clear.preference(
                        key: SeatLayerPickerLevelRowsHeightKey.self,
                        value: Double(rows.size.height)
                    )
                }
            }
            .padding(.vertical, seatLayerPickerLevelListPadding)
        }
        .onPreferenceChange(SeatLayerPickerLevelRowsHeightKey.self) { measured in
            guard measured.isFinite, measured > 0 else { return }
            rowsHeight = measured
        }
        .frame(width: width(of: levels, area: area), height: size.height)
        .clipShape(shape)
        .seatLayerPickerMapPlate(palette, shape: shape)
        .dynamicTypeSize(...seatLayerPickerRailTypeCeiling)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(style.strings.text(.floorWord))
        .accessibilityAction(.escape) { close() }
        .accessibilityIdentifier("seatlayer-floor-list")
    }

    private func row(
        _ level: SeatLayerPickerLevel,
        active: Bool,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let accent = palette.accentInk(on: palette.chrome)
        return Button { choose(level, active: active) } label: {
            HStack(spacing: rowGap) {
                // The list is where a buyer tells one level from the next, so
                // a long name takes another line and is never cut.
                Text(level.name)
                    .seatLayerPickerFont(size: rowFontSize, weight: .semibold)
                    .foregroundColor(active ? accent : palette.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .font(.system(size: rowFontSize, weight: .semibold))
                    .foregroundColor(accent)
                    .opacity(active ? 1 : 0)
                    .frame(width: rowMark)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, rowPadding)
            .padding(.vertical, 6)
            .frame(minHeight: target)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(level.name)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// The level the map already shows closes the list and sends nothing.
    private func choose(_ level: SeatLayerPickerLevel, active: Bool) {
        guard open else { return }
        close()
        guard !active else { return }
        runPickerAction(controller) { _ = try await controller.setFloor(level.id) }
    }

    private func close() {
        open = false
        // The button is what the buyer came from.
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// As wide as the longest name, between the least width and the map's.
    private func width(of levels: [SeatLayerPickerLevel], area: CGSize) -> Double {
        let names = levels.map { level in
            seatLayerPickerCardTextWidth(
                level.name,
                size: rowFontSize,
                weight: .semibold,
                dynamicTypeSize: min(dynamicTypeSize, seatLayerPickerRailTypeCeiling),
                boldText: legibilityWeight == .bold
            )
        }.max() ?? 0
        return min(
            max(
                SeatLayerPickerSizeTokens.levelListMinWidth,
                names.rounded(.up) + rowPadding * 2 + rowGap + rowMark
            ),
            max(SeatLayerPickerSizeTokens.minimumHitTarget, Double(area.width) - inset * 2)
        )
    }

    private var inset: Double { SeatLayerPickerSizeTokens.mapAnchorInset }
    private var target: Double { SeatLayerPickerSizeTokens.minimumHitTarget }

    /// The button's touch target is as tall as that of the disc opposite, so
    /// both stand on one line.
    private var foot: Double { bottomLift + inset }

    /// Eight points between the list and the drawn button, whose touch target
    /// is taller than it is.
    private var listGap: Double {
        8 - max(0, target - SeatLayerPickerSizeTokens.levelButtonHeight) / 2
    }

    private let rowFontSize: Double = 14
    private let rowPadding: Double = 14
    private let rowGap: Double = 12
    private let rowMark: Double = 18
}
#endif
