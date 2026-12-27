#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// Supplies one stable controller to a tree of custom picker components.
public struct SeatLayerPickerScope<Content: View>: View {
    @StateObject private var controller: SeatLayerPickerController
    @StateObject private var presentation: SeatLayerPickerPresentationModel
    private let style: SeatLayerPickerStyleEnvironment
    private let styles: SeatLayerPickerStyles
    private let builders: SeatLayerPickerBuilders
    private let content: (SeatLayerPickerController) -> Content

    public init(
        controller: SeatLayerPickerController? = nil,
        presentation: SeatLayerPickerPresentationModel? = nil,
        options: SeatLayerPickerOptions = .init(),
        theme: SeatLayerPickerTheme = .init(),
        themeMode: SeatLayerPickerThemeMode = .auto,
        strings: SeatLayerPickerStrings = .init(),
        styles: SeatLayerPickerStyles = .init(),
        builders: SeatLayerPickerBuilders = .init(),
        hapticAdapter: (any SeatLayerPickerHapticAdapter)? = nil,
        @ViewBuilder content: @escaping (SeatLayerPickerController) -> Content
    ) {
        let resolved = presentation?.controller ?? controller ?? SeatLayerPickerController()
        presentation?.update(options: options)
        resolved.configureHaptics(
            enabled: options.haptics,
            adapter: options.haptics
                ? (hapticAdapter ?? SeatLayerPickerUIKitHapticAdapter())
                : nil
        )
        _controller = StateObject(wrappedValue: resolved)
        _presentation = StateObject(
            wrappedValue: presentation ?? SeatLayerPickerPresentationModel(
                controller: resolved,
                options: options
            )
        )
        style = SeatLayerPickerStyleEnvironment(
            mode: themeMode,
            theme: theme,
            strings: strings,
            options: options
        )
        self.styles = styles
        self.builders = builders
        self.content = content
    }

    public var body: some View {
        content(controller)
            .modifier(SeatLayerPickerKeyboardHold())
            .environmentObject(controller)
            .environmentObject(presentation)
            .environment(\.seatLayerPickerStyle, style)
            .environment(\.seatLayerPickerStyles, styles)
            .environment(\.seatLayerPickerBuilders, builders)
            .environment(\.seatLayerPickerVenueShown, controller.venueShown)
            .environment(\.locale, style.strings.resolvedLocale)
            .environment(
                \.layoutDirection,
                style.strings.usesRightToLeftLayout ? .rightToLeft : .leftToRight
            )
    }
}

/// SwiftUI map-only component for custom native compositions.
public struct SeatLayerPickerMap: UIViewRepresentable {
    public typealias UIViewType = SeatLayerPickerMapView

    private let configuration: SeatLayerConfiguration
    private let options: SeatLayerPickerOptions
    private let controller: SeatLayerPickerController
    private let theme: SeatLayerPickerPageTheme
    private let showVenueWhileLoading: Bool
    /// What the ready-made picker has VoiceOver say of a map it cannot go into.
    var spokenAsOne: SeatLayerPickerMapWords?
    /// What the ready-made picker will cover of the map.
    var venueInsets: SeatLayerPickerVenueInsets?
    /// Whether the ready-made picker shows the venue in 3D now.
    var in3D = false

    /// The map for a layout of your own.
    ///
    /// `showVenueWhileLoading` shows the venue's own blocks on the page while the
    /// map is built, on a page with `venue-sketch-v1`. They stand on the
    /// background of `mapTheme`, or on the picker's own; a see-through one shows
    /// no blocks. A cover of your own over the map has to go once
    /// `SeatLayerPickerController.venueShown` is true, or nobody sees them. It is
    /// read when the page loads. The ready-made picker shows them by itself.
    public init(
        configuration: SeatLayerConfiguration,
        options: SeatLayerPickerOptions = .init(),
        controller: SeatLayerPickerController,
        themeMode: SeatLayerPickerThemeMode? = .auto,
        mapTheme: SeatLayerPickerMapTheme? = nil,
        showVenueWhileLoading: Bool = false
    ) {
        self.configuration = configuration
        self.options = options
        self.controller = controller
        theme = SeatLayerPickerPageTheme(mode: themeMode, mapTheme: mapTheme)
        self.showVenueWhileLoading = showVenueWhileLoading
    }

