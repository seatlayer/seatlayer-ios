import Foundation
#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
#endif

public enum SeatLayerPickerSelectionFlightLayout: String, Sendable, Equatable, CaseIterable {
    case phone
    case wide
}

public struct SeatLayerPickerSelectionFlightPoint: Sendable, Equatable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct SeatLayerPickerSelectionFlightPlan: Sendable, Equatable {
    public let start: SeatLayerPickerSelectionFlightPoint
    public let control: SeatLayerPickerSelectionFlightPoint
    public let end: SeatLayerPickerSelectionFlightPoint
    public let durationMilliseconds: Int
    public let skipped: Bool
    /// Past the cart is the end of the screen: the chip stops there.
    var calm = false
}

/// One successful native confirmation. The UUID intentionally makes two
/// confirmations of the same seat distinct animation moments.
public struct SeatLayerPickerSelectionFlightMoment: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let seatId: String
    public let label: String
    public let categoryKey: String?

    public init(
        id: UUID = UUID(),
        seatId: String,
        label: String,
        categoryKey: String?
    ) {
        self.id = id
        self.seatId = seatId
        self.label = label
        self.categoryKey = categoryKey
    }
}

/// The ticket itself, travelling from the card to the collapsed cart.
///
/// A labelled chip in the category's own colour rather than an anonymous dot:
/// what left the card is a specific seat, and the buyer should be able to read
/// WHICH one on its way to the summary that has already counted it. That is the
/// one thing a card which simply closes cannot say.
public enum SeatLayerPickerSelectionFlight {
    /// Where the chip leaves from and where it lands.
    ///
    /// `origin` is the card's own centre and `target` the footer's summary
    /// line, both measured before the count reflows. Either may be absent — a
    /// host composing its own chrome reports neither — and the fallbacks are
    /// the same figures the web and Flutter use: the middle of the map for the
    /// card, and a fixed inset above the foot of the screen for the summary.
    public static func plan(
        width: Double,
        height: Double,
        layout: SeatLayerPickerSelectionFlightLayout,
        reduceMotion: Bool,
        origin: SeatLayerPickerSelectionFlightPoint? = nil,
        target: SeatLayerPickerSelectionFlightPoint? = nil
    ) -> SeatLayerPickerSelectionFlightPlan {
        let safeWidth = max(1, width)
        let safeHeight = max(1, height)
        let start = origin ?? SeatLayerPickerSelectionFlightPoint(
            x: safeWidth / 2,
            y: min(max(44, safeHeight * 0.52), max(44, safeHeight - 72))
        )
        let end: SeatLayerPickerSelectionFlightPoint
        if let target {
            end = target
        } else {
            switch layout {
            case .phone:
                end = .init(
                    x: safeWidth / 2,
                    y: max(18, safeHeight - seatLayerPickerCartChipAim)
                )
            case .wide:
                end = .init(
                    x: max(18, safeWidth - 160),
                    y: min(max(60, safeHeight * 0.28), max(60, safeHeight - 36))
                )
            }
        }
        // Straight there, so that the spring goes past the cart on the same line.
        let control = SeatLayerPickerSelectionFlightPoint(
            x: (start.x + end.x) / 2,
            y: (start.y + end.y) / 2
        )
        return .init(
            start: start,
            control: control,
            end: end,
            durationMilliseconds: SeatLayerPickerMotionDurationTokens.confirmFlight,
            // Not created at all under reduced motion: an indicator that
            // appears and vanishes in the same frame is just a flicker.
            skipped: reduceMotion,
            calm: layout == .wide
        )
    }

    public static func point(
        at progress: Double,
        in plan: SeatLayerPickerSelectionFlightPlan
    ) -> SeatLayerPickerSelectionFlightPoint {
        place(at: min(1, max(0, progress)), in: plan)
    }

    /// The same, also past the end, where the spring takes the chip on its way.
    static func place(
        at t: Double,
        in plan: SeatLayerPickerSelectionFlightPlan
    ) -> SeatLayerPickerSelectionFlightPoint {
        let inverse = 1 - t
        return .init(
            x: inverse * inverse * plan.start.x
                + 2 * inverse * t * plan.control.x
                + t * t * plan.end.x,
            y: inverse * inverse * plan.start.y
                + 2 * inverse * t * plan.control.y
                + t * t * plan.end.y
        )
    }

