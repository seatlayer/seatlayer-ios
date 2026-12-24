import SwiftUI
import UIKit
import XCTest
@testable import SeatLayer

/// What the picker asks the page to show while it builds the map, and how its
/// own loading picture gives way to it.
///
/// Read in a window, because SwiftUI resolves the colours and the layout. The
/// page is a blank one that never answers, so the picker stays loading.
@available(iOS 16.0, *)
@MainActor
final class VenueWhileLoadingTests: XCTestCase {
    private let centre = CGPoint(x: 195, y: 420)

    // MARK: - What the page is asked for

    func testAPhoneAsksInTheColoursOfItsMapWithTheBandOfItsControls() async throws {
        let window = host(picker())
        defer { window.isHidden = true }
        try await settle()
        let sketch = try XCTUnwrap(try map(in: window).venueSketch)
        XCTAssertEqual(sketch.ground, "#e9edf4")
        XCTAssertEqual(sketch.ink, "#172033")
        let insets = try XCTUnwrap(sketch.insets?.with3D)
        XCTAssertEqual(insets.top, SeatLayerPickerReadyMetrics.topRailHeight(railScale: 1))
        XCTAssertEqual(insets.right, SeatLayerPickerReadyMetrics.mapControlColumnInset)
    }

    /// The map ends where the side panel starts, so the page is not told of the
    /// panel: it would leave the panel's width free a second time.
    func testATabletsPanelStandsBesideTheMapAndIsNotCountedAsItsCover() async throws {
        let window = host(picker(), size: GoldenCanvas.tablet)
        defer { window.isHidden = true }
        try await settle()
        let page = try map(in: window)
        XCTAssertEqual(
            page.convert(page.bounds, to: window).maxX,
            GoldenCanvas.tablet.width - CGFloat(SeatLayerPickerReadyMetrics.wideRailWidth),
            accuracy: 1
        )
        let insets = try XCTUnwrap(page.venueSketch?.insets)
        XCTAssertEqual(insets.onMap.top, 0)
        XCTAssertEqual(insets.onMap.right, SeatLayerPickerReadyMetrics.mapControlColumnInset)
    }

    func testADarkPickerAsksInDarkColoursAndKeepsItsPage() async throws {
        let window = host(picker())
        defer { window.isHidden = true }
        try await settle()
        let page = try map(in: window)
        let light = try XCTUnwrap(page.venueSketch)

        try show(picker(themeMode: .dark), in: window)
        try await settle()
        let dark = try XCTUnwrap(page.venueSketch)
        XCTAssertNotEqual(dark.ground, light.ground)
        XCTAssertNotEqual(dark.ink, light.ink)
        XCTAssertTrue(try map(in: window) === page, "a new colour loaded the page again")
    }

    func testNothingIsAskedUnderALoadingPictureOfTheAppsOwn() async throws {
        let builders = SeatLayerPickerBuilders(loading: { _ in AnyView(Text("One moment")) })
        let window = host(picker(builders: builders))
        defer { window.isHidden = true }
        try await settle()
        XCTAssertNil(try map(in: window).venueSketch)
    }

    func testALayoutOfTheAppsOwnAsksOnlyWhereItSaysSo() async throws {
        let window = host(ownLayout(showVenueWhileLoading: false))
        defer { window.isHidden = true }
        try await settle()
        XCTAssertNil(try map(in: window).venueSketch)

        try show(ownLayout(showVenueWhileLoading: true), in: window)
        try await settle()
        let sketch = try XCTUnwrap(try map(in: window).venueSketch)
        XCTAssertEqual(sketch.ground, "#e9edf4")
        XCTAssertNil(sketch.insets)

        // The app's own picture shows through a ground like this one.
        try show(ownLayout(showVenueWhileLoading: true, background: "#00000000"), in: window)
        try await settle()
        XCTAssertNil(try map(in: window).venueSketch)
    }

    // MARK: - The loading view

    func testNoTapReachesTheMapWhileItLoads() async throws {
        let controller = SeatLayerPickerController()
        let window = host(picker(controller: controller))
        defer { window.isHidden = true }
        try await settle()
        let page = try map(in: window)
        XCTAssertTrue(page.bounds.contains(page.convert(centre, from: window)))
        XCTAssertFalse(try XCTUnwrap(window.hitTest(centre, with: nil)).isDescendant(of: page))

        controller.acceptVenueShown()
        try await settle()
        XCTAssertFalse(try XCTUnwrap(window.hitTest(centre, with: nil)).isDescendant(of: page))
    }

