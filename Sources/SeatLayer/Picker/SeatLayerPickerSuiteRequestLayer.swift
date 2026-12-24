#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// The card of a suite sold on request in the ready-made layout, at the foot
/// of the map at every width, with the map moved out from beneath it.
///
/// Unlike a seat's card it covers nothing: there is no glass and no wash, and a
/// press beside it takes it down and still reaches the page, so another seat
/// opens its card in the same go.
///
/// It draws nothing at all when no suite is asked for.
struct SeatLayerPickerSuiteRequestLayer: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The band the picker's own chrome stands on above the map.
    let topInset: Double
    /// The band it stands on below the map.
    let bottomInset: Double

    /// Where the card was last laid out in this layer.
    @State private var cardFrame: CGRect = .zero
    @StateObject private var lift = SeatLayerPickerSeatLiftBox()

    var body: some View {
        GeometryReader { geometry in
            let asked = seatLayerPickerAskedSuite(controller, options: style.options)
            let area = geometry.size
            ZStack(alignment: .topLeading) {
                SeatLayerPickerMapPress(
                    listens: asked != nil && !controller.suiteFormOpen,
                    spared: cardFrame,
                    onPress: { dismissByPress() }
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                if let asked {
                    let cardTop = top(in: area)
                    card(cardTop: cardTop, area: area)
                        .task(id: liftKey(asked, area: area, cardTop: cardTop)) {
                            syncLift(asked, area: area, cardTop: cardTop)
                            // The lift waits until it has seen the map at one
                            // height twice, and the page sends no snapshot for
                            // a suite that is asked for.
                            try? await Task.sleep(nanoseconds: 60_000_000)
                            guard !Task.isCancelled else { return }
                            syncLift(asked, area: area, cardTop: cardTop)
                        }
                }
            }
            .coordinateSpace(name: seatLayerPickerSuiteCardSpace)
            .onPreferenceChange(SeatLayerPickerSuiteCardFrameKey.self) { frame in
                cardFrame = frame
            }
            .onChange(of: asked?.id) { suiteId in
                // The map goes back to where the buyer had it.
                if suiteId == nil { lift.release() }
            }
            .onChange(of: inVenue) { inVenue in
                if inVenue { lift.release() }
            }
        }
        .animation(
            seatLayerPickerAnimation(.cardEnter, reduceMotion: reduceMotion, curve: .spring),
            value: controller.suiteRequest?.id
        )
        .onDisappear {
            // The picker is going away: there is nothing left to pan on.
            lift.forget()
        }
    }

    /// Whether the 3D venue, not the flat map, is under the card.
    private var inVenue: Bool {
        controller.snapshot?.map.isVenue3D == true
    }

    private var cardHeight: Double { Double(cardFrame.height) }

    private func top(in area: CGSize) -> Double {
        seatLayerConfirmCardTop(
            card: CGSize(width: 0, height: cardHeight),
            area: area,
            topInset: topInset,
            bottomInset: bottomInset,
            restInset: inVenue
                ? SeatLayerPickerSizeTokens.confirmCardImmersiveRestInset
                : seatLayerConfirmCardRestInset
        )
    }

    private func card(cardTop: Double, area: CGSize) -> some View {
        SeatLayerPickerPartHost(.suiteRequest) {
            SeatLayerSuiteRequestCard(
                maxHeight: seatLayerConfirmCardRoom(
                    mapHeight: Double(area.height),
                    topInset: topInset,
                    bottomInset: bottomInset
                )
            )
        }
        .background {
            GeometryReader { card in
                Color.clear.preference(
                    key: SeatLayerPickerSuiteCardFrameKey.self,
                    value: card.frame(in: .named(seatLayerPickerSuiteCardSpace))
                )
            }
        }
        .seatLayerPickerMapChromeRegion("suiteCard")
        .frame(maxWidth: .infinity)
        // The height is zero on the first pass, which would put the card at the
        // foot of the map for one frame; it is drawn once it has been measured.
        .offset(y: cardHeight > 0 ? cardTop : area.height)
        .opacity(cardHeight > 0 ? 1 : 0)
        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
    }

    private func dismissByPress() {
        guard controller.suiteRequest != nil else { return }
        controller.emitHaptic(.cardCancelled)
        controller.leaveSuiteRequest()
    }

    // MARK: - The lift

    /// Everything a lift depends on, as one value, so it is asked again when
    /// any of them moves and never asked twice for the same question.
    private func liftKey(
        _ asked: SeatLayerPickerSuiteRequest,
        area: CGSize,
        cardTop: Double
    ) -> String {
        [
            asked.seatId,
            String(format: "%.0f", area.height),
            String(format: "%.0f", cardTop),
            String(controller.snapshot?.revision ?? -1),
            presentation.mapMayMove ? "1" : "0",
            inVenue ? "3d" : "map",
        ].joined(separator: "|")
    }

    private func syncLift(
        _ asked: SeatLayerPickerSuiteRequest,
        area: CGSize,
        cardTop: Double
    ) {
        guard cardHeight > 0, !inVenue, presentation.mapMayMove else { return }
        lift.sync(
            seatId: asked.seatId,
            mapHeight: Double(area.height),
            top: topInset,
            bottom: bottomInset,
            sheet: seatLayerConfirmSheetBand(
                cardTop: cardTop,
                area: area,
                topInset: topInset
            ),
            revision: controller.snapshot?.revision ?? -1,
            controller: controller
        )
    }
}

/// The layer's own coordinate space, in which the card's place is measured.
private let seatLayerPickerSuiteCardSpace = "seatlayer.picker.suite"

private struct SeatLayerPickerSuiteCardFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

/// Hears a press on the map without taking it: the page gets every touch as if
/// nothing listened.
private struct SeatLayerPickerMapPress: UIViewRepresentable {
    /// Whether a press is heard at all.
    let listens: Bool
    /// The part of this view whose presses are its own, in its coordinates.
    let spared: CGRect
    let onPress: () -> Void

    func makeUIView(context: Context) -> SeatLayerPickerMapPressView {
        let view = SeatLayerPickerMapPressView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: SeatLayerPickerMapPressView, context: Context) {
        uiView.spared = spared
        uiView.onPress = onPress
        uiView.press.isEnabled = listens
    }
}

/// Covers the map and takes no touch. The recognizer sits on the view of the
/// controller around it, which holds the page's web view too, so it sees the
/// touches the web view is given.
private final class SeatLayerPickerMapPressView: UIView, UIGestureRecognizerDelegate {
    var spared: CGRect = .zero
    var onPress: () -> Void = {}
    let press = UITapGestureRecognizer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        press.addTarget(self, action: #selector(pressed))
        press.cancelsTouchesInView = false
        press.delaysTouchesEnded = false
        press.isEnabled = false
        press.delegate = self
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        press.view?.removeGestureRecognizer(press)
        guard let window else { return }
        (controllerView ?? window).addGestureRecognizer(press)
    }

    /// The view of the nearest controller around this one.
    private var controllerView: UIView? {
        var responder: UIResponder? = next
        while let current = responder {
            if let controller = current as? UIViewController { return controller.view }
            responder = current.next
        }
        return nil
    }

    @objc private func pressed() { onPress() }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldReceive touch: UITouch
    ) -> Bool {
        let point = touch.location(in: self)
        return bounds.contains(point) && !spared.contains(point)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}
#endif
