#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

private struct SeatLayerVenue3DWidthKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// Native chrome over renderer-owned venue-3D pixels.
///
/// The back pill is the way out of a SEAT, not out of the scene, so it is drawn
/// only while the buyer is sitting in an exact one. The deck scrolls
/// horizontally, so a venue with one more action never pushes a chip off a
/// narrow phone.
///
/// Beside `SeatLayerPickerMapControls`, pass `showsSceneControls: false`. With a
/// page that names the scene's places the map's own buttons stand over the scene
/// too, and the row of zoom buttons is left out here. The controls of a seat stay,
/// and so does the row with an older page.
public struct SeatLayerVenue3D: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var busy = false
    /// The room between the scene's two edges, once laid out.
    @State private var width: Double?
    @State private var recentreSpin = 0.0
    private let onBackToVenue: (() -> Void)?
    private let topInset: Double
    private let bottomInset: Double
    private let showsMapBackControl: Bool
    private let showsSceneControls: Bool

    public init(
        onBackToVenue: (() -> Void)? = nil,
        topInset: Double = 10,
        bottomInset: Double = 10,
        showsMapBackControl: Bool = true,
        showsSceneControls: Bool = true
    ) {
        self.onBackToVenue = onBackToVenue
        self.topInset = max(0, topInset)
        self.bottomInset = max(0, bottomInset)
        self.showsMapBackControl = showsMapBackControl
        self.showsSceneControls = showsSceneControls
    }

    public var body: some View {
        let availability = SeatLayerPickerImmersive.availability(
            snapshot: controller.snapshot,
            bundle: controller.bundleInfo,
            seatView: controller.seatView,
            touchNavigation3D: controller.touchNavigation3D
        )
        if availability.venue3D,
           !availability.panoramaChrome,
           let snapshot = controller.snapshot {
            let position = SeatLayerPickerImmersive.position(in: snapshot)
            let targeted = position.targetSeatId != nil
            VStack(spacing: 0) {
                topRow(availability: availability, snapshot: snapshot, targeted: targeted)
                    .padding(.top, topInset)
                Spacer(minLength: 0)
                // A card stands at the foot of the scene, where these are, and
                // it is the one thing to answer.
                if targeted || showsSceneControls
                    || seatLayerPickerScenePlaces(snapshot.map) == nil {
                    deck(availability: availability, position: position, targeted: targeted)
                        .padding(.bottom, bottomInset)
                        .opacity(asking ? 0 : 1)
                        .allowsHitTesting(!asking)
                        .accessibilityHidden(asking)
                }
            }
            .frame(maxWidth: .infinity)
            .background {
                GeometryReader { scene in
                    Color.clear.preference(
                        key: SeatLayerVenue3DWidthKey.self,
                        value: Double(scene.size.width)
                    )
                }
            }
            .onPreferenceChange(SeatLayerVenue3DWidthKey.self) { measured in
                guard measured > 0, abs((width ?? -1) - measured) >= 0.5 else { return }
                width = measured
            }
            .padding(.horizontal, SeatLayerPickerSizeTokens.mapAnchorInset)
            // The words over the scene grow as far as a rail's do.
            .dynamicTypeSize(...seatLayerPickerRailTypeCeiling)
            .accessibilityIdentifier("seatlayer-venue-3d-chrome")
            .transition(.opacity)
            .animation(
                seatLayerPickerAnimation(.immersive, reduceMotion: reduceMotion),
                value: targeted
            )
            .animation(
                seatLayerPickerAnimation(.enter, reduceMotion: reduceMotion),
                value: asking
            )
        }
    }

    private var asking: Bool {
        seatLayerPickerCardIsUp(
            presentation: presentation,
            controller: controller,
            options: style.options
        )
    }

    // MARK: - Top row

    @ViewBuilder
    private func topRow(
        availability: SeatLayerPickerImmersiveAvailability,
        snapshot: SeatLayerPickerSnapshot,
        targeted: Bool
    ) -> some View {
        HStack(spacing: SeatLayerPickerSizeTokens.mapAnchorGap) {
            if targeted || snapshot.map.view3DReturnsTo != nil {
                backPill(style.strings.text(
                    snapshot.map.view3DReturnsTo == nil ? .backToVenue : .back
                ))
            } else if showsMapBackControl {
                chip(
                    symbol: "map",
                    label: style.strings.text(.mapView),
                    labelled: true,
                    enabled: !busy
                ) { execute(.back) }
                .allowsHitTesting(!asking)
                .accessibilityHidden(asking)
            }
            Spacer(minLength: 0)
            if availability.navigationMode {
                let panning = snapshot.map.view3DNavigationMode == "pan"
                // The control names the mode it is IN; its hint names the drag
                // that mode gives the buyer.
                chip(
                    symbol: panning
                        ? "arrow.up.and.down.and.arrow.left.and.right"
                        : "rotate.left",
                    label: style.strings.text(panning ? .panMode : .orbitMode),
                    hint: style.strings.text(panning ? .moveVenue : .rotateVenue),
                    enabled: !busy
                ) { toggleNavigation(from: snapshot) }
                // A press here with a card up closes the card, as beside it.
                .allowsHitTesting(!asking)
                .accessibilityHidden(asking)
            }
        }
    }

    /// Top-left, only while sitting in an exact seat.
    private func backPill(_ label: String) -> some View {
        Button { execute(.back) } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.backward")
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.immersiveBackIconSize,
                        weight: .bold
                    )
                Text(label)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.immersiveBackFontSize,
                        weight: .heavy
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundColor(SeatLayerPickerPalette.immersiveGlassInk)
            .padding(.horizontal, SeatLayerPickerSizeTokens.immersiveNavChipPaddingX)
            .frame(minHeight: SeatLayerPickerSizeTokens.immersiveBackPillHeight)
            .seatLayerImmersiveGlass(radius: SeatLayerPickerRadiusTokens.pill)
            .frame(minHeight: SeatLayerPickerSizeTokens.minimumHitTarget)
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(label)
        .accessibilityIdentifier("seatlayer-venue-3d-back")
    }

    // MARK: - Deck

    @ViewBuilder
    private func deck(
        availability: SeatLayerPickerImmersiveAvailability,
        position: SeatLayerPickerVenue3DPosition,
        targeted: Bool
    ) -> some View {
        VStack(spacing: SeatLayerPickerSizeTokens.mapAnchorGap) {
            if let seat = position.targetSeat {
                let named = facts(of: seat)
                let view = style.strings.text(.viewFromYourSeat)
                Text(seatLayerPickerLineInOrder(
                    seatLayerPickerVenueCaption(named, view: view, fits: { captionFits($0) }),
                    rightToLeft: layoutDirection == .rightToLeft
                ))
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.immersiveCaptionFontSize,
                        weight: .bold
                    )
                    .foregroundColor(SeatLayerPickerPalette.immersiveCaptionInk)
                    // The seat is never cut: it takes a second line.
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, SeatLayerPickerSizeTokens.immersiveNavChipPaddingX)
                    .padding(.vertical, 4)
                    .frame(minHeight: SeatLayerPickerSizeTokens.immersiveNavChipHeight)
                    .seatLayerImmersiveCaptionGlass(radius: SeatLayerPickerRadiusTokens.chip)
                    // Heard whole, whatever the room leaves of it.
                    .accessibilityLabel((named + [view]).joined(separator: seatLayerPickerFactSeparator))
                    .accessibilityIdentifier("seatlayer-venue-3d-caption")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: SeatLayerPickerSizeTokens.mapAnchorGap) {
                    if targeted {
                        chip(
                            symbol: "chevron.backward",
                            label: style.strings.text(.previousSeat),
                            enabled: !busy && position.previousSeatId != nil
                        ) { execute(.previous) }
                        if availability.seatViewAction {
                            chip(
                                symbol: "view.3d",
                                label: style.strings.text(.openVenue360),
                                labelled: true,
                                others: 3,
                                enabled: !busy
                            ) { openVenue360(position.targetSeatId) }
                        }
                        chip(
                            symbol: "chevron.forward",
                            label: style.strings.text(.nextSeat),
                            enabled: !busy && position.nextSeatId != nil
                        ) { execute(.next) }
                        chip(
                            symbol: "scope",
                            label: style.strings.text(.recentre),
                            enabled: !busy,
                            spin: recentreSpin
                        ) { recentre() }
                    } else {
                        // The stepper is disabled in venue mode; the camera
                        // controls take its place.
                        if availability.zoomOut {
                            chip(
                                symbol: "minus",
                                label: style.strings.text(.zoomOut),
                                enabled: !busy
                            ) { camera(.zoomOut) }
                        }
                        if availability.zoomToFit {
                            chip(
                                symbol: "viewfinder",
                                label: style.strings.text(.fitWholeVenue),
                                labelled: true,
                                others: (availability.zoomOut ? 1 : 0) + (availability.zoomIn ? 1 : 0),
                                enabled: !busy
                            ) { camera(.fit) }
                        }
                        if availability.zoomIn {
                            chip(
                                symbol: "plus",
                                label: style.strings.text(.zoomIn),
                                enabled: !busy
                            ) { camera(.zoomIn) }
                        }
                    }
                }
                .padding(.horizontal, 1)
            }
        }
    }

    // MARK: - One chip

    @ViewBuilder
    private func chip(
        symbol: String,
        label: String,
        hint: String? = nil,
        labelled: Bool = false,
        others: Int = 0,
        enabled: Bool,
        spin: Double = 0,
        action: @escaping () -> Void
    ) -> some View {
        // The chip with a word gives up some of its width before the row it
        // stands in scrolls.
        let word: (width: Double?, lines: Int) = labelled ? wordChip(label, others: others) : (nil, 1)
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .seatLayerPickerFont(
                        size: SeatLayerPickerSizeTokens.immersiveNavChipFontSize,
                        weight: .bold
                    )
                    .rotationEffect(.degrees(spin))
                if labelled {
                    Text(label)
                        .seatLayerPickerFont(
                            size: SeatLayerPickerSizeTokens.immersiveNavChipFontSize,
                            weight: .heavy
                        )
                        .lineLimit(word.lines)
                        .multilineTextAlignment(.leading)
                        .minimumScaleFactor(seatLayerPickerWordButtonLeastScale)
                        .padding(.vertical, word.lines > 1 ? 4 : 0)
                }
            }
            .foregroundColor(SeatLayerPickerPalette.immersiveGlassInk)
            .padding(
                .horizontal,
                labelled
                    ? SeatLayerPickerSizeTokens.immersiveNavChipPaddingX
                    : 0
            )
            .frame(width: word.width.map { CGFloat($0) })
            .frame(
                minWidth: labelled ? 0 : SeatLayerPickerSizeTokens.immersiveNavCloseSize,
                minHeight: SeatLayerPickerSizeTokens.immersiveNavChipHeight
            )
            .seatLayerImmersiveGlass(radius: SeatLayerPickerRadiusTokens.pill)
            .frame(
                minWidth: SeatLayerPickerSizeTokens.minimumHitTarget,
                minHeight: SeatLayerPickerSizeTokens.minimumHitTarget
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : SeatLayerPickerOpacityTokens.mapControlDisabled)
        .accessibilityLabel(label)
        .accessibilityHint(hint ?? "")
    }

    private enum CameraAction { case zoomIn, zoomOut, fit }

    /// The seat the scene is seen from, in the words the seat card says it in.
    private func facts(of seat: SelectedSeat) -> [String] {
        seatLayerPickerSeatPlace(
            seat,
            strings: style.strings,
            sectionCode: seatLayerPickerSectionCode(
                controller.snapshot,
                sectionLabel: seat.sectionLabel
            )
        ).parts
    }

    private func captionFits(_ text: String) -> Bool {
        guard let width else { return true }
        return textWidth(
            text,
            size: SeatLayerPickerSizeTokens.immersiveCaptionFontSize,
            weight: .bold
        ) <= width - 2 * SeatLayerPickerSizeTokens.immersiveNavChipPaddingX
    }

    /// The chip with a word where its row has less room than it wants, beside
    /// `others` round ones: its width, and how many lines the word takes.
    private func wordChip(_ label: String, others: Int) -> (width: Double?, lines: Int) {
        guard let width else { return (nil, 1) }
        let size = SeatLayerPickerSizeTokens.immersiveNavChipFontSize
        let text = textWidth(label, size: size, weight: .heavy)
        // A symbol is drawn wider than its point size.
        let beside = SeatLayerPickerCartBarRuler.scaled(size, category: rulerCategory) * 1.5
            + 6
            + 2 * SeatLayerPickerSizeTokens.immersiveNavChipPaddingX
        let drawn = seatLayerPickerWordButtonWidth(
            whole: text + beside,
            // The row keeps a point of air at either end.
            room: width - 2,
            others: Double(others)
                * (SeatLayerPickerSizeTokens.minimumHitTarget + SeatLayerPickerSizeTokens.mapAnchorGap)
        )
        return (drawn, drawn.map { seatLayerPickerWordButtonLines(text: text, room: $0 - beside) } ?? 1)
    }

    private func textWidth(_ text: String, size: Double, weight: UIFont.Weight) -> Double {
        SeatLayerPickerCartBarRuler.width(
            text,
            size: size,
            weight: weight,
            category: rulerCategory
        )
    }

    /// The text size the scene's words are drawn at.
    private var rulerCategory: UIContentSizeCategory {
        UIContentSizeCategory(min(dynamicTypeSize, seatLayerPickerRailTypeCeiling))
    }

    // MARK: - Commands

    private func execute(_ action: SeatLayerPickerVenue3DAction) {
        if action == .back, let onBackToVenue {
            onBackToVenue()
            return
        }
        perform {
            guard let snapshot = controller.snapshot,
                  SeatLayerPickerImmersive.availability(
                      snapshot: snapshot,
                      bundle: controller.bundleInfo,
                      seatView: controller.seatView,
                      touchNavigation3D: controller.touchNavigation3D
                  ).venue3D,
                  let request = SeatLayerPickerImmersive.request(
                      for: action,
                      snapshot: snapshot
                  ) else { return }
            _ = try await controller.setBuyerView(
                request.view,
                flyToSeatId: request.flyToSeatId,
                resetView: request.resetView
            )
        }
    }

    /// Recentre arrives with a single spring spin.
    private func recentre() {
        if !reduceMotion {
            withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: false)) {
                recentreSpin += 360
            }
        }
        execute(.recentre)
    }

    private func openVenue360(_ seatId: String?) {
        perform {
            guard let seatId,
                  let snapshot = controller.snapshot,
                  snapshot.map.view3DTargetSeatId == seatId,
                  SeatLayerPickerImmersive.availability(
                      snapshot: snapshot,
                      bundle: controller.bundleInfo,
                      seatView: controller.seatView,
                      touchNavigation3D: controller.touchNavigation3D
                  ).seatViewAction else { return }
            let seat = snapshot.map.view3DTargetSeat
                ?? snapshot.selection.first { $0.id == seatId }
            _ = try await controller.openVenue360(seatId)
            if let seat { presentation.recordSeatViewOpened(seat) }
        }
    }

    private func toggleNavigation(from snapshot: SeatLayerPickerSnapshot) {
        let next = snapshot.map.view3DNavigationMode == "pan" ? "orbit" : "pan"
        perform {
            guard let current = controller.snapshot,
                  SeatLayerPickerImmersive.availability(
                      snapshot: current,
                      bundle: controller.bundleInfo,
                      seatView: controller.seatView,
                      touchNavigation3D: controller.touchNavigation3D
                  ).navigationMode else { return }
            _ = try await controller.setVenue3DNavigationMode(next)
        }
    }

    private func camera(_ action: CameraAction) {
        perform {
            let availability = SeatLayerPickerImmersive.availability(
                snapshot: controller.snapshot,
                bundle: controller.bundleInfo,
                seatView: controller.seatView,
                touchNavigation3D: controller.touchNavigation3D
            )
            switch action {
            case .zoomIn where availability.zoomIn:
                try await controller.zoomIn()
            case .zoomOut where availability.zoomOut:
                try await controller.zoomOut()
            case .fit where availability.zoomToFit:
                try await controller.zoomToFit()
            default:
                return
            }
        }
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do { try await action() }
            catch let error as SeatLayerError { controller.record(error) }
            catch { controller.record(.transport(error.localizedDescription)) }
        }
    }
}
#endif
