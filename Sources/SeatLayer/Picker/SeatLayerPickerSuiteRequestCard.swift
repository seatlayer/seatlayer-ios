#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// The suite the buyer has pressed, which the organizer sells on request.
///
/// It draws `SeatLayerPickerController.suiteRequest` and nothing without one.
/// Its button opens the form over the whole screen, and the form sends the
/// request; × takes the card down. The ready-made layout places it at the foot
/// of the map. In a layout of your own, put it over the map and switch on
/// `SeatLayerPickerOptions.suiteRequests`.
public struct SeatLayerSuiteRequestCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerBlockedRegionsReporter) private var regions
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    private let request: SeatLayerPickerSuiteRequest?
    private let maxHeight: Double?

    /// The form while it is over the screen.
    @State private var opened: SeatLayerPickerOpenSuiteForm?

    /// - Parameters:
    ///   - request: the suite on the card, or nil for the controller's own.
    ///   - maxHeight: the room a layout gives the card, in points (see
    ///     `seatLayerConfirmCardRoom`). Without it the card takes at most 72% of
    ///     the screen. Past the room, the notes scroll inside the card.
    public init(request: SeatLayerPickerSuiteRequest? = nil, maxHeight: Double? = nil) {
        self.request = request
        self.maxHeight = maxHeight
    }

    public var body: some View {
        // A stack, so that the form has something to stay on when the card
        // under it goes.
        ZStack {
            if let shown {
                SeatLayerPickerSuiteCard(
                    request: shown,
                    form: controller.suiteForm,
                    maxHeight: maxHeight,
                    onAsk: { openForm(shown) }
                )
                .id(shown.id)
            }
        }
        .fullScreenCover(item: $opened) { page in formPage(page) }
        .onDisappear { guardMap(false) }
    }

    private var shown: SeatLayerPickerSuiteRequest? {
        guard !style.options.readOnly,
              controller.seatView?.hasContent != true else { return nil }
        return request ?? controller.suiteRequest
    }

    // MARK: - The form

    private func formPage(_ page: SeatLayerPickerOpenSuiteForm) -> some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        return SeatLayerPickerSuiteFormPage(
            request: page.request,
            form: page.form,
            onClosed: { closed(page) }
        )
        .environmentObject(controller)
        .environmentObject(presentation)
        .environment(\.seatLayerPickerStyle, style)
        .environment(\.layoutDirection, layoutDirection)
        .preferredColorScheme(palette.dark ? .dark : .light)
    }

    private func openForm(_ asked: SeatLayerPickerSuiteRequest) {
        guard opened == nil else { return }
        controller.suiteFormOpen = true
        guardMap(true)
        // The form brings its own motion; the system's cover has none.
        withoutMotion {
            opened = SeatLayerPickerOpenSuiteForm(request: asked, form: controller.suiteForm)
        }
    }

    private func closed(_ page: SeatLayerPickerOpenSuiteForm) {
        guardMap(false)
        withoutMotion { opened = nil }
        // The organizer has it: the card would only ask again.
        if page.form.sent, controller.suiteForm === page.form {
            controller.leaveSuiteRequest()
        }
    }

    private func withoutMotion(_ change: () -> Void) {
        var still = Transaction(animation: nil)
        still.disablesAnimations = true
        withTransaction(still, change)
    }

    /// The press that closes the form can reach the page too.
    private func guardMap(_ blocked: Bool) {
        guard let regions else { return }
        let screen = UIScreen.main.bounds
        regions.cover(
            "suiteForm",
            blocked
                ? SeatLayerBlockedRegion(
                    x: 0,
                    y: 0,
                    w: Double(screen.width),
                    h: Double(screen.height)
                )
                : nil
        )
    }
}

/// What the form was opened for. It keeps both until the form is gone, so a
/// suite that goes first does not change the form on its way out.
private struct SeatLayerPickerOpenSuiteForm: Identifiable {
    let request: SeatLayerPickerSuiteRequest
    let form: SeatLayerPickerSuiteForm

    var id: String { request.id }
}

/// The card's height and its notes', from one layout pass.
private struct SeatLayerPickerSuiteCardMeasure: Equatable {
    var card: Double = 0
    var notes: Double = 0
}

private struct SeatLayerPickerSuiteCardMeasureKey: PreferenceKey {
    static let defaultValue = SeatLayerPickerSuiteCardMeasure()
    static func reduce(
        value: inout SeatLayerPickerSuiteCardMeasure,
        nextValue: () -> SeatLayerPickerSuiteCardMeasure
    ) {
        let next = nextValue()
        value.card = max(value.card, next.card)
        value.notes = max(value.notes, next.notes)
    }
}

