import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// The light that crosses the seat card's primary answer, and the ring that
/// breathes around it: what is handed to the system's renderer.
@MainActor
final class SeatCardInviteTests: XCTestCase {
    private let box = CGRect(x: 0, y: 0, width: 240, height: 44)

    func testTheRingBreathesAroundAButtonThatStandsStill() throws {
        let view = SeatLayerPickerInviteRingView(frame: box)
        view.color = .red
        let window = show(view)
        defer { window.isHidden = true }

        let breath = try XCTUnwrap(view.ring.animation(forKey: "invite") as? CABasicAnimation)
        XCTAssertEqual(breath.keyPath, "opacity")
        XCTAssertEqual(breath.duration, 1.2, accuracy: 0.001)
        XCTAssertTrue(breath.autoreverses)
        XCTAssertEqual(breath.repeatCount, .infinity)
        XCTAssertEqual(view.ring.opacity, 0, "at rest before the first breath")
        // Six points wide, and all of it outside the button.
        XCTAssertEqual(view.ring.lineWidth, 6)
        XCTAssertEqual(view.ring.path?.boundingBoxOfPath, box.insetBy(dx: -3, dy: -3))
    }

    func testTheLightCrossesOnceFromOutsideToOutside() throws {
        let view = SeatLayerPickerInviteLightView(frame: box)
        view.ink = .black
        let window = show(view)
        defer { window.isHidden = true }

        XCTAssertEqual(view.light.frame.maxX, 0, "it waits outside the button")
        XCTAssertTrue(view.clipsToBounds)
        let crossing = try XCTUnwrap(view.light.animation(forKey: "invite") as? CABasicAnimation)
        XCTAssertEqual(crossing.keyPath, "transform.translation.x")
        XCTAssertEqual(crossing.toValue as? CGFloat, 2 * box.width)
        XCTAssertEqual(crossing.duration, 0.7, accuracy: 0.001)
        XCTAssertEqual(crossing.repeatCount, 0)
    }

    /// A press or a screen reader finds the button, never what is drawn on it.
    func testNeitherIsInTheWay() {
        for view in [
            SeatLayerPickerInviteRingView(frame: box),
            SeatLayerPickerInviteLightView(frame: box),
        ] as [UIView] {
            XCTAssertFalse(view.isUserInteractionEnabled)
            XCTAssertFalse(view.isAccessibilityElement)
        }
    }

    private func show(_ view: UIView) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.addSubview(view)
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }
}
