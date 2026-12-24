#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// How wide the form is where it stands in the middle of a large window, and
/// the most a sheet at the foot takes.
private let seatLayerSuiteDialogWidth: Double = 440
private let seatLayerSuiteSheetWidth: Double = 640

/// A window at least this wide and this high gets the dialog.
private let seatLayerSuiteDialogWindow: Double = 600

/// Under this much room, as on a phone on its side over its keyboard, the
/// buttons scroll with the fields: pinned, they would leave no field in sight.
private let seatLayerSuiteLowRoom: Double = 300

/// The least of the fields that has to stay in sight over pinned buttons.
private let seatLayerSuiteFieldRoom: Double = 120

/// The one side padding of the form.
private let seatLayerSuiteSide: Double = 18

/// The form that asks the organizer for a suite, over the whole screen: a sheet
/// at the foot of a phone, a dialog on a tablet.
///
/// It is a cover of its own, so the keyboard moves the form and never the map
/// behind it. What is typed lives in `SeatLayerPickerSuiteForm`, so closing the
/// form loses nothing.
struct SeatLayerPickerSuiteFormPage: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let request: SeatLayerPickerSuiteRequest
    @ObservedObject var form: SeatLayerPickerSuiteForm
    /// The form has left the screen.
    let onClosed: () -> Void

    /// The window's size, whatever the keyboard takes of it.
    @State private var window: CGSize = .zero
    @State private var arrived = false
    @State private var shown = false
    @State private var leaving = false
    /// How far down the buyer has pulled the sheet, in points.
    @State private var pull: Double = 0

    var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: controller.snapshot
        )
        ZStack {
            scrim
            GeometryReader { room in
                panel(palette: palette, height: Double(room.size.height))
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: dialog ? .center : .bottom
                    )
            }
        }
        .background { measuredWindow }
        .background { escapeKey }
        .modifier(SeatLayerPickerClearCover())
        .onPreferenceChange(SeatLayerPickerSuiteWindowKey.self) { size in window = size }
        .onChange(of: window) { _ in arrive() }
        .onChange(of: controller.suiteFormOpen) { open in if !open { leave() } }
    }

    /// Whether the form is a dialog in the middle, not a sheet at the foot.
    private var dialog: Bool {
        Double(min(window.width, window.height)) >= seatLayerSuiteDialogWindow
    }

    private var scrim: some View {
        Color.black
            .opacity(SeatLayerPickerTransparency.scrimOpacity(
                requested: 0.48,
                reduceTransparency: reduceTransparency
            ))
            .opacity(shown ? 1 : 0)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { back() }
            .accessibilityHidden(true)
    }

    private var measuredWindow: some View {
        GeometryReader { geometry in
            Color.clear.preference(
                key: SeatLayerPickerSuiteWindowKey.self,
                value: geometry.size
            )
        }
        .ignoresSafeArea()
    }

    /// Escape on a keyboard, which has no button of its own to press.
    private var escapeKey: some View {
        Button("") { back() }
            .keyboardShortcut(.cancelAction)
            .opacity(0)
            .accessibilityHidden(true)
    }

    // MARK: - The panel

    /// One arrangement for the sheet and the dialog, so a window that changes
    /// its size keeps the field that is typed in.
    private func panel(palette: SeatLayerPickerPalette, height: Double) -> some View {
        let available = dialog ? height - 48 : height
        let top = topHeight(available)
        let widest: Double = dialog ? seatLayerSuiteDialogWidth : seatLayerSuiteSheetWidth
        return VStack(spacing: 0) {
            handle(palette: palette, height: top)
            content(palette: palette, room: max(0, available - top))
        }
        .frame(maxWidth: widest)
        .background { ground(palette: palette) }
        .opacity(dialog && !shown ? 0 : 1)
        .offset(y: sheetOffset)
        .animation(
            seatLayerPickerAnimation(.enter, reduceMotion: reduceMotion),
            value: form.sent
        )
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(request.form.title)
        .accessibilityAction(.escape) { back() }
        .accessibilityIdentifier("seatlayer-suite-form")
    }

    @ViewBuilder
    private func content(palette: SeatLayerPickerPalette, room: Double) -> some View {
        if form.sent {
            SeatLayerPickerSuiteSent(
                request: request,
                palette: palette,
                room: room,
                onDone: { back() }
            )
            .transition(.opacity)
        } else {
            SeatLayerPickerSuiteFields(
                words: request.form,
                form: form,
                palette: palette,
                room: room,
                leaving: leaving,
                onBack: { back() }
            )
            // Gone at once, and the keyboard with it.
            .transition(.identity)
        }
    }

    @ViewBuilder
    private func ground(palette: SeatLayerPickerPalette) -> some View {
        if dialog {
            RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.card, style: .continuous)
                .fill(palette.surface)
        } else {
            // Down behind the home bar and the keyboard's rounded corners.
            UnevenRoundedRectangleCompat(
                topLeading: SeatLayerPickerRadiusTokens.card,
                topTrailing: SeatLayerPickerRadiusTokens.card
            )
            .fill(palette.surface)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    /// The bar a sheet is pulled down by, and in a dialog the air over its
    /// title.
    private func handle(palette: SeatLayerPickerPalette, height: Double) -> some View {
        Capsule()
            .fill(palette.mutedText.opacity(dialog ? 0 : 0.4))
            .frame(
                width: SeatLayerPickerSizeTokens.sheetGrabberWidth,
                height: SeatLayerPickerSizeTokens.sheetGrabberHeight
            )
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(Rectangle())
            .gesture(pulling)
            .accessibilityHidden(true)
    }

    private func topHeight(_ available: Double) -> Double {
        if dialog { return seatLayerSuiteSide }
        // On a phone on its side the fields need the height more.
        return available < seatLayerSuiteLowRoom + SeatLayerPickerSizeTokens.sheetHandleHeight
            ? SeatLayerPickerSizeTokens.sheetHandleHeight / 2
            : SeatLayerPickerSizeTokens.sheetHandleHeight
    }

    private var sheetOffset: Double {
        if dialog { return 0 }
        return shown ? max(0, pull) : Double(max(window.height, UIScreen.main.bounds.height))
    }

    private var pulling: some Gesture {
        DragGesture()
            .onChanged { value in
                if !dialog { pull = value.translation.height }
            }
            .onEnded { value in
                guard !dialog else { return }
                if seatLayerPickerCardDragDismisses(
                    drag: pull,
                    velocity: value.predictedEndTranslation.height - value.translation.height
                ) {
                    back()
                } else {
                    withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion)) {
                        pull = 0
                    }
                }
            }
    }

    // MARK: - Coming and going

    private func arrive() {
        guard !arrived else { return }
        arrived = true
        // The suite went before its form was on the screen.
        guard controller.suiteFormOpen else { return leave() }
        withAnimation(seatLayerPickerAnimation(.enter, reduceMotion: reduceMotion)) {
            shown = true
        }
    }

    /// Every way out goes through the controller, as the system's Back does.
    private func back() {
        controller.suiteFormOpen = false
    }

    private func leave() {
        guard !leaving else { return }
        leaving = true
        let motion = SeatLayerPickerMotion.resolve(.exit, reduceMotion: reduceMotion)
        withAnimation(
            seatLayerPickerAnimation(.exit, reduceMotion: reduceMotion, curve: .easeExit)
        ) {
            shown = false
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(motion.durationMilliseconds) * 1_000_000)
            onClosed()
        }
    }
}

private struct SeatLayerPickerSuiteWindowKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

// MARK: - The fields

/// The four answers the form asks for.
private enum SeatLayerPickerSuiteBox: Hashable {
    case name
    case email
    case phone
    case message
    /// Not a field: why the request as a whole was refused.
    case refusal
}

private struct SeatLayerPickerSuiteFields: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let words: SeatLayerSuiteRequestForm
    @ObservedObject var form: SeatLayerPickerSuiteForm
    let palette: SeatLayerPickerPalette
    /// The height the form has under its handle.
    let room: Double
    /// Whether the form is on its way out.
    let leaving: Bool
    let onBack: () -> Void

    @FocusState private var focus: SeatLayerPickerSuiteBox?
    @AccessibilityFocusState private var titleIsRead: Bool
    @State private var answersHeight: Double = 0

    var body: some View {
        ScrollViewReader { reader in
            // The fields are the scroll view's first child whether the buttons
            // are pinned or not, so the field that is typed in stays the same
            // one when the keyboard changes the room.
            VStack(spacing: 0) {
                SeatLayerPickerCardScroll(
                    ceiling: max(0, low ? room : room - answersHeight),
                    ground: palette.surface
                ) {
                    VStack(alignment: .leading, spacing: 0) {
                        fields
                        if low { answers }
                    }
                }
                if !low { pinnedAnswers }
            }
            .onChange(of: form.sending) { sending in
                if !sending { answered(reader) }
            }
            .onChange(of: focus) { box in bringIntoSight(box, reader) }
            .onChange(of: room) { _ in bringIntoSight(focus, reader) }
        }
        .onChange(of: leaving) { leaving in
            if leaving { focus = nil }
        }
        .task { await start() }
    }

    private var low: Bool {
        room < seatLayerSuiteLowRoom || room - answersHeight < seatLayerSuiteFieldRoom
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            nameField
            emailField
            phoneField
            messageField
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, seatLayerSuiteSide)
        .padding(.bottom, 4)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(words.title)
                .seatLayerPickerFont(size: 18, weight: .heavy)
                .foregroundColor(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleIsRead)
            if !words.about.isEmpty {
                Text(words.about)
                    .seatLayerPickerFont(size: 13)
                    .foregroundColor(palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private var nameField: some View {
        SeatLayerPickerSuiteField(
            label: words.name,
            wrong: form.answer?.nameText,
            focused: focus == .name,
            palette: palette,
            onPress: { focus = .name }
        ) {
            TextField("", text: $form.name)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .disableAutocorrection(true)
                .submitLabel(.next)
                .onSubmit { focus = .email }
                .focused($focus, equals: .name)
        }
        .id(SeatLayerPickerSuiteBox.name)
        .onChange(of: form.name) { typed in
            let kept = String(typed.prefix(words.nameLimit))
            if kept != typed { form.name = kept }
            form.mend(name: true)
        }
    }

    private var emailField: some View {
        SeatLayerPickerSuiteField(
            label: words.email,
            wrong: form.answer?.emailText,
            focused: focus == .email,
            palette: palette,
            onPress: { focus = .email }
        ) {
            TextField("", text: $form.email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .submitLabel(.next)
                .onSubmit { focus = .phone }
                .focused($focus, equals: .email)
        }
        .id(SeatLayerPickerSuiteBox.email)
        .onChange(of: form.email) { typed in
            let kept = String(typed.prefix(words.emailLimit))
            if kept != typed { form.email = kept }
            form.mend(email: true)
        }
    }

    private var phoneField: some View {
        SeatLayerPickerSuiteField(
            label: words.phone,
            wrong: nil,
            focused: focus == .phone,
            palette: palette,
            onPress: { focus = .phone }
        ) {
            TextField("", text: $form.phone)
                .textContentType(.telephoneNumber)
                .keyboardType(.phonePad)
                .focused($focus, equals: .phone)
        }
        .id(SeatLayerPickerSuiteBox.phone)
        .onChange(of: form.phone) { typed in
            let kept = String(typed.prefix(words.phoneLimit))
            if kept != typed { form.phone = kept }
        }
    }

    private var messageField: some View {
        SeatLayerPickerSuiteField(
            label: words.message,
            wrong: nil,
            focused: focus == .message,
            palette: palette,
            onPress: { focus = .message }
        ) {
            messageInput
                .textInputAutocapitalization(.sentences)
                .focused($focus, equals: .message)
        }
        .id(SeatLayerPickerSuiteBox.message)
        .onChange(of: form.message) { typed in
            let kept = String(typed.prefix(words.messageLimit))
            if kept != typed { form.message = kept }
        }
    }

    /// Two lines that grow to five. A text field of iOS 15 has one line.
    @ViewBuilder
    private var messageInput: some View {
        if #available(iOS 16.0, *) {
            TextField("", text: $form.message, axis: .vertical)
                .lineLimit(2...5)
        } else {
            TextField("", text: $form.message)
        }
    }

    // MARK: - The answers

    private var answers: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let refusal = form.answer?.messageText {
                SeatLayerPickerSuiteWrong(words: refusal, palette: palette)
                    .padding(.top, 10)
                    .id(SeatLayerPickerSuiteBox.refusal)
            }
            SeatLayerPickerPromptAnswers(
                dismissTitle: words.back,
                confirmTitle: words.send,
                confirmEnabled: !form.sending,
                waiting: form.sending,
                palette: palette,
                dismiss: onBack,
                confirm: { send() },
                minHeight: 48
            )
            .padding(.top, 17)
        }
        .padding(.horizontal, seatLayerSuiteSide)
        // The row brings four points of its own.
        .padding(.bottom, seatLayerSuiteSide - 4)
    }

    private var pinnedAnswers: some View {
        answers
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: SeatLayerPickerSuiteAnswersHeightKey.self,
                        value: Double(geometry.size.height)
                    )
                }
            }
            .onPreferenceChange(SeatLayerPickerSuiteAnswersHeightKey.self) { measured in
                guard measured > 0, abs(answersHeight - measured) >= 0.5 else { return }
                answersHeight = measured
            }
    }

    private func send() {
        let strings = style.strings
        Task { @MainActor in await form.send(through: controller, strings: strings) }
    }

    /// The page has answered, and there is something to mend.
    private func answered(_ reader: ScrollViewProxy) {
        guard let answer = form.answer, !answer.sent else { return }
        if let refusal = answer.messageText {
            UIAccessibility.post(notification: .announcement, argument: refusal)
        }
        // The field that has the focus already is brought into sight as well,
        // with the line that has just joined it.
        if answer.nameText != nil {
            focus = .name
            scroll(to: .name, reader)
        } else if answer.emailText != nil {
            focus = .email
            scroll(to: .email, reader)
        } else if answer.messageText != nil {
            // Over the buttons, which may have scrolled out of sight.
            scroll(to: .refusal, reader)
        }
    }

    // MARK: - The keyboard

    /// A screen reader starts at the title; everyone else came to type.
    private func start() async {
        guard !UIAccessibility.isVoiceOverRunning else {
            try? await Task.sleep(nanoseconds: 500_000_000)
            if !Task.isCancelled { titleIsRead = true }
            return
        }
        guard form.name.isEmpty else { return }
        // A focus asked for before the cover takes keys is dropped.
        for _ in 0..<6 {
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled, !leaving, focus == nil else { return }
            focus = .name
        }
    }

    private func bringIntoSight(_ box: SeatLayerPickerSuiteBox?, _ reader: ScrollViewProxy) {
        if let box { scroll(to: box, reader) }
    }

    /// After the pass that lays the new room out.
    private func scroll(to box: SeatLayerPickerSuiteBox, _ reader: ScrollViewProxy) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 100_000_000)
            withAnimation(seatLayerPickerAnimation(.pop, reduceMotion: reduceMotion)) {
                reader.scrollTo(box)
            }
        }
    }
}

