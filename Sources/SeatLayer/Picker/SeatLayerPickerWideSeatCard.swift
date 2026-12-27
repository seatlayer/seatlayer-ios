#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The wide layout's seat card, beside the seat it asks about.
///
/// The map keeps its colours: the page itself pales what the question is not
/// about, and a card that points at its seat needs no wash behind it. Where the
/// page reports no place for the seat, the card stands in the middle of the
/// map over the wash. In the 3D venue, which reports no such place either, it
/// rests at the foot of the scene and nothing is drawn over the picture.
struct SeatLayerPickerWideSeatCardLayer: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The bands the picker's own chrome stands on, above and below.
    let topInset: Double
    let bottomInset: Double

    var body: some View {
        let subject = seatLayerPickerCardQuestion(
            presentation: presentation,
            controller: controller,
            options: style.options
        )
        ZStack {
            if let subject {
                SeatLayerPickerWideSeatCard(
                    subject: subject,
                    focus: controller.focusPoint,
                    topInset: topInset,
                    bottomInset: bottomInset
                )
                .transition(seatLayerPickerCardTransition(reduceMotion: reduceMotion))
            }
            // A tap beside the card reaches the page as well on this platform,
            // unless the page is told first that the map is covered.
            SeatLayerPickerMapCover(key: "seat-card", active: subject != nil)
        }
        .animation(
            seatLayerPickerAnimation(.cardEnter, reduceMotion: reduceMotion),
            value: subject?.id
        )
        .seatLayerPickerNamesSeat(of: subject)
    }
}

private struct SeatLayerPickerWideSeatCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let subject: SeatLayerPickerCardSubject
    @ObservedObject var focus: SeatLayerPickerFocusPoint
    let topInset: Double
    let bottomInset: Double

    /// The card as last laid out. Nothing is drawn before, so it never shows in
    /// one place and jumps to another.
    @State private var card: CGSize = .zero

    var body: some View {
        GeometryReader { geometry in
            let seat = seatPoint
            ZStack(alignment: .topLeading) {
                ground(washed: seat == nil && !inVenue)
                    .contentShape(Rectangle())
                    .onTapGesture { giveBack() }
                    .accessibilityHidden(true)
                SeatLayerPickerPartHost(.seatConfirmation) {
                    SeatLayerPickerSeatConfirmation()
                }
                .environment(\.seatLayerPickerCardSubject, subject)
                .environment(
                    \.seatLayerPickerCardPlace,
                    SeatLayerPickerCardPlace(room: room(in: geometry.size, seat: seat))
                )
                .environment(\.layoutDirection, layoutDirection)
                .background {
                    GeometryReader { measured in
                        Color.clear.preference(
                            key: SeatLayerPickerWideCardSizeKey.self,
                            value: measured.size
                        )
                    }
                }
                .offset(place(in: geometry.size, seat: seat))
                .opacity(card == .zero ? 0 : 1)
                .seatLayerPickerTellsScene(inVenue && card != .zero ? SeatLayerPickerSceneCover(
                    seatId: subject.seat.id,
                    covered: seatLayerConfirmSheetBand(
                        cardTop: Double(place(in: geometry.size, seat: nil).height),
                        area: geometry.size,
                        topInset: topInset
                    ),
                    mapHeight: Double(geometry.size.height)
                ) : nil)
                .accessibilitySortPriority(100)
            }
            // The page reports places from the map's left edge, whichever way
            // the picker is read.
            .environment(\.layoutDirection, .leftToRight)
        }
        .onPreferenceChange(SeatLayerPickerWideCardSizeKey.self) { measured in
            if measured != .zero, measured != card { card = measured }
        }
    }

    @ViewBuilder
    private func ground(washed: Bool) -> some View {
        if washed {
            resolveSeatLayerPickerPalette(
                style: style,
                colorScheme: colorScheme,
                snapshot: controller.snapshot
            ).background.opacity(SeatLayerPickerTransparency.scrimOpacity(
                requested: 0.48,
                reduceTransparency: reduceTransparency
            ))
        } else {
            Color.clear
        }
    }

    private var inVenue: Bool { controller.snapshot?.map.isVenue3D == true }

    /// The page's newest report, or the place the seat was tapped at.
    private var seatPoint: CGPoint? {
        guard !inVenue else { return nil }
        return focus.point(for: subject.seat.id)
            ?? seatLayerPickerSeatPoint(of: subject.seat, controller: controller)
    }

    /// What a table takes of the map. A second press names the table without it:
    /// the snapshot still knows that.
    private var table: CGSize? {
        let id = subject.seat.id
        let drawn = controller.snapshot?.selection.first { $0.id == id } ?? subject.seat
        guard let size = drawn.screenSize, size.isComplete,
              let width = size.width, let height = size.height else { return nil }
        return CGSize(width: width, height: height)
    }

    /// How tall the card may be. Beside its seat it covers nothing it asks
    /// about, with a view or without one.
    private func room(in map: CGSize, seat: CGPoint?) -> SeatLayerPickerCardRoom {
        let room = seat.map { seatLayerPickerCardRoomBesideSeat(map: map, seat: $0, table: table) }
            ?? max(0, Double(map.height) - topInset - bottomInset
                - SeatLayerPickerSizeTokens.confirmCardTopInset * 2)
        return SeatLayerPickerCardRoom(words: room, withView: room)
    }

    private func place(in map: CGSize, seat: CGPoint?) -> CGSize {
        let at: CGPoint
        if let seat {
            at = seatLayerPickerCardBesideSeat(card: card, map: map, seat: seat, table: table)
        } else if inVenue {
            at = CGPoint(
                x: max(0, (map.width - card.width) / 2),
                y: seatLayerConfirmCardTop(
                    card: card,
                    area: map,
                    topInset: topInset,
                    bottomInset: bottomInset
                )
            )
        } else {
            at = seatLayerPickerCardInTheMiddle(card: card, map: map)
        }
        return CGSize(width: at.x, height: at.y)
    }

    /// A press beside the card gives the seat back. Over a seat already in the
    /// cart it only puts the question away.
    private func giveBack() {
        // A card that says "Added" is on its way out already.
        guard !subject.added else { return }
        controller.emitHaptic(.cardCancelled)
        Task { @MainActor in
            if subject.question == .add {
                guard await presentation.cancelPending() else { return }
            }
            presentation.dismissCandidate()
        }
    }
}

private struct SeatLayerPickerWideCardSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

/// Where the page says a seat sits on the map, or nil when it reports no point
/// at all: an older page, or a seat off the current camera.
@MainActor
func seatLayerPickerSeatPoint(
    of seat: SelectedSeat,
    controller: SeatLayerPickerController
) -> CGPoint? {
    guard controller.supports(capability: seatLayerScreenPointCapability),
          let point = seat.screenPoint,
          // Half a point would aim at the map's top-left corner rather than at
          // the seat.
          point.isComplete,
          let x = point.x,
          let y = point.y else { return nil }
    return CGPoint(x: x, y: y)
}
#endif
