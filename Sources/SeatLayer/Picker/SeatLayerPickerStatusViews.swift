#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The venue, not a spinner.
///
/// A spinner says only "something is happening"; three concentric seating
/// shells around a stage say what is arriving, and they say it in the chart's
/// own shape. The shells breathe slowly under a diagonal sweep, with a thin
/// indeterminate strip along the top of the map. `strings.loading` is announced
/// but never drawn.
///
/// Once the page shows the venue's own blocks, all of it gives way to them.
public struct SeatLayerPickerLoadingView: View {
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.seatLayerPickerVenueShown) private var venueShown
    @Environment(\.seatLayerPickerLoadingFoot) private var foot
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var slow = false

    public init() {}

    public var body: some View {
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: colorScheme,
            snapshot: nil
        )
        ZStack {
            // There is no map to press yet.
            SeatLayerPickerTapGround()
            switch SeatLayerPickerLoadingLook(venueShown: venueShown, slow: slow) {
            case .silhouette(let slow):
                SeatLayerPickerLoadingPicture(
                    palette: palette,
                    words: slow ? slowWords : nil
                )
                .transition(.opacity)
            case .venue:
                EmptyView()
            case .slowWords:
                slowPill(palette: palette)
                    .transition(.opacity)
            }
        }
        .animation(
            seatLayerPickerAnimation(.exit, reduceMotion: reduceMotion, curve: .easeExit),
            value: venueShown
        )
        .task {
            try? await Task.sleep(nanoseconds: UInt64(seatLayerPickerSlowOpeningSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(seatLayerPickerAnimation(.crossfade, reduceMotion: reduceMotion)) { slow = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style.strings.text(slow ? .loadingTakingLonger : .loading))
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("seatlayer-loading")
    }

    private var slowWords: String { style.strings.text(.loadingTakingLonger) }

    /// The words on a ground of their own: under them is the page now.
    private func slowPill(palette: SeatLayerPickerPalette) -> some View {
        VStack {
            Spacer(minLength: 0)
            Text(slowWords)
                .seatLayerPickerFont(size: 13)
                .foregroundColor(palette.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: slowPillCorner))
                .overlay {
                    RoundedRectangle(cornerRadius: slowPillCorner)
                        .stroke(palette.divider, lineWidth: 1)
                }
                .frame(maxWidth: slowPillWidth)
                .padding(.horizontal, 16)
                .padding(.bottom, foot + 24)
        }
    }

    // Round ends up to two lines. Large text takes more, and its corners stay
    // inside the shape.
    private let slowPillCorner = 24.0
    private let slowPillWidth = 312.0
}

/// Takes every tap over the page, also where nothing is drawn over it. A clear
/// colour of SwiftUI does not: the tap goes to the page's own view under it.
private struct SeatLayerPickerTapGround: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// The silhouette with its motion, on the picker's own ground.
///
/// A view of its own, so its running motion ends with it.
private struct SeatLayerPickerLoadingPicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false
    @State private var sweep = -1.0
    @State private var strip = -1.0
    let palette: SeatLayerPickerPalette
    /// What a slow opening says, once it is due.
    let words: String?

    var body: some View {
        ZStack {
            palette.background
            GeometryReader { geometry in
                let size = min(geometry.size.width, geometry.size.height)
                ZStack {
                    SeatLayerPickerVenueSilhouette()
                        .stroke(palette.accent, lineWidth: shellStroke)
                        .frame(width: size * silhouetteFraction, height: size * silhouetteFraction)
                        .opacity(breathing ? shellOpacityHigh : shellOpacityLow)
                        .overlay {
                            if !reduceMotion { sweepBand(width: size * silhouetteFraction) }
                        }
                        .mask {
                            SeatLayerPickerVenueSilhouette()
                                .stroke(Color.black, lineWidth: shellStroke)
                                .frame(
                                    width: size * silhouetteFraction,
                                    height: size * silhouetteFraction
                                )
                        }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
            VStack {
                progressStrip
                Spacer(minLength: 0)
                if let words {
                    Text(words)
                        .seatLayerPickerFont(size: 13)
                        .foregroundColor(palette.mutedText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 48)
                        .transition(.opacity)
                }
            }
        }
        .onAppear(perform: start)
    }

    @ViewBuilder
    private func sweepBand(width: Double) -> some View {
        LinearGradient(
            colors: [.clear, .white.opacity(sweepStrength), .clear],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .frame(width: width * sweepWidthFraction)
        .offset(x: sweep * width)
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
    }

    private var progressStrip: some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(palette.accent)
                .frame(width: geometry.size.width * stripWidthFraction)
                .offset(x: strip * geometry.size.width)
                .opacity(reduceMotion ? stripRestOpacity : 1)
        }
        .frame(height: stripHeight)
        .background(palette.accent.opacity(stripTrack))
        .accessibilityHidden(true)
    }

    private func start() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: breatheSeconds).repeatForever(autoreverses: true)) {
            breathing = true
        }
        withAnimation(.linear(duration: sweepSeconds).repeatForever(autoreverses: false)) {
            sweep = 1
        }
        withAnimation(.linear(duration: stripSeconds).repeatForever(autoreverses: false)) {
            strip = 1
        }
    }

    // tokens.json gap: the silhouette's own geometry. `motion.duration.shellSweep`
    // and `revealDelay` are tokens; the shell weights and opacities are the
    // Dart-local constants of `picker_status_views.dart`.
    private let silhouetteFraction = 0.62
    private let shellStroke = 2.0
    private let shellOpacityLow = 0.14
    private let shellOpacityHigh = 0.30
    private let sweepWidthFraction = 0.45
    private let sweepStrength = 0.22
    private let breatheSeconds = 1.8
    private let stripHeight = 2.0
    private let stripTrack = 0.16
    private let stripWidthFraction = 0.32
    private let stripRestOpacity = 0.5
    private let stripSeconds = 1.1

    private var sweepSeconds: Double {
        SeatLayerPickerMotionDurationTokens.outsideBudget["shellSweep"].map { Double($0) / 1_000 } ?? 1.2
    }
}