    public func makeUIView(context: Context) -> SeatLayerPickerMapView {
        let view = SeatLayerPickerMapView(
            configuration: configuration,
            options: options,
            controller: controller
        )
        context.coordinator.mapView = view
        view.showVenue(venueSketch(in: context.environment))
        view.open(in: theme)
        // Known before the page is ready, so a page loaded again after a first
        // one that failed has its colours too.
        controller.themeRequest = (theme.mode, theme.mapTheme)
        Task { @MainActor in
            do {
                _ = try await view.load()
                // What changed while it loaded. The page leaves out what it has.
                let now = controller.themeRequest ?? (theme.mode, theme.mapTheme)
                try await controller.setThemeMode(now.mode, mapTheme: now.mapTheme)
            } catch let error as SeatLayerError {
                controller.record(error)
            } catch {
                controller.record(.transport(error.localizedDescription))
            }
        }
        return view
    }

    public func updateUIView(_ uiView: SeatLayerPickerMapView, context: Context) {
        uiView.speak(asOneElement: spokenAsOne)
        uiView.use(configuration, options: options)
        uiView.showVenue(venueSketch(in: context.environment))
        // New prices reach the open map without a reload.
        let pricing = options.pricing?.bridgeValue
        if context.coordinator.pricing != pricing {
            context.coordinator.pricing = pricing
            let sent = options.pricing
            Task { @MainActor in
                try? await controller.setPricing(sent)
            }
        }
        uiView.open(in: theme)
        guard context.coordinator.theme.hears(of: theme, in3D: in3D) else { return }
        context.coordinator.theme = theme
        Task { @MainActor in
            try? await controller.setThemeMode(theme.mode, mapTheme: theme.mapTheme)
        }
    }

    func spoken(asOneElement words: SeatLayerPickerMapWords?) -> SeatLayerPickerMap {
        var map = self
        map.spokenAsOne = words
        return map
    }

    func covered(by insets: SeatLayerPickerVenueInsets) -> SeatLayerPickerMap {
        var map = self
        map.venueInsets = insets
        return map
    }

    func shown(in3D: Bool) -> SeatLayerPickerMap {
        var map = self
        map.in3D = in3D
        return map
    }

    /// The blocks in the colours the map has now, or nil where nobody asks.
    private func venueSketch(in environment: EnvironmentValues) -> SeatLayerPickerVenueSketch? {
        guard showVenueWhileLoading else { return nil }
        var style = environment.seatLayerPickerStyle
        if let mode = theme.mode, mode != .auto { style.mode = mode }
        if let background = theme.mapTheme?.background { style.theme.map.background = background }
        let palette = resolveSeatLayerPickerPalette(
            style: style,
            colorScheme: environment.colorScheme,
            snapshot: nil
        )
        guard let ground = palette.mapTheme.background else { return nil }
        return SeatLayerPickerVenueSketch(
            ground: ground,
            ink: palette.textHex,
            insets: venueInsets
        )
    }

    public static func dismantleUIView(_ uiView: SeatLayerPickerMapView, coordinator: Coordinator) {
        Task { @MainActor in await uiView.destroy() }
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(theme: theme, pricing: options.pricing?.bridgeValue)
    }

    public final class Coordinator {
        fileprivate weak var mapView: SeatLayerPickerMapView?
        fileprivate var theme: SeatLayerPickerPageTheme
        /// The prices the page was last given: at load, then by `setPricing`.
        fileprivate var pricing: JSONValue?

        fileprivate init(theme: SeatLayerPickerPageTheme, pricing: JSONValue?) {
            self.theme = theme
            self.pricing = pricing
        }
    }
}

/// Reusable native overview action for custom chrome.
public struct SeatLayerPickerOverviewButton<Label: View>: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerPickerStyle) private var style
    private let label: () -> Label

    public init(@ViewBuilder label: @escaping () -> Label) {
        self.label = label
    }

    public var body: some View {
        Button {
            Task { @MainActor in
                do {
                    _ = try await controller.overview()
                } catch let error as SeatLayerError {
                    controller.record(error)
                } catch {
                    controller.record(.transport(error.localizedDescription))
                }
            }
        } label: {
            label()
        }
        .disabled(!controller.isReady)
        .accessibilityLabel(style.strings.text(.overview))
    }
}

public struct SeatLayerPickerOverviewLabel: View {
    @Environment(\.seatLayerPickerStyle) private var style

    public init() {}

    public var body: some View {
        Label(style.strings.text(.overview), systemImage: "rectangle.inset.filled.and.person.filled")
    }
}

public extension SeatLayerPickerOverviewButton where Label == SeatLayerPickerOverviewLabel {
    init() {
        self.init { SeatLayerPickerOverviewLabel() }
    }
}
#endif