    /// Over red, which stands for the page.
    func testTheLoadingPictureGivesWayAndASlowOpeningStillSaysSo() async throws {
        let corner = CGPoint(x: 20, y: 500)
        let covered = host(loadingView(venueShown: false))
        defer { covered.isHidden = true }
        try await settle()
        XCTAssertFalse(try isRed(covered, at: corner))

        let shown = host(loadingView(venueShown: true))
        defer { shown.isHidden = true }
        try await settle()
        XCTAssertTrue(try isRed(shown, at: corner))
        XCTAssertTrue(try isRed(shown, at: centre))
        XCTAssertTrue(try footIsRed(shown), "the words are not due yet")

        try await Task.sleep(nanoseconds: UInt64((seatLayerPickerSlowOpeningSeconds + 0.5) * 1_000_000_000))
        try await settle()
        XCTAssertFalse(try footIsRed(shown), "the words stand at the foot of the map")
        XCTAssertTrue(try isRed(shown, at: centre))
    }

    // MARK: - Harness

    private var configuration: SeatLayerConfiguration {
        var configuration = SeatLayerConfiguration(event: "ev_demo")
        configuration.pageURL = URL(string: "about:blank")
        return configuration
    }

    private func picker(
        controller: SeatLayerPickerController? = nil,
        themeMode: SeatLayerPickerThemeMode = .light,
        builders: SeatLayerPickerBuilders = SeatLayerPickerBuilders()
    ) -> AnyView {
        AnyView(SeatLayerPicker(
            configuration: configuration,
            controller: controller,
            themeMode: themeMode,
            builders: builders,
            onCheckout: { _ in }
        ))
    }

    private func ownLayout(showVenueWhileLoading: Bool, background: String? = nil) -> AnyView {
        let configuration = configuration
        return AnyView(SeatLayerPickerScope(themeMode: .light) { controller in
            SeatLayerPickerMap(
                configuration: configuration,
                controller: controller,
                mapTheme: SeatLayerPickerMapTheme(background: background),
                showVenueWhileLoading: showVenueWhileLoading
            )
        })
    }

    private func loadingView(venueShown: Bool) -> AnyView {
        AnyView(ZStack {
            Color(UIColor(red: 1, green: 0, blue: 0, alpha: 1))
                .ignoresSafeArea()
            SeatLayerPickerLoadingView()
        }
        .environment(\.seatLayerPickerVenueShown, venueShown))
    }

    private func host(_ view: AnyView, size: CGSize = GoldenCanvas.size) -> UIWindow {
        SeatLayerPickerMotion.capturing = true
        let controller = UIHostingController(rootView: view)
        controller.view.frame = CGRect(origin: .zero, size: size)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: size)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: size))
        }
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    private func show(_ view: AnyView, in window: UIWindow) throws {
        let controller = try XCTUnwrap(window.rootViewController as? UIHostingController<AnyView>)
        controller.rootView = view
    }

    private func settle() async throws {
        for _ in 0..<6 {
            try await Task.sleep(nanoseconds: 50_000_000)
            turnRunLoop()
        }
    }

    /// One short run-loop turn, so SwiftUI lays out what the last change
    /// asked for. Not callable from an async context under Swift 6.
    private func turnRunLoop() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }

    private func map(in window: UIWindow) throws -> SeatLayerPickerMapView {
        window.layoutIfNeeded()
        return try XCTUnwrap(mapView(under: window))
    }

    private func mapView(under view: UIView) -> SeatLayerPickerMapView? {
        if let map = view as? SeatLayerPickerMapView { return map }
        for child in view.subviews {
            if let map = mapView(under: child) { return map }
        }
        return nil
    }

    /// Whether the foot of the canvas is red all the way down its middle.
    private func footIsRed(_ window: UIWindow) throws -> Bool {
        for y in stride(from: 740, to: 844, by: 4) {
            guard try isRed(window, at: CGPoint(x: 195, y: y)) else { return false }
        }
        return true
    }

    /// Whether the red ground shows through at `point`.
    private func isRed(_ window: UIWindow, at point: CGPoint) throws -> Bool {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cgImage = try XCTUnwrap(image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(
            cgImage,
            in: CGRect(
                x: -point.x,
                y: point.y - CGFloat(cgImage.height) + 1,
                width: CGFloat(cgImage.width),
                height: CGFloat(cgImage.height)
            )
        )
        return pixel[0] > 200 && pixel[1] < 90 && pixel[2] < 90
    }
}
