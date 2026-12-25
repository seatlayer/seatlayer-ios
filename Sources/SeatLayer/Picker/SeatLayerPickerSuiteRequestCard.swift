#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// The suite the buyer has pressed, which the organizer sells on request.
///
/// It draws `SeatLayerPickerController.suiteRequest` and nothing without one.
/// Its button opens the form over the whole screen, and the form sends the
/// request; × takes the card down. The ready-made layout places it at the foot
/// of the screen on a phone, and at the foot of the map beside a panel. In a
/// layout of your own, put it over the map and switch on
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

/// The seat card for one suite: no price, and a press that opens a form where a
/// seat's would fill the cart.
private struct SeatLayerPickerSuiteCard: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerCardStyles) private var slots
    @Environment(\.colorScheme) private var colorScheme

    let request: SeatLayerPickerSuiteRequest
    @ObservedObject var form: SeatLayerPickerSuiteForm
    /// The room a layout of the app's own gives the card.
    let maxHeight: Double?
    let onAsk: () -> Void

    var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        SeatLayerPickerCardShell(
            palette: palette,
            // The page names no place for a card to stand beside.
            wide: false,
            overMap: !immersive,
            maxHeight: maxHeight,
            spoken: seatLayerPickerCardSentence(
                names,
                price: priceWords,
                strings: style.strings
            ),
            identifier: "seatlayer-suite-request",
            answerLabels: [request.askText],
            onAnswer: onAsk,
            onClose: { close() },
            look: look,
            hasView: false
        ) {
            EmptyView()
        } head: { besideClose, width in
            SeatLayerPickerSeatCardHead(
                names: names,
                color: shows.showCategory ? categoryColor ?? palette.accent : nil,
                price: nil,
                priceWords: priceWords,
                besideClose: besideClose,
                width: width,
                palette: palette
            )
        } parts: {
            let notes = seatLayerPickerSuiteNotes(request.suite)
            if !notes.isEmpty { SeatLayerPickerSeatNotes(rows: notes) }
        } answer: {
            SeatLayerPickerCardPrimary(
                label: request.askText,
                palette: palette,
                style: slots.primaryButton,
                action: onAsk
            )
        }
        .onChange(of: form.sent) { sent in if sent { onAsk() } }
        // Sent after the buyer had gone back to the card: they are told all the
        // same.
        .onAppear { if form.sent { onAsk() } }
    }

    private var shows: SeatLayerSeatCardOptions { style.options.seatCard }

    private var priceWords: String? {
        shows.showPrice && !request.priceText.isEmpty ? request.priceText : nil
    }

    private var names: SeatLayerPickerSeatCardNames {
        request.cardNames(showsKind: shows.showCategory)
    }

    /// The one way to look first: the venue in 3D, and inside it, or where the
    /// venue has none, the view from the seat that was pressed.
    private var look: SeatLayerPickerCardLook? {
        let busy = presentation.actionInFlight
        let seatId = request.seatId
        let strings = style.strings
        if !immersive, controller.cardOffersVenue3D(style.options) {
            return SeatLayerPickerCardLook(
                symbol: "cube",
                label: strings.text(.lookAround),
                name: strings.text(.lookAround),
                action: busy ? nil : {
                    runPickerAction(controller) {
                        _ = try await controller.setBuyerView("venue3d", flyToSeatId: seatId)
                    }
                }
            )
        }
        guard controller.cardOffersSeatView(style.options) else { return nil }
        return SeatLayerPickerCardLook(
            symbol: "eye",
            label: strings.text(.viewFromHere),
            name: strings.text(.viewFromThisSeat),
            action: busy ? nil : {
                runPickerAction(controller) { _ = try await controller.openSeatView(seatId) }
            }
        )
    }

    private func close() -> Bool {
        guard controller.suiteRequest != nil else { return true }
        controller.emitHaptic(.cardCancelled)
        controller.leaveSuiteRequest()
        return true
    }

    private var categoryColor: Color? {
        let category = controller.snapshot?.categories.first { $0.key == request.categoryKey }
        return category.flatMap { UIColor(slHex: $0.color) }.map(Color.init(uiColor:))
    }

    private var immersive: Bool { controller.snapshot?.map.isVenue3D == true }
}
#endif