/// Three concentric seating shells around a stage.
struct SeatLayerPickerVenueSilhouette: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let centre = CGPoint(x: rect.midX, y: rect.maxY * stageDrop)
        for index in 0..<shellCount {
            let radius = rect.width * (firstShell + Double(index) * shellStep) / 2
            path.addArc(
                center: centre,
                radius: radius,
                startAngle: .degrees(200),
                endAngle: .degrees(340),
                clockwise: false
            )
        }
        let stage = CGRect(
            x: centre.x - rect.width * stageWidth / 2,
            y: centre.y - rect.height * stageHeight,
            width: rect.width * stageWidth,
            height: rect.height * stageHeight
        )
        path.addRoundedRect(in: stage, cornerSize: CGSize(width: 4, height: 4))
        return path
    }

    private let shellCount = 3
    private let firstShell = 0.44
    private let shellStep = 0.24
    private let stageDrop = 0.78
    private let stageWidth = 0.30
    private let stageHeight = 0.07
}

/// What stands over the map when the page or its venue did not load, with
/// "Try again" where that can help.
///
/// Without a `retry` of its own the button calls `controller.retry()`.
public struct SeatLayerPickerErrorView: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    private let retry: (() -> Void)?

    public init(retry: (() -> Void)? = nil) {
        self.retry = retry
    }

    public var body: some View {
        SeatLayerFailurePanel(
            error: failure,
            retryable: controller.lastError?.isRetryable != false,
            palette: resolveSeatLayerPickerPalette(
                style: style,
                colorScheme: colorScheme,
                snapshot: controller.snapshot
            ),
            owner: controller,
            retry: retry ?? { [controller] in controller.retry() }
        )
    }

    private var failure: SeatLayerError? {
        guard case .failed(let error) = controller.phase else { return nil }
        return error
    }
}

/// The panel a page that did not load shows: the offline sign and words when
/// nothing answered, the map's failure otherwise, and "Try again".
struct SeatLayerFailurePanel: View {
    @Environment(\.seatLayerPickerStyle) private var style
    @State private var inFront = UIApplication.shared.applicationState != .background
    let error: SeatLayerError?
    let retryable: Bool
    let palette: SeatLayerPickerPalette
    /// Keys the offline retry steps.
    let owner: AnyObject
    let retry: () -> Void

    var body: some View {
        let kind = failureKind
        VStack(spacing: 12) {
            if kind == .connection {
                SeatLayerPickerConnectionSign(shown: .offline, palette: palette, diameter: 26)
                    .frame(width: 56, height: 56)
                    .overlay { Circle().stroke(palette.divider, lineWidth: 1) }
            } else {
                Image(systemName: "exclamationmark.triangle.fill")
                    .seatLayerPickerFont(size: 26)
                    .foregroundColor(palette.error)
            }
            Text(style.strings.text(kind == .connection ? .offline : .mapDidNotLoad))
                .seatLayerPickerFont(size: 15, weight: .bold)
                .foregroundColor(palette.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if kind != .server {
                Text(style.strings.text(.checkConnection))
                    .seatLayerPickerFont(size: 12)
                    .foregroundColor(palette.mutedText)
                    .multilineTextAlignment(.center)
            }
            if retryable {
                Button(style.strings.text(.retry), action: retry)
                    .seatLayerPickerFont(size: 14, weight: .bold)
                    .foregroundColor(palette.onAccent)
                    .padding(.horizontal, 18)
                    .frame(minHeight: SeatLayerPickerSizeTokens.minimumHitTarget)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.button))
            }
        }
        .padding(24)
        .background(palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: SeatLayerPickerRadiusTokens.card))
        .shadow(color: .black.opacity(0.2), radius: 18, y: 8)
        .padding(20)
        .task(id: kind == .connection && inFront) { await retryWhileOffline(kind) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            seatLayerPickerOfflineTries(for: owner).restart()
            inFront = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            inFront = false
        }
    }

    /// Why the page did not load: nothing answered, its server failed, or
    /// anything else (a chart that would not draw, a page too slow to start).
    private var failureKind: SeatLayerPickerFailureKind {
        guard let error else { return .other }
        return seatLayerPickerFailureKind(error)
    }

    /// While the app is in front, a page nothing answered is opened again by
    /// itself after 10 s and 20 s, then every 30 s. In the background it waits.
    private func retryWhileOffline(_ kind: SeatLayerPickerFailureKind) async {
        guard kind == .connection, inFront else { return }
        let tries = seatLayerPickerOfflineTries(for: owner)
        try? await Task.sleep(nanoseconds: UInt64(tries.nextWait() * 1_000_000_000))
        guard !Task.isCancelled else { return }
        tries.tried()
        retry()
    }
}

@MainActor
func runPickerAction(
    _ controller: SeatLayerPickerController,
    _ action: @escaping @MainActor () async throws -> Void
) {
    Task { @MainActor in
        do {
            try await action()
        } catch let error as SeatLayerError {
            controller.record(error)
        } catch {
            controller.record(.transport(error.localizedDescription))
        }
    }
}
#endif
