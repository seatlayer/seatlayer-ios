import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// The seat card's answers in every language the picker speaks, on the
/// narrowest phones, at the largest text: the primary answer is never cut.
///
/// Label widths come from the same measure the card uses to lay the answers
/// out, so these run in a simulator, where the system font is the one the card
/// draws with.
@available(iOS 16.0, *)
final class SeatCardAnswerFitTests: XCTestCase {
    private let phones: [Double] = [320, 375, 390]

    func testThePrimaryAnswerIsNotCutInAnyLanguageAtTheLargestText() {
        let largest = DynamicTypeSize.accessibility5
        let square = self.square(at: largest)
        var cut: [String] = []
        for locale in SeatLayerPickerStrings.supportedLocales {
            let strings = SeatLayerPickerStrings(localeIdentifier: locale)
            let look = lookWidth(strings.text(.seeItIn3D), at: largest)
            for key in [SeatLayerPickerStringKey.addSeat, .select, .removeSeat] {
                let primary = max(
                    primaryWidth(strings.text(.added), at: largest),
                    primaryWidth(strings.text(key), at: largest)
                )
                for phone in phones {
                    let available = row(on: phone)
                    for middle in [nil, look] {
                        let layout = seatLayerPickerAnswerRow(
                            available: available,
                            squares: square + seatLayerPickerAnswerGap,
                            square: square,
                            look: middle,
                            primary: primary
                        )
                        var room = available
                        if !layout.stacked {
                            room -= square + seatLayerPickerAnswerGap
                            if let middle {
                                room -= (layout.words ? middle : square) + seatLayerPickerAnswerGap
                            }
                        }
                        if room < primary * seatLayerPickerPrimaryMinimumScale
                            + seatLayerPickerPrimaryChrome {
                            cut.append("\(locale) \(key.rawValue) \(Int(phone)) 3D=\(middle != nil)")
                        }
                    }
                }
            }
        }
        XCTAssertEqual(cut, [], "answers cut at the largest text")
    }

    /// English at the platform's own text size says "See it in 3D" in words
    /// beside "Add seat" on a 390-point phone.
    func testEnglishKeepsItsWordsOnA390PointPhone() {
        let strings = SeatLayerPickerStrings(localeIdentifier: "en")
        let square = self.square(at: .large)
        XCTAssertEqual(
            seatLayerPickerAnswerRow(
                available: row(on: 390),
                squares: square + seatLayerPickerAnswerGap,
                square: square,
                look: lookWidth(strings.text(.seeItIn3D), at: .large),
                primary: primaryWidth(strings.text(.addSeat), at: .large)
            ),
            SeatLayerPickerAnswerRow(stacked: false, words: true)
        )
    }

    /// The card is the screen less its gutters, at most its own width, and the
    /// row is the card less 10 points a side.
    private func row(on phone: Double) -> Double {
        min(
            SeatLayerPickerSizeTokens.confirmCardMaxWidth,
            phone - 2 * SeatLayerPickerSizeTokens.confirmCardGutter
        ) - 20
    }

    private func square(at size: DynamicTypeSize) -> Double {
        SeatLayerPickerSizeTokens.confirmActionHeight
            * min(SeatLayerPickerTypeScaleTokens.card, seatLayerPickerTypeScale(size))
    }

    private func primaryWidth(_ text: String, at size: DynamicTypeSize) -> Double {
        seatLayerPickerCardTextWidth(
            text,
            size: SeatLayerPickerSizeTokens.confirmPrimaryFontSize,
            weight: .bold,
            dynamicTypeSize: size
        )
    }

    private func lookWidth(_ text: String, at size: DynamicTypeSize) -> Double {
        let glyph = Double(seatLayerPickerCardScaled(
            SeatLayerPickerSizeTokens.confirmActionIconSize,
            dynamicTypeSize: size
        )) * 1.3
        return 2 * SeatLayerPickerSizeTokens.confirm3dPadX
            + glyph
            + SeatLayerPickerSizeTokens.confirm3dGap
            + seatLayerPickerCardTextWidth(
                text,
                size: SeatLayerPickerSizeTokens.confirm3dFontSize,
                weight: .bold,
                dynamicTypeSize: size
            )
    }
}
