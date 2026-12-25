import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// The seat card's buttons in every language the picker speaks, on the
/// narrowest phones, at every text size: no word is ever cut, and none is drawn
/// smaller.
///
/// Label widths come from the same measure the card uses to lay the buttons
/// out, so these run in a simulator, where the system font is the one the card
/// draws with.
@available(iOS 16.0, *)
@MainActor
final class SeatCardAnswerFitTests: XCTestCase {
    private let phones: [Double] = [320, 375, 390]
    private let pad = 2 * SeatLayerPickerSizeTokens.confirmBodyPadX
    private let gap = SeatLayerPickerSizeTokens.confirmActionGap

    func testNoWordOfAButtonIsCutInAnyLanguage() {
        var cut: [String] = []
        for locale in SeatLayerPickerStrings.supportedLocales {
            let strings = SeatLayerPickerStrings(localeIdentifier: locale)
            let answers = [
                strings.text(.addSeat), strings.text(.select), strings.text(.removeSeat),
                strings.text(SeatLayerPickerPluralKeys.addSeats, count: 12),
                strings.text(SeatLayerPickerPluralKeys.removeSeats, count: 12),
            ]
            for size in [DynamicTypeSize.large, .accessibility5] {
                for look in [strings.text(.lookAround), strings.text(.viewFromHere)] {
                    for answer in answers {
                        for phone in phones {
                            let room = phone - pad
                            let widths = (
                                answer: answerWidth([answer, strings.text(.added)], at: size),
                                look: lookWidth(look, at: size)
                            )
                            let fits: Bool
                            switch seatLayerPickerGoRow(
                                available: room, answer: widths.answer, look: widths.look
                            ) {
                            case .beside(let shown):
                                fits = shown >= widths.look && room - gap - shown >= widths.answer
                            case .stacked:
                                // Alone in its row a button may take a second
                                // line, and still never breaks a word.
                                fits = longestWord(answer, .primary, at: size) + pad <= room
                                    && lookWidth(longest(look), at: size) <= room
                            }
                            if !fits { cut.append("\(locale) \(answer) | \(look) \(Int(phone)) \(size)") }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(cut, [])
    }

    /// English at the platform's own text size has both in one row on a
    /// 390-point phone.
    func testEnglishHasBothButtonsInOneRowOnA390PointPhone() {
        let strings = SeatLayerPickerStrings(localeIdentifier: "en")
        let row = seatLayerPickerGoRow(
            available: 390 - pad,
            answer: answerWidth([strings.text(.addSeat), strings.text(.added)], at: .large),
            look: lookWidth(strings.text(.lookAround), at: .large)
        )
        XCTAssertNotEqual(row, .stacked)
    }

    private func answerWidth(_ labels: [String], at size: DynamicTypeSize) -> Double {
        labels.map { width($0, .primary, at: size) }.max().map { $0 + pad } ?? 0
    }

    private func lookWidth(_ label: String, at size: DynamicTypeSize) -> Double {
        SeatLayerPickerCardLookButton.widthBeside(
            SeatLayerPickerCardLook(symbol: "cube", label: label, name: label, action: nil),
            dynamicTypeSize: size,
            boldText: false
        )
    }

    private func width(_ text: String, _ type: SeatLayerPickerCardType, at size: DynamicTypeSize) -> Double {
        type.width(of: text, dynamicTypeSize: size, boldText: false)
    }

    private func longest(_ label: String) -> String {
        label.split(separator: " ").map(String.init).max { $0.count < $1.count } ?? label
    }

    private func longestWord(
        _ label: String,
        _ type: SeatLayerPickerCardType,
        at size: DynamicTypeSize
    ) -> Double {
        label.split(separator: " ").map { width(String($0), type, at: size) }.max() ?? 0
    }
}
