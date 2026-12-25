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

/// Asks the page for the level or the area on the line the buyer pressed.
@MainActor
private func seatLayerPickerGo(
    to level: SeatLayerPickerLevel,
    in group: SeatLayerPickerLevelGroup,
    of menu: SeatLayerPickerLevelMenu,
    controller: SeatLayerPickerController
) {
    guard menu.sends(level, in: group) else { return }
    runPickerAction(controller) {
        switch group.id {
        case .floors: _ = try await controller.setFloor(level.id)
        case .areas: _ = try await controller.focusSection(level.id)
        }
    }
}

/// Names the level the map shows, and opens the list of levels.
///
/// It draws nothing on a venue with fewer than two levels. Every level at once
/// is offered where the page can draw them stacked. In the 3D scene of a page
/// that names its places it says where the buyer is there, and lists the levels
/// and the zones, or the sections of a venue without zones. The ready-made picker
/// draws this button in the map's bottom leading corner on a phone; placed by
/// hand it opens the system's own menu, which finds its room by itself.
public struct SeatLayerPickerFloorSelector: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        let menu = seatLayerPickerLevelMenu(
            controller.snapshot?.map,
            supportsFloorStack: controller.supportsFloorStack,
            strings: style.strings
        )
        if let menu {
            Menu {
                ForEach(menu.groups) { group in
                    if menu.titled {
                        Section(group.title) { lines(of: group, in: menu) }
                    } else {
                        lines(of: group, in: menu)
                    }
                }
            } label: {
                SeatLayerPickerLevelButtonFace(
                    name: menu.name,
                    palette: resolveSeatLayerPickerPalette(
                        style: style,
                        colorScheme: colorScheme,
                        snapshot: controller.snapshot
                    )
                )
            }
            .accessibilityLabel(menu.spoken)
            .accessibilityIdentifier("seatlayer-floor-selector")
        }
    }

    private func lines(
        of group: SeatLayerPickerLevelGroup,
        in menu: SeatLayerPickerLevelMenu
    ) -> some View {
        ForEach(group.levels) { level in
            let line = [level.name, level.note]
                .compactMap { $0 }
                .joined(separator: seatLayerPickerFactSeparator)
            Button {
                seatLayerPickerGo(to: level, in: group, of: menu, controller: controller)
            } label: {
                if level.id == group.chosen {
                    Label(line, systemImage: "checkmark")
                } else {
                    Text(line)
                }
            }
        }
    }
}