private struct SeatLayerPickerSuiteAnswersHeightKey: PreferenceKey {
    static let defaultValue: Double = 0
    static func reduce(value: inout Double, nextValue: () -> Double) {
        value = max(value, nextValue())
    }
}

/// One field: its name over it, and what is wrong with it under it. A screen
/// reader hears all of it from the field.
private struct SeatLayerPickerSuiteField<Input: View>: View {
    let label: String
    let wrong: String?
    let focused: Bool
    let palette: SeatLayerPickerPalette
    /// A press on the box beside the text.
    let onPress: () -> Void
    @ViewBuilder let input: () -> Input

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .seatLayerPickerFont(size: 13, weight: .semibold)
                .foregroundColor(palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            input()
                .textFieldStyle(.plain)
                .seatLayerPickerFont(size: 16, weight: .medium)
                .foregroundColor(palette.text)
                .tint(palette.accent)
                .multilineTextAlignment(.leading)
                .accessibilityLabel(spoken)
                .padding(.horizontal, 12)
                .padding(.vertical, 13)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .background { shape.fill(ground) }
                .overlay { shape.strokeBorder(border, lineWidth: focused ? 2 : 1) }
                .contentShape(Rectangle())
                .onTapGesture { onPress() }
            if let wrong {
                SeatLayerPickerSuiteWrong(words: wrong, palette: palette)
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, 14)
    }

