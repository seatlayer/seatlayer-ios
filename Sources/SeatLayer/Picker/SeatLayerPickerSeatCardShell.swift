#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// Where a seat card stands, as the layout around it says.
struct SeatLayerPickerCardPlace: Equatable {
    /// How tall the card may be; nil where no layout says.
    var room: SeatLayerPickerCardRoom?
    /// Whether it is a sheet on the foot of the screen.
    var docked = false
    /// What the screen keeps free at its foot, under a card that stands on it.
    var foot: Double = 0
}

private struct SeatLayerPickerCardPlaceKey: EnvironmentKey {
    static let defaultValue = SeatLayerPickerCardPlace()
}

extension EnvironmentValues {
    var seatLayerPickerCardPlace: SeatLayerPickerCardPlace {
        get { self[SeatLayerPickerCardPlaceKey.self] }
        set { self[SeatLayerPickerCardPlaceKey.self] = newValue }
    }
}

/// What a card's parts measure when nothing holds them back.
private struct SeatLayerPickerCardMeasure: Equatable {
    var width: Double = 0
    var words: Double = 0
    var foot: Double = 0

    var complete: Bool { width > 0 && words > 0 && foot > 0 }
}

private struct SeatLayerPickerCardMeasureKey: PreferenceKey {
    static let defaultValue = SeatLayerPickerCardMeasure()
    static func reduce(
        value: inout SeatLayerPickerCardMeasure,
        nextValue: () -> SeatLayerPickerCardMeasure
    ) {
        let next = nextValue()
        value.width = max(value.width, next.width)
        value.words = max(value.words, next.words)
        value.foot = max(value.foot, next.foot)
    }
}

/// A height that is laid out at every step of its animation, so that what stands
/// around the view moves with it as one, and a cut goes where its edge is.
struct SeatLayerPickerFoldingHeight: ViewModifier, Animatable {
    var height: Double
    var alignment: Alignment = .center

    var animatableData: Double {
        get { height }
        set { height = newValue }
    }

    func body(content: Content) -> some View {
        content.frame(height: max(0, height), alignment: alignment)
    }
}