private struct SeatLayerPickerLevelRowsHeightKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// How far the drawn level button reaches over what else stands on the map's
/// foot.
let seatLayerPickerLevelButtonReach: Double = SeatLayerPickerSizeTokens.mapAnchorInset
    + (SeatLayerPickerSizeTokens.minimumHitTarget
        + SeatLayerPickerSizeTokens.levelButtonHeight) / 2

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
        let menu = seatLayerPickerLevelMenu(
            controller.snapshot?.map,
            supportsFloorStack: controller.supportsFloorStack,
            strings: style.strings
        )
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        let listed = open && !asking && menu != nil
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
                if let menu {
                    SeatLayerPickerPartHost(.floorSelector) {
                        button(menu, palette: palette)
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
                if listed, let menu {
                    list(menu, area: geometry.size, palette: palette)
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
        // Gone, or on the way between the map and the 3D scene: another list.
        .onChange(of: menu?.word) { _ in open = false }
    }

    private func button(
        _ menu: SeatLayerPickerLevelMenu,
        palette: SeatLayerPickerPalette
    ) -> some View {
        Button { open = true } label: {
            SeatLayerPickerLevelButtonFace(name: menu.name, palette: palette)
        }
        .buttonStyle(.plain)
        .disabled(!controller.isReady)
        .accessibilityLabel(menu.spoken)
        .accessibilityIdentifier("seatlayer-floor-selector")
    }

    private func list(
        _ menu: SeatLayerPickerLevelMenu,
        area: CGSize,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let size = seatLayerPickerLevelListHeight(
            levels: menu.groups.reduce(0) { $0 + $1.levels.count },
            rows: rowsHeight,
            room: Double(area.height) - foot - target - listGap - inset
        )
        let shape = RoundedRectangle(
            cornerRadius: SeatLayerPickerSizeTokens.levelListRadius,
            style: .continuous
        )
        return ScrollView(.vertical, showsIndicators: size.scrolls) {
            VStack(spacing: 0) {
                ForEach(menu.groups) { group in
                    if menu.titled {
                        title(group, first: group.id == menu.groups.first?.id, palette: palette)
                    }
                    ForEach(group.levels) { level in
                        row(level, in: group, of: menu, palette: palette)
                    }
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
        .frame(width: width(of: menu, area: area), height: size.height)
        .clipShape(shape)
        .seatLayerPickerMapPlate(palette, shape: shape)
        .dynamicTypeSize(...seatLayerPickerRailTypeCeiling)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(menu.word)
        .accessibilityAction(.escape) { close() }
        .accessibilityIdentifier("seatlayer-floor-list")
    }

    /// What a group holds, over its first line. A line of its own stands
    /// between it and the group before.
    private func title(
        _ group: SeatLayerPickerLevelGroup,
        first: Bool,
        palette: SeatLayerPickerPalette
    ) -> some View {
        VStack(spacing: 0) {
            if !first {
                Rectangle()
                    .fill(palette.divider)
                    .frame(height: 1)
                    .padding(.top, 6)
                    .padding(.bottom, 6)
            }
            Text(group.title)
                .seatLayerPickerFont(size: titleFontSize, weight: .bold)
                .foregroundColor(palette.mutedText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, rowPadding)
                .padding(.top, 6)
                .padding(.bottom, 2)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func row(
        _ level: SeatLayerPickerLevel,
        in group: SeatLayerPickerLevelGroup,
        of menu: SeatLayerPickerLevelMenu,
        palette: SeatLayerPickerPalette
    ) -> some View {
        let accent = palette.accentInk(on: palette.chrome)
        let active = level.id == group.chosen
        return Button { choose(level, in: group, of: menu) } label: {
            HStack(spacing: rowGap) {
                // The list is where a buyer tells one level from the next, so
                // a long name takes another line and is never cut.
                Text(level.name)
                    .seatLayerPickerFont(size: rowFontSize, weight: .semibold)
                    .foregroundColor(active ? accent : palette.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let note = level.note {
                    // The name gives way first.
                    Text(note)
                        .seatLayerPickerFont(size: noteFontSize, weight: .medium)
                        .foregroundColor(palette.mutedText)
                        .lineLimit(1)
                        .fixedSize()
                }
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
        .accessibilityLabel(level.spoken)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// The level the map already shows closes the list and sends nothing.
    private func choose(
        _ level: SeatLayerPickerLevel,
        in group: SeatLayerPickerLevelGroup,
        of menu: SeatLayerPickerLevelMenu
    ) {
        guard open else { return }
        close()
        seatLayerPickerGo(to: level, in: group, of: menu, controller: controller)
    }

    private func close() {
        open = false
        // The button is what the buyer came from.
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// As wide as the longest line, between the least width and the map's.
    private func width(of menu: SeatLayerPickerLevelMenu, area: CGSize) -> Double {
        let lines = menu.groups.flatMap(\.levels).map { level in
            textWidth(level.name, size: rowFontSize, weight: .semibold)
                + (level.note.map {
                    rowGap + textWidth($0, size: noteFontSize, weight: .medium)
                } ?? 0)
        }.max() ?? 0
        return min(
            max(
                SeatLayerPickerSizeTokens.levelListMinWidth,
                lines + rowPadding * 2 + rowGap + rowMark
            ),
            max(SeatLayerPickerSizeTokens.minimumHitTarget, Double(area.width) - inset * 2)
        )
    }

    private func textWidth(_ text: String, size: Double, weight: UIFont.Weight) -> Double {
        seatLayerPickerCardTextWidth(
            text,
            size: size,
            weight: weight,
            dynamicTypeSize: min(dynamicTypeSize, seatLayerPickerRailTypeCeiling),
            boldText: legibilityWeight == .bold
        ).rounded(.up)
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
    private let noteFontSize: Double = SeatLayerPickerSizeTokens.levelButtonFontSize
    private let titleFontSize: Double = SeatLayerPickerSizeTokens.levelButtonFontSize - 2
    private let rowPadding: Double = 14
    private let rowGap: Double = 12
    private let rowMark: Double = 18
}
#endif
