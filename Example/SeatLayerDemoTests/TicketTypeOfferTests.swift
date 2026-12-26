import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// An offer stands beside the name of the ticket type whose price it sets, and
/// under it where one line has no room for both.
@available(iOS 16.0, *)
@MainActor
final class TicketTypeOfferTests: XCTestCase {
    func testAnOfferStandsOnTheLineOfAShortName() {
        XCTAssertEqual(height(of: "Adult", offer: "Early bird"), height(of: "Adult"), accuracy: 0.5)
    }

    func testAnOfferGoesUnderALongName() {
        let name = "Season ticket holder, premium lounge"
        XCTAssertGreaterThan(height(of: name, offer: "Early bird"), height(of: name) + 8)
    }

    /// How tall the row of a type is on a 390-point phone.
    private func height(of name: String, offer: String? = nil) -> CGFloat {
        let rows = SeatLayerPickerTicketTierChoices(
            tiers: [CategoryTier(id: "type", name: name, price: 63.44)],
            fallbackCurrency: "EUR",
            selection: .constant("type"),
            offers: offer.map { ["type": SeatLayerPriceOffer(name: $0, earlyBird: true)] } ?? [:]
        )
        return UIHostingController(rootView: rows)
            .sizeThatFits(in: CGSize(width: 358, height: 1_000)).height
    }
}
