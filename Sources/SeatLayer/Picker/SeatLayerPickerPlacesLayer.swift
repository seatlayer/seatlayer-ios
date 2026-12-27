#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The card of a standing area in the ready-made layout, or the prompt of a table
/// where the seat card does not ask about it, and what is drawn over the map
/// behind it.
///
/// On a phone it is the seat card's sheet on the foot of the screen, over the
/// same veil. An area has no one place on the map, so the veil has no hole.
/// Beside the wide layout's panel the card stands in the middle of the map, over
/// the wash. The 3D scene keeps its colours in both. A press beside the card
/// puts it away.
///
/// It draws nothing at all when there is no prompt.
struct SeatLayerPickerPlacesLayer: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardStyles) private var slots
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.seatLayerPickerOwnSheetHeight) private var ownSheetHeight

    let prompt: SeatLayerPickerPrompt?
    /// The bands the picker's own chrome stands on, above and below the map.
    let topInset: Double
    let bottomInset: Double
    /// How far the foot of the screen is under the foot of the map, for a card
    /// that stands on it. Nil for one in the middle of the map.
    let screenFoot: Double?

    @State private var cardHeight: Double = 0

    var body: some View {
        GeometryReader { geometry in
            let home = SeatLayerPickerCardHome(
                area: geometry.size,
                topInset: topInset,
                bottomInset: bottomInset,
                screenFoot: screenFoot
            )
            ZStack(alignment: .topLeading) {
                if let prompt {
                    ground(area: geometry.size)
                        .transition(.opacity)
                    card(prompt, home: home)
                        .id(prompt.id)
                        .transition(seatLayerPickerCardTransition(reduceMotion: reduceMotion))
                }
            }
            .onPreferenceChange(SeatLayerPickerCardHeightKey.self) { height in
                cardHeight = height
            }
            .preference(
                key: SeatLayerPickerCardCoverKey.self,
                value: prompt == nil || screenFoot == nil ? 0 : home.cover(cardHeight: cardHeight)
            )
        }
        .animation(
            seatLayerPickerAnimation(.cardEnter, reduceMotion: reduceMotion),
            value: prompt?.id
        )
    }

    /// Whether the 3D venue, not the flat map, is under the card.
    private var inVenue: Bool {
        controller.snapshot?.map.isVenue3D == true
    }

    @ViewBuilder
    private func ground(area: CGSize) -> some View {
        if inVenue {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { leave() }
                .accessibilityHidden(true)
        } else if screenFoot == nil {
            resolveSeatLayerPickerPalette(
                style: style,
                colorScheme: colorScheme,
                snapshot: controller.snapshot
            )
            .background
            .opacity(SeatLayerPickerTransparency.scrimOpacity(
                requested: 0.48,
                reduceTransparency: reduceTransparency
            ))
            .contentShape(Rectangle())
            .onTapGesture { leave() }
            .accessibilityHidden(true)
        } else {
            SeatLayerPickerSpotlight(
                seatPoint: nil,
                anchorDy: 0,
                focus: controller.focusPoint,
                seatId: "",
                light: seatLayerPickerSeatLight(pressed: nil, others: []),
                tint: slots.scrim,
                sheetTop: ownSheetHeight > 0 ? Double(area.height) - ownSheetHeight : nil,
                onPress: { leave() }
            )
            .frame(width: area.width, height: area.height)
            .clipped()
        }
    }

    @ViewBuilder
    private func card(_ prompt: SeatLayerPickerPrompt, home: SeatLayerPickerCardHome) -> some View {
        let measured = part(prompt)
            .background {
                GeometryReader { card in
                    Color.clear.preference(
                        key: SeatLayerPickerCardHeightKey.self,
                        value: card.size.height
                    )
                }
            }
        if screenFoot == nil {
            let room = max(0, Double(home.area.height) - topInset - bottomInset
                - SeatLayerPickerSizeTokens.confirmCardTopInset * 2)
            measured
                .environment(
                    \.seatLayerPickerCardPlace,
                    SeatLayerPickerCardPlace(
                        room: SeatLayerPickerCardRoom(words: room, withView: room)
                    )
                )
                .frame(width: home.area.width, height: home.area.height)
        } else {
            measured
                .environment(\.seatLayerPickerCardPlace, home.place)
                .seatLayerPickerStandsAtFoot(home)
        }
    }

    @ViewBuilder
    private func part(_ prompt: SeatLayerPickerPrompt) -> some View {
        switch prompt {
        case .generalAdmission(let area):
            SeatLayerPickerPartHost(.generalAdmissionPrompt) {
                SeatLayerPickerGeneralAdmissionPrompt(area: area)
            }
        case .table(let table):
            SeatLayerPickerPartHost(.tablePrompt) {
                SeatLayerPickerTablePrompt(table: table)
            }
        }
    }

    private func leave() {
        guard !presentation.answeringPrompt else { return }
        controller.emitHaptic(.cardCancelled)
        Task { @MainActor in await presentation.leavePrompt() }
    }
}
#endif