    /// How much of the way the chip has made at `time`, both from 0 to 1: the
    /// value of `motion.curve.spring`. It is at the cart after two fifths of
    /// the time, goes a tenth past it and comes back. A `calm` chip goes on
    /// `motion.curve.easeEnter`, which never passes the cart.
    static func way(at time: Double, calm: Bool = false) -> Double {
        let t = min(1, max(0, time))
        let curve = calm ? SeatLayerPickerCurveTokens.easeEnter : SeatLayerPickerCurveTokens.spring
        func bezier(_ first: Double, _ second: Double, _ part: Double) -> Double {
            let rest = 1 - part
            return 3 * rest * rest * part * first + 3 * rest * part * part * second + part * part * part
        }
        var low = 0.0
        var high = 1.0
        for _ in 0 ..< 24 {
            let middle = (low + high) / 2
            if bezier(curve.x1, curve.x2, middle) < t {
                low = middle
            } else {
                high = middle
            }
        }
        return bezier(curve.y1, curve.y2, (low + high) / 2)
    }

    /// How big the chip is at `progress` of its time, and how much of it is
    /// there.
    ///
    /// It appears at just over half size, reaches full size after a fifth, and
    /// shrinks until the count takes over.
    public static func scaleAndOpacity(
        at progress: Double
    ) -> (scale: Double, opacity: Double) {
        let t = min(1, max(0, progress))
        let rise = seatLayerPickerCartChipRise
        if t < rise {
            return (0.6 + 0.4 * (t / rise), t / rise)
        }
        let after = (t - rise) / max(0.0001, 1 - rise)
        return (1 - 0.45 * after, 1 - 0.85 * after)
    }
}

#if canImport(SwiftUI) && canImport(UIKit)
/// Where the chip leaves from: the card's own centre, on the screen.
struct SeatLayerPickerFlightOriginKey: PreferenceKey {
    static var defaultValue: CGPoint?
    static func reduce(value: inout CGPoint?, nextValue: () -> CGPoint?) {
        value = nextValue() ?? value
    }
}

/// Where the chip lands: the cart's summary line, on the screen.
struct SeatLayerPickerFlightTargetKey: PreferenceKey {
    static var defaultValue: CGPoint?
    static func reduce(value: inout CGPoint?, nextValue: () -> CGPoint?) {
        value = nextValue() ?? value
    }
}

/// The two ends of a flight as they were last measured. The card may be gone by
/// the time its ticket flies. Not observed: neither end redraws the picker.
final class SeatLayerPickerFlightAnchors {
    var card: CGPoint?
    var cart: CGPoint?
}

extension View {
    /// Report this view's centre as the chip's departure point.
    func seatLayerPickerFlightOrigin() -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(
                    key: SeatLayerPickerFlightOriginKey.self,
                    value: CGPoint(
                        x: geometry.frame(in: .global).midX,
                        y: geometry.frame(in: .global).midY
                    )
                )
            }
        }
    }

    /// Report this view's centre as the chip's landing point.
    func seatLayerPickerFlightTarget() -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(
                    key: SeatLayerPickerFlightTargetKey.self,
                    value: CGPoint(
                        x: geometry.frame(in: .global).midX,
                        y: geometry.frame(in: .global).midY
                    )
                )
            }
        }
    }
}

extension View {
    /// Keep what the card and the cart below this view report.
    func seatLayerPickerFlightEnds(into anchors: SeatLayerPickerFlightAnchors) -> some View {
        onPreferenceChange(SeatLayerPickerFlightOriginKey.self) { card in
            if let card { anchors.card = card }
        }
        .onPreferenceChange(SeatLayerPickerFlightTargetKey.self) { cart in
            if let cart { anchors.cart = cart }
        }
    }
}

