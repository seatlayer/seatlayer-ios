#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

// What asks for a press on the primary answer: a light that crosses the button
// once, then a ring that breathes around it. Both are handed to the system's
// renderer once and run there, so the app does nothing for a frame of them,
// however long a card stays open.

/// How wide the ring around the button is.
private let ringWidth: CGFloat = 6
/// How deep the ring's colour goes at the top of a breath.
private let ringInk: CGFloat = 0.35
/// How deep the light goes.
private let lightInk: CGFloat = 0.24

/// The breathing ring. It keeps its size and fades in and out, so the button
/// inside it stands still.
struct SeatLayerPickerInviteRing: UIViewRepresentable {
    let color: Color

    func makeUIView(context: Context) -> SeatLayerPickerInviteRingView {
        SeatLayerPickerInviteRingView()
    }

    func updateUIView(_ view: SeatLayerPickerInviteRingView, context: Context) {
        view.color = UIColor(color)
    }
}

/// The light in the button's own ink. It comes in at one end of the button and
/// goes out at the other.
struct SeatLayerPickerInviteLight: UIViewRepresentable {
    let ink: Color

    func makeUIView(context: Context) -> SeatLayerPickerInviteLightView {
        SeatLayerPickerInviteLightView()
    }

    func updateUIView(_ view: SeatLayerPickerInviteLightView, context: Context) {
        view.ink = UIColor(ink)
    }
}

/// A view over or under the button that is only ever looked at.
class SeatLayerPickerInviteView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = .clear
        prepare()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Set the view's layer up, once.
    func prepare() {}

    /// Change a layer at once: a layer fades every change of its own accord.
    fileprivate func atOnce(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    /// Start `animation` on `layer` after `delay` milliseconds. At rest before
    /// and after it, the layer keeps its own values.
    fileprivate func start(_ animation: CABasicAnimation, on layer: CALayer, after delay: Int) {
        animation.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + Double(delay) / 1000
        // An animation is dropped when the app leaves the screen, and a card
        // the buyer comes back to is still asking.
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: "invite")
    }
}

final class SeatLayerPickerInviteRingView: SeatLayerPickerInviteView {
    let ring = CAShapeLayer()

    var color: UIColor = .clear {
        didSet { atOnce { ring.strokeColor = color.withAlphaComponent(ringInk).cgColor } }
    }

    override func prepare() {
        ring.fillColor = nil
        ring.lineWidth = ringWidth
        ring.opacity = 0
        layer.addSublayer(ring)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        atOnce {
            ring.frame = bounds
            ring.path = UIBezierPath(
                roundedRect: bounds.insetBy(dx: -ringWidth / 2, dy: -ringWidth / 2),
                cornerRadius: SeatLayerPickerRadiusTokens.button + ringWidth / 2
            ).cgPath
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, ring.animation(forKey: "invite") == nil else { return }
        let breath = CABasicAnimation(keyPath: "opacity")
        breath.fromValue = 0
        breath.toValue = 1
        breath.duration = Double(SeatLayerPickerMotionDurationTokens.inviteBreathe) / 2000
        breath.autoreverses = true
        breath.repeatCount = .infinity
        // The web's own curve for each half of a breath.
        breath.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.6, 1)
        start(breath, on: ring, after: SeatLayerPickerMotionDurationTokens.inviteBreatheDelay)
    }
}

final class SeatLayerPickerInviteLightView: SeatLayerPickerInviteView {
    let light = CAGradientLayer()

    var ink: UIColor = .clear {
        didSet {
            atOnce {
                light.colors = [0, lightInk, lightInk, 0].map { ink.withAlphaComponent($0).cgColor }
            }
        }
    }

    override func prepare() {
        clipsToBounds = true
        light.startPoint = CGPoint(x: 0, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 0.5)
        light.locations = [0, 0.32, 0.68, 1]
        layer.addSublayer(light)
    }

    /// The band is as wide as the button and waits wholly outside its start.
    override func layoutSubviews() {
        super.layoutSubviews()
        atOnce { light.frame = bounds.offsetBy(dx: -bounds.width, dy: 0) }
        guard window != nil, bounds.width > 0, light.animation(forKey: "invite") == nil else { return }
        let crossing = CABasicAnimation(keyPath: "transform.translation.x")
        crossing.fromValue = 0
        crossing.toValue = 2 * bounds.width
        crossing.duration = Double(SeatLayerPickerMotionDurationTokens.inviteSweep) / 1000
        let curve = SeatLayerPickerCurveTokens.easeEnter
        crossing.timingFunction = CAMediaTimingFunction(
            controlPoints: Float(curve.x1), Float(curve.y1), Float(curve.x2), Float(curve.y2)
        )
        start(crossing, on: light, after: SeatLayerPickerMotionDurationTokens.inviteDelay)
    }
}
#endif