    private var spoken: String {
        [label, wrong ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var ground: Color {
        seatLayerPickerBlend(palette.background, 0.55, over: palette.surface)
    }

    private var border: Color {
        if wrong != nil { return palette.error }
        return focused ? palette.accent : palette.mutedText.opacity(0.6)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.control, style: .continuous)
    }
}

/// What is wrong, under a field or over the buttons.
private struct SeatLayerPickerSuiteWrong: View {
    let words: String
    let palette: SeatLayerPickerPalette

    var body: some View {
        Text(words)
            .seatLayerPickerFont(size: 13, weight: .semibold)
            .foregroundColor(palette.error)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Sent

/// In the form's place once the organizer has it: who answers, and how.
private struct SeatLayerPickerSuiteSent: View {
    let request: SeatLayerPickerSuiteRequest
    let palette: SeatLayerPickerPalette
    let room: Double
    let onDone: () -> Void

    var body: some View {
        SeatLayerPickerCardScroll(ceiling: room, ground: palette.surface) {
            VStack(spacing: 0) {
                tick
                Text(request.name)
                    .seatLayerPickerFont(size: 18, weight: .heavy)
                    .foregroundColor(palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 14)
                Text(request.form.sent)
                    .seatLayerPickerFont(size: 14)
                    .foregroundColor(palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                done
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, seatLayerSuiteSide)
            .padding(.top, 6)
            .padding(.bottom, seatLayerSuiteSide)
        }
        .task {
            // A reader that is still on its way to the new screen drops what
            // is said to it.
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            UIAccessibility.post(notification: .announcement, argument: request.form.sent)
        }
    }

    private var tick: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 22, weight: .bold))
            .foregroundColor(seatLayerPickerReadableAccent(palette))
            .frame(width: 52, height: 52)
            .background { Circle().fill(palette.accent.opacity(0.14)) }
            .accessibilityHidden(true)
    }

    private var done: some View {
        Button(action: onDone) {
            Text(request.form.done)
                .seatLayerPickerFont(size: 14, weight: .heavy)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundColor(palette.onAccent)
                .background(palette.accent)
                .clipShape(RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.button))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, seatLayerSuiteSide)
    }
}

// MARK: - The cover's ground

/// Lets the picker show through the system's cover, which is opaque.
private struct SeatLayerPickerClearCover: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.presentationBackground(.clear)
        } else {
            content.background { SeatLayerPickerClearGround() }
        }
    }
}

/// Before iOS 16.4 the cover's own view is cleared from inside it.
private struct SeatLayerPickerClearGround: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = SeatLayerPickerClearGroundView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

private final class SeatLayerPickerClearGroundView: UIView {
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        var above = superview
        while let view = above {
            view.backgroundColor = .clear
            // The cover's outermost view belongs to its controller.
            if view.next is UIViewController { break }
            above = view.superview
        }
    }
}
#endif