/// The phone's seat card for one suite: no price, and a press that opens a form
/// where a seat's would fill the cart.
private struct SeatLayerPickerSuiteCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardStyles) private var slots
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let request: SeatLayerPickerSuiteRequest
    @ObservedObject var form: SeatLayerPickerSuiteForm
    /// The room the layout gives the card; 72% of the screen without one.
    let maxHeight: Double?
    let onAsk: () -> Void

    /// Whether the buyer has found this card yet.
    @State private var touched = false
    /// How far down the buyer has pushed the card, in points.
    @State private var drag: Double = 0
    /// The card and its notes as last laid out.
    @State private var measure = SeatLayerPickerSuiteCardMeasure()
    /// The first note row's height: the least the notes ever show.
    @State private var firstNoteRow: Double?
    @AccessibilityFocusState private var focusOnPrimary: Bool

    var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        SeatLayerPickerCardSurface(palette: palette, style: slots.confirmCard) {
            face(palette: palette)
        }
        .frame(maxWidth: maxWidth)
        .padding(.horizontal, SeatLayerPickerSizeTokens.confirmCardGutter)
        .offset(y: seatLayerPickerCardRubberBand(drag))
        .gesture(push)
        .simultaneousGesture(TapGesture().onEnded { touched = true })
        .dynamicTypeSize(...seatLayerPickerCardTypeCeiling)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(style.strings.text(
            .seatIdentity,
            replacing: ["parts": request.spokenParts.joined(separator: ", ")]
        ))
        .accessibilitySortPriority(100)
        .accessibilityAction(named: Text(request.askText)) { ask() }
        .accessibilityAction(named: Text(style.strings.text(.cancel))) { close() }
        .accessibilityIdentifier("seatlayer-suite-request")
        .onChange(of: form.sent) { sent in if sent { onAsk() } }
        .onAppear {
            controller.emitHaptic(.cardArrived)
            focusOnPrimary = true
            // Sent after the buyer had gone back to the card: they are told all
            // the same.
            if form.sent { onAsk() }
        }
        .onDisappear {
            // The map is what the buyer came back to.
            UIAccessibility.post(notification: .layoutChanged, argument: nil)
        }
    }

    private func face(palette: SeatLayerPickerPalette) -> some View {
        VStack(spacing: 0) {
            SeatLayerPickerSeatCardHead(
                place: request.place,
                color: categoryColor ?? palette.accent,
                categoryName: request.kindText,
                price: nil,
                palette: palette,
                strings: style.strings,
                priceWords: request.priceText
            )
            if !notes.isEmpty { noteList(palette: palette) }
            answers(palette: palette)
        }
        .background {
            GeometryReader { frame in
                Color.clear.preference(
                    key: SeatLayerPickerSuiteCardMeasureKey.self,
                    value: SeatLayerPickerSuiteCardMeasure(card: frame.size.height)
                )
            }
        }
        .onPreferenceChange(SeatLayerPickerSuiteCardMeasureKey.self) { measured in
            guard measured.card.isFinite, measured.notes.isFinite else { return }
            measure = measured
        }
    }

    private func noteList(palette: SeatLayerPickerPalette) -> some View {
        SeatLayerPickerCardScroll(
            ceiling: noteCeiling,
            ground: seatLayerPickerCardGround(slots.confirmCard, palette: palette)
        ) {
            SeatLayerPickerSeatNotes(rows: notes)
        }
        .background {
            GeometryReader { frame in
                Color.clear.preference(
                    key: SeatLayerPickerSuiteCardMeasureKey.self,
                    value: SeatLayerPickerSuiteCardMeasure(notes: frame.size.height)
                )
            }
        }
        .onPreferenceChange(SeatLayerPickerFirstNoteRowKey.self) { row in
            firstNoteRow = row > 0 ? row : nil
        }
    }

    // MARK: - The answers

    private func answers(palette: SeatLayerPickerPalette) -> some View {
        SeatLayerPickerCardAnswers(
            closeName: style.strings.text(.cancel),
            onClose: { close() },
            look: look,
            extra: nil,
            primaryLabels: [request.askText],
            height: actionHeight,
            palette: palette,
            closeStyle: slots.secondaryButton
        ) {
            SeatLayerPickerAddSeatButton(
                label: request.askText,
                palette: palette,
                style: slots.primaryButton,
                destructive: false,
                added: false,
                invite: seatLayerPickerCardInvites(
                    removing: false,
                    touched: touched,
                    still: reduceMotion || SeatLayerPickerMotion.capturing
                ),
                onInviteEnd: { touched = true },
                action: { ask() },
                tick: false
            )
            .accessibilityFocused($focusOnPrimary)
        }
        .padding(.horizontal, 10)
        // The line that names the suite brings air of its own.
        .padding(.top, notes.isEmpty ? 0 : 10)
        .padding(.bottom, 10)
    }

    /// The one way to look first: the venue in 3D, and inside it, or where the
    /// venue has none, the view from the seat that was pressed.
    private var look: SeatLayerPickerCardLook? {
        let busy = presentation.actionInFlight
        let seatId = request.seatId
        if !immersive, venue3DAvailable {
            return SeatLayerPickerCardLook(
                symbol: "cube",
                label: style.strings.text(.seeItIn3D),
                name: style.strings.text(.seeItIn3D),
                action: busy ? nil : { showIn3D(seatId) }
            )
        }
        guard seatViewAvailable else { return nil }
        return SeatLayerPickerCardLook(
            symbol: "eye",
            label: style.strings.text(.viewFromHere),
            name: style.strings.text(.viewFromThisSeat),
            action: busy ? nil : { showViewFrom(seatId) }
        )
    }

    private func showIn3D(_ seatId: String) {
        runPickerAction(controller) {
            _ = try await controller.setBuyerView("venue3d", flyToSeatId: seatId)
        }
    }

    private func showViewFrom(_ seatId: String) {
        runPickerAction(controller) {
            _ = try await controller.openSeatView(seatId)
        }
    }

    private func ask() {
        touched = true
        onAsk()
    }

    private func close() {
        guard controller.suiteRequest != nil else { return }
        controller.emitHaptic(.cardCancelled)
        controller.leaveSuiteRequest()
    }

    /// Pushing the card down closes it, as it does a seat's.
    private var push: some Gesture {
        DragGesture()
            .onChanged { value in
                touched = true
                drag = value.translation.height
            }
            .onEnded { value in
                if seatLayerPickerCardDragDismisses(
                    drag: drag,
                    velocity: value.predictedEndTranslation.height - value.translation.height
                ) {
                    close()
                } else {
                    withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion)) {
                        drag = 0
                    }
                }
            }
    }

    // MARK: - What the card is about

    private var notes: [SeatLayerSeatNote] { seatLayerPickerSuiteNotes(request.suite) }

    private var categoryColor: Color? {
        let category = controller.snapshot?.categories.first { $0.key == request.categoryKey }
        return category.flatMap { UIColor(slHex: $0.color) }.map(Color.init(uiColor:))
    }

    private var immersive: Bool { controller.snapshot?.map.isVenue3D == true }

    private var venue3DAvailable: Bool {
        style.options.enable3D
            && controller.supportsVenue3D
            && controller.snapshot?.capabilities.contains("venue3d") == true
    }

    private var seatViewAvailable: Bool {
        style.options.enableSeatView
            && controller.supportsSeatView
            && controller.snapshot?.capabilities.contains("seatView") == true
    }

    private var maxWidth: Double {
        immersive
            ? SeatLayerPickerSizeTokens.confirmCardImmersiveMaxWidth
            : SeatLayerPickerSizeTokens.confirmCardMaxWidth
    }

    private var actionHeight: Double {
        SeatLayerPickerSizeTokens.confirmActionHeight
            * min(
                SeatLayerPickerTypeScaleTokens.card,
                seatLayerPickerTypeScale(dynamicTypeSize)
            )
    }

    /// How tall the notes may be: the card's room less the parts that never
    /// scroll, and at least one note. Until the card has been laid out once,
    /// those parts are estimated from their tokens.
    private var noteCeiling: Double {
        let room = maxHeight ?? UIScreen.main.bounds.height * seatLayerConfirmCardMaxHeightShare
        let fixed = measure.card > 0 && measure.notes > 0
            ? measure.card - measure.notes
            : SeatLayerPickerSizeTokens.confirmIdentityHeight
                + SeatLayerPickerSizeTokens.confirmHeadGapBelow
                + actionHeight
                + 20
        return seatLayerConfirmCardBodyMax(
            room: room,
            fixed: fixed,
            firstNoteRow: firstNoteRow,
            hasNotes: true
        )
    }
}
#endif