/// A card over the map that asks one question: its box and its size, the view on
/// top, its words, its buttons, and the ways out of it.
///
/// On a phone it is a sheet across the foot of the screen where the picker's own
/// layout says so, and a card with a gutter anywhere else. The wide layout's
/// card stands beside its seat.
struct SeatLayerPickerCardShell<Picture: View, Head: View, Parts: View, Answer: View>: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardStyles) private var slots
    @Environment(\.seatLayerPickerCardPlace) private var place
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let palette: SeatLayerPickerPalette
    /// Whether it is the wide layout's card.
    let wide: Bool
    /// Whether what the card asks about is on the map behind it, and has to stay
    /// in sight of a card with a view.
    let overMap: Bool
    /// The room a layout of the app's own gives the card.
    let maxHeight: Double?
    /// The card's question, as one sentence.
    let spoken: String
    let identifier: String
    /// Every word the answer may show; the first is the one it shows now.
    let answerLabels: [String]
    /// Answers the card, for a screen reader's own list of actions.
    let onAnswer: () -> Void
    /// Leaves the card without an answer, and says whether it is left. Nil while
    /// the picker is busy.
    let onClose: (() async -> Bool)?
    /// The way to look first: on the view, or beside the answer without one.
    let look: SeatLayerPickerCardLook?
    /// Another way to answer. It stands beside the answer, with a view and without.
    var other: SeatLayerPickerCardLook?
    /// Whether the card opens with a view.
    let hasView: Bool
    @ViewBuilder let view: () -> Picture
    /// The first lines. They are told whether the way out stands beside them,
    /// and how wide they are.
    @ViewBuilder let head: (_ besideClose: Bool, _ width: Double?) -> Head
    /// What the card says under them, from top to bottom.
    @ViewBuilder let parts: () -> Parts
    @ViewBuilder let answer: () -> Answer

    /// The card's parts as last laid out.
    @State private var measure: SeatLayerPickerCardMeasure?
    /// The room in which the view had no place beside the words. In more than
    /// that it is tried again.
    @State private var noViewIn: Double?
    /// How far down the buyer has pushed the card, in points.
    @State private var drag: Double = 0
    @AccessibilityFocusState private var focusOnAnswer: Bool

    var body: some View {
        card
            .frame(maxWidth: maxWidth)
            .padding(.horizontal, gutter)
            .offset(y: pushed)
            .gesture(push, including: wide ? .subviews : .all)
            .dynamicTypeSize(...seatLayerPickerCardTypeCeiling)
            // A dialog, in every sense the platform has one: it names itself, it
            // owns the focus while it is up, and the map behind it is hidden.
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityLabel(spoken)
            .accessibilitySortPriority(100)
            // Both answers, reachable without hunting for the buttons: a rotor
            // action is how a screen-reader buyer says yes or no to a card they
            // have just been read.
            .accessibilityAction(named: Text(answerLabels.first ?? "")) { onAnswer() }
            .accessibilityAction(named: Text(style.strings.text(.cancel))) { close() }
            .accessibilityAction(.escape) { close() }
            .accessibilityIdentifier(identifier)
            .onAppear {
                controller.emitHaptic(.cardArrived)
                // The focus lands on the answer the card exists to collect, not
                // on the way out of it. Drawn order is the other way round.
                focusOnAnswer = true
            }
            .onDisappear {
                // The map is what the buyer came back to.
                UIAccessibility.post(notification: .layoutChanged, argument: nil)
            }
    }

    private var card: some View {
        let plan = self.plan
        let drops = wantsView && plan?.view == 0
        let viewUp = wantsView && !drops
        return SeatLayerPickerCardSurface(palette: palette, style: slots.confirmCard, docked: docked) {
            VStack(spacing: 0) {
                picture(shown: viewUp, height: viewUp ? plan?.view ?? viewHeight : 0)
                words(besideClose: !viewUp, plan: plan)
                foot(look: other ?? (viewUp ? nil : look))
            }
            .overlay(alignment: .topTrailing) {
                SeatLayerPickerCardClose(
                    name: style.strings.text(.cancel),
                    onPicture: viewUp,
                    palette: palette,
                    style: slots.secondaryButton,
                    action: onClose == nil ? nil : { close() }
                )
                .padding(viewUp ? SeatLayerPickerSizeTokens.confirmViewInset : 4)
            }
            .background { reporting { SeatLayerPickerCardMeasure(width: Double($0.width)) } }
        }
        .onPreferenceChange(SeatLayerPickerCardMeasureKey.self) { measured in
            if measured.complete, measured != measure { measure = measured }
        }
        // A card that has just been measured is built again without the view it
        // has no room for: the first lines and the buttons change with it.
        .onChange(of: drops ? viewRoom : nil) { room in
            if let room { noViewIn = room }
        }
        // Nothing is drawn before the parts have their size.
        .opacity(measure == nil ? 0 : 1)
        // The frame of a picture that does not come folds.
        .animation(
            seatLayerPickerAnimation(.thumbOut, reduceMotion: reduceMotion, curve: .easeExit),
            value: hasView
        )
    }

    // MARK: - The parts

    /// The view's place. It keeps its quiet ground while it folds.
    private func picture(shown: Bool, height: Double) -> some View {
        ZStack {
            palette.quietGround
            if shown { view() }
        }
        .modifier(SeatLayerPickerFoldingHeight(height: height))
        .clipped()
        .accessibilityHidden(!shown)
    }

    @ViewBuilder
    private func words(besideClose: Bool, plan: SeatLayerPickerCardPlan?) -> some View {
        let text = VStack(alignment: .leading, spacing: SeatLayerPickerSizeTokens.confirmBodyGap) {
            head(besideClose, measure.map { $0.width - 2 * SeatLayerPickerSizeTokens.confirmBodyPadX })
            parts()
        }
        .padding(.horizontal, SeatLayerPickerSizeTokens.confirmBodyPadX)
        .padding(.top, besideClose
            ? SeatLayerPickerSizeTokens.confirmBodyPadTopBare
            : SeatLayerPickerSizeTokens.confirmBodyPadTop)
        .padding(.bottom, SeatLayerPickerSizeTokens.confirmBodyPadBottom)
        .fixedSize(horizontal: false, vertical: true)
        .background { reporting { SeatLayerPickerCardMeasure(words: Double($0.height)) } }
        // Half a point is a rounding of the layout, not a hidden row.
        if let plan, let measure, measure.words > plan.words + 0.5 {
            SeatLayerPickerCardScroll(
                ceiling: plan.words,
                ground: seatLayerPickerCardGround(slots.confirmCard, palette: palette)
            ) { text }
        } else {
            // Words that fit are no list: a push down on them moves the card.
            text
        }
    }

    private func foot(look: SeatLayerPickerCardLook?) -> some View {
        SeatLayerPickerCardGo(
            answerLabels: answerLabels,
            look: look,
            width: measure?.width,
            foot: docked ? place.foot : 0,
            palette: palette,
            lookStyle: slots.secondaryButton
        ) {
            answer().accessibilityFocused($focusOnAnswer)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background { reporting { SeatLayerPickerCardMeasure(foot: Double($0.height)) } }
    }

    private func reporting(
        _ size: @escaping (CGSize) -> SeatLayerPickerCardMeasure
    ) -> some View {
        GeometryReader { part in
            Color.clear.preference(key: SeatLayerPickerCardMeasureKey.self, value: size(part.size))
        }
    }

    // MARK: - Its size

    private var docked: Bool { !wide && place.docked }

    private var maxWidth: Double {
        if docked { return SeatLayerPickerSizeTokens.confirmSheetMaxWidth }
        return wide
            ? SeatLayerPickerSizeTokens.confirmCardWideMaxWidth
            : SeatLayerPickerSizeTokens.confirmCardMaxWidth
    }

    private var gutter: Double {
        docked || wide ? 0 : SeatLayerPickerSizeTokens.confirmCardGutter
    }

    private var viewHeight: Double {
        wide
            ? SeatLayerPickerSizeTokens.confirmViewWideHeight
            : SeatLayerPickerSizeTokens.confirmPhotoHeight
    }

    /// How tall the card may be. Never less than its first lines, one more and
    /// its button need above what the screen keeps free at its foot.
    private var room: Double {
        max(
            Double(seatLayerPickerCardScaled(
                SeatLayerPickerSizeTokens.minimumHitTarget * 4,
                dynamicTypeSize: dynamicTypeSize
            )) + place.foot,
            maxHeight
                ?? place.room?.words
                ?? Double(UIScreen.main.bounds.height) * seatLayerConfirmCardMaxHeightShare
        )
    }

    /// How tall it may be with a view: that is no reason to hide the seat.
    private var viewRoom: Double {
        guard overMap, maxHeight == nil, let room = place.room?.withView else { return self.room }
        return min(self.room, room)
    }

    private var wantsView: Bool {
        guard hasView else { return false }
        guard let noViewIn else { return true }
        return viewRoom > noViewIn
    }

    private var plan: SeatLayerPickerCardPlan? {
        guard let measure else { return nil }
        return seatLayerPickerCardPlan(
            room: room,
            viewRoom: viewRoom,
            foot: measure.foot,
            words: measure.words,
            view: wantsView ? viewHeight : nil,
            viewMinimum: SeatLayerPickerSizeTokens.confirmViewMinHeight
        )
    }

    // MARK: - The ways out

    /// How far the card stands from its place while it is pushed.
    private var pushed: Double {
        // A sheet has nothing under it to show.
        docked && drag < 0 ? 0 : seatLayerPickerCardRubberBand(drag)
    }

    /// Pushing the card down is a way out of it. It follows the finger until
    /// letting go is enough and then goes stiff, with reduced motion too: this
    /// is the buyer's own movement.
    private var push: some Gesture {
        DragGesture()
            .onChanged { value in
                guard onClose != nil else { return }
                drag = Double(value.translation.height)
            }
            .onEnded { value in
                let pushedAway = seatLayerPickerCardDragDismisses(
                    drag: drag,
                    velocity: Double(value.predictedEndTranslation.height - value.translation.height)
                )
                if pushedAway, onClose != nil { close() } else { settle() }
            }
    }

    private func settle() {
        guard drag != 0 else { return }
        withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion)) { drag = 0 }
    }

    /// A card that stays, because the page said no, goes back to its place.
    private func close() {
        guard let onClose else { return }
        Task { @MainActor in
            if await !onClose() { settle() }
        }
    }
}
#endif