struct SeatLayerPickerSelectionFlightOverlay: View {
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var style
    let moment: SeatLayerPickerSelectionFlightMoment
    let color: Color
    let layout: SeatLayerPickerSelectionFlightLayout
    let reduceMotion: Bool
    /// The ends as they were when the ticket left: the count it lands on grows
    /// with it, and must not move the path.
    @State private var origin: CGPoint?
    @State private var target: CGPoint?
    /// How much of the flight's time is over.
    @State private var time = 0.0
    @State private var visible = true

    init(
        moment: SeatLayerPickerSelectionFlightMoment,
        color: Color,
        layout: SeatLayerPickerSelectionFlightLayout,
        reduceMotion: Bool,
        anchors: SeatLayerPickerFlightAnchors
    ) {
        self.moment = moment
        self.color = color
        self.layout = layout
        self.reduceMotion = reduceMotion
        _origin = State(initialValue: anchors.card)
        _target = State(initialValue: anchors.cart)
    }

    var body: some View {
        GeometryReader { geometry in
            let corner = geometry.frame(in: .global).origin
            let plan = SeatLayerPickerSelectionFlight.plan(
                width: geometry.size.width,
                height: geometry.size.height,
                layout: layout,
                reduceMotion: reduceMotion,
                origin: origin.map { .init(x: $0.x - corner.x, y: $0.y - corner.y) },
                target: target.map { .init(x: $0.x - corner.x, y: $0.y - corner.y) }
            )
            ZStack(alignment: .topLeading) {
                // The landing goes on after the ticket is gone, so its clock is
                // not the ticket's own.
                Color.clear.task(id: moment.id) { await fly(plan) }
                if visible, !plan.skipped {
                    Text(moment.label)
                        .seatLayerPickerFont(size: 11, weight: .bold)
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundColor(seatLayerPickerFlyingInk(color))
                        .padding(.horizontal, 7)
                        .frame(minWidth: 24, minHeight: 24)
                        .background(Capsule().fill(color))
                        .modifier(SeatLayerPickerFlightStep(time: time, plan: plan))
                }
            }
        }
        // Origin and target are measured on screen; a right-to-left layout
        // would mirror the flight's path.
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @MainActor
    private func fly(_ plan: SeatLayerPickerSelectionFlightPlan) async {
        if !plan.skipped {
            time = 0
            visible = true
            await Task.yield()
            // The spring is worked out in every step: as the animation's own
            // curve it stopped at the cart, and the ticket stood there faint.
            withAnimation(.linear(duration: Double(plan.durationMilliseconds) / 1000)) {
                time = 1
            }
            try? await Task.sleep(nanoseconds: UInt64(plan.durationMilliseconds) * 1_000_000)
            guard !Task.isCancelled else { return }
            visible = false
        }
        // The landing is the ticket's to call: the count swells and the map
        // pulls back only now.
        presentation.chipDidLand()
        try? await Task.sleep(
            nanoseconds: UInt64(SeatLayerPickerMotionDurationTokens.bump) * 1_000_000
        )
        guard !Task.isCancelled else { return }
        presentation.endCartLanding()
    }
}

/// Ink that reads on a category colour nobody chose for legibility.
func seatLayerPickerFlyingInk(_ fill: Color) -> Color {
    SeatLayerPickerInk.relativeLuminance(SeatLayerPickerInkColor(fill)) > 0.5
        ? Color(red: 0x11 / 255, green: 0x11 / 255, blue: 0x11 / 255)
        : .white
}

/// The ticket at one step of its way: where it is, how big, and how much of it
/// is there. Worked out for every frame, so it is seen whole on the way and not
/// only between its two ends.
private struct SeatLayerPickerFlightStep: ViewModifier, Animatable {
    var time: Double
    let plan: SeatLayerPickerSelectionFlightPlan

    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func body(content: Content) -> some View {
        let point = SeatLayerPickerSelectionFlight.place(
            at: SeatLayerPickerSelectionFlight.way(at: time, calm: plan.calm),
            in: plan
        )
        let figure = SeatLayerPickerSelectionFlight.scaleAndOpacity(at: time)
        content
            .scaleEffect(figure.scale)
            .opacity(figure.opacity)
            .position(x: point.x, y: point.y)
    }
}
#endif
