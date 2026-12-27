import XCTest
@testable import SeatLayer

/// A page opens in the app's mode and colours, so it draws its map and its 3D
/// view once, and an open page hears of a change.
final class PickerPageThemeTests: XCTestCase {
    private let dark = SeatLayerPickerPageTheme(
        mode: .dark,
        mapTheme: SeatLayerPickerMapTheme(
            background: "#0d0e12",
            rowLabelColor: "#c7cbd6",
            textColor: "#eef0f6",
            selectionColor: "#A7DEC8"
        )
    )

    private func told(_ theme: SeatLayerPickerPageTheme, of profile: SeatLayerBridgeProfile = .picker()) -> JSONValue? {
        profile.opening(in: theme)
            .initPayload(configuration: SeatLayerConfiguration(event: "ev_demo"))["config"]
    }

    func testThePageOpensInTheModeAndTheColours() {
        let config = told(dark)

        XCTAssertEqual(config?["theme"], ["mode": "dark"])
        XCTAssertEqual(config?["mapTheme"], [
            "background": "#0d0e12",
            "rowLabelColor": "#c7cbd6",
            "textColor": "#eef0f6",
            "selectionColor": "#A7DEC8",
        ])
    }

    func testWithoutAThemeThePageKeepsItsOwn() {
        let config = told(SeatLayerPickerPageTheme(), of: SeatLayerBridgeProfile.picker().opening(in: dark))

        XCTAssertNil(config?["theme"])
        XCTAssertNil(config?["mapTheme"])
        XCTAssertNil(told(SeatLayerPickerPageTheme(mode: .auto))?["mapTheme"])
    }

    /// The page does not open at all with a colour it cannot read.
    func testAColourThePageCannotReadStaysHere() {
        for color in ["", "0d0e12", "#0d0e1", "#0d0e12ff", "transparent", "#0d0e1g"] {
            var theme = dark
            theme.mapTheme?.background = color
            let config = told(theme)
            XCTAssertEqual(config?["theme"], ["mode": "dark"], color)
            XCTAssertNil(config?["mapTheme"], color)
        }
    }

    /// The page builds its 3D view anew for a change.
    func testTheAccentOfTheOrganizerWaitsWhileTheVenueStandsIn3D() {
        var branded = dark
        branded.mapTheme?.selectionColor = "#C4122F"

        XCTAssertFalse(dark.hears(of: branded, in3D: true))
        XCTAssertTrue(dark.hears(of: branded, in3D: false))
        XCTAssertFalse(branded.hears(of: branded, in3D: false))
    }

    func testAnyOtherChangeIsToldAtOnce() {
        var light = dark
        light.mode = .light
        var ground = dark
        ground.mapTheme?.background = "#e9edf4"
        ground.mapTheme?.selectionColor = "#C4122F"

        for next in [light, ground, SeatLayerPickerPageTheme(mode: .dark)] {
            XCTAssertTrue(dark.hears(of: next, in3D: true))
        }
    }
}
