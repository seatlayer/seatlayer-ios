#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
#endif

/// Stable ownership points for replacing complete picker parts.
/// The truthful test-mode status is intentionally absent.
public enum SeatLayerPickerPart: String, CaseIterable, Sendable, Hashable {
    case header
    case legend
    case floorSelector
    case floorStrip
    case sectionNavigator
    case dockBar
    case accessibilityFilters
    case map
    case mapControls
    case bestAvailable
    case seatConfirmation
    case confirmCard
    case generalAdmissionPrompt
    case tablePrompt
    case suiteRequest
    case cartList
    case cartSheet
    case venue3D
    case seatViewChrome
    case holdCountdown
    case holdLapse
    case actionError
    case checkoutBar
    case loading
    case error
    case empty
    case accessPanel
    case bookedOverlay
    case toast
}

#if canImport(SwiftUI) && canImport(UIKit)

/// Aesthetic adjustments that do not change inventory or component ownership.
public struct SeatLayerPickerPartStyle: Sendable, Equatable {
    public var background: String?
    public var border: String?
    public var borderWidth: Double
    public var cornerRadius: Double?
    public var opacity: Double
    public var horizontalPadding: Double
    public var verticalPadding: Double

    public init(
        background: String? = nil,
        border: String? = nil,
        borderWidth: Double = 0,
        cornerRadius: Double? = nil,
        opacity: Double = 1,
        horizontalPadding: Double = 0,
        verticalPadding: Double = 0
    ) {
        self.background = background
        self.border = border
        self.borderWidth = max(0, borderWidth)
        self.cornerRadius = cornerRadius.map { max(0, $0) }
        self.opacity = min(1, max(0, opacity))
        self.horizontalPadding = max(0, horizontalPadding)
        self.verticalPadding = max(0, verticalPadding)
    }
}

/// Named visual slots shared by the ready-made tree and custom builders.
public struct SeatLayerPickerStyles: Sendable, Equatable {
    public var parts: [SeatLayerPickerPart: SeatLayerPickerPartStyle]

    public init(parts: [SeatLayerPickerPart: SeatLayerPickerPartStyle] = [:]) {
        self.parts = parts
    }

    public subscript(part: SeatLayerPickerPart) -> SeatLayerPickerPartStyle? {
        get { parts[part] }
        set { parts[part] = newValue }
    }
}

/// Live, scoped input supplied to every whole-part replacement.
/// `defaultContent` is the same public component used by the ready-made picker.
@MainActor
public struct SeatLayerPickerPartContext {
    public let part: SeatLayerPickerPart
    public let snapshot: SeatLayerPickerSnapshot?
    public let controller: SeatLayerPickerController
    public let presentation: SeatLayerPickerPresentationModel
    public let themeMode: SeatLayerPickerThemeMode
    public let theme: SeatLayerPickerTheme
    public let strings: SeatLayerPickerStrings
    public let options: SeatLayerPickerOptions
    public let style: SeatLayerPickerPartStyle?
    public let defaultContent: AnyView
}

public typealias SeatLayerPickerPartBuilder = @MainActor (
    SeatLayerPickerPartContext
) throws -> AnyView

/// Optional replacements for the canonical 29 public picker parts.
///
/// A builder is called while its part stands on the screen. `loading`, `error`,
/// `empty`, `accessPanel`, `bookedOverlay`, `holdLapse` and `actionError` are
/// called only while they have something to show.
///
/// `confirmCard` and `cartSheet` belong to the phone layout, `seatConfirmation`
/// and `sectionNavigator` to the wide one. All others stand in both.
public struct SeatLayerPickerBuilders {
    public var header: SeatLayerPickerPartBuilder?
    public var legend: SeatLayerPickerPartBuilder?
    public var floorSelector: SeatLayerPickerPartBuilder?
    public var floorStrip: SeatLayerPickerPartBuilder?
    /// Wide layout only: the list of sections in the side panel.
    public var sectionNavigator: SeatLayerPickerPartBuilder?
    /// Drawn with `SeatLayerPickerChromeOptions.showDockBar`, which is off by default.
    public var dockBar: SeatLayerPickerPartBuilder?
    public var accessibilityFilters: SeatLayerPickerPartBuilder?
    public var map: SeatLayerPickerPartBuilder?
    public var mapControls: SeatLayerPickerPartBuilder?
    public var bestAvailable: SeatLayerPickerPartBuilder?
    /// Wide layout only: the card beside the seat.
    public var seatConfirmation: SeatLayerPickerPartBuilder?
    /// Phone layout only: the card at the foot of the map.
    public var confirmCard: SeatLayerPickerPartBuilder?
    public var generalAdmissionPrompt: SeatLayerPickerPartBuilder?
    /// The question how many guests come to a table. The ready-made seat card asks
    /// it itself; with a builder here, or a seat card of your own, this part does.
    public var tablePrompt: SeatLayerPickerPartBuilder?
    public var suiteRequest: SeatLayerPickerPartBuilder?
    public var cartList: SeatLayerPickerPartBuilder?
    /// Phone layout only. The wide layout has the side panel, whose parts have
    /// builders of their own.
    public var cartSheet: SeatLayerPickerPartBuilder?
    public var venue3D: SeatLayerPickerPartBuilder?
    public var seatViewChrome: SeatLayerPickerPartBuilder?
    /// Stands inside the ready-made header. A `header` of your own draws it itself.
    public var holdCountdown: SeatLayerPickerPartBuilder?
    /// In the wide layout there is no ready-made notice, so only yours is drawn.
    public var holdLapse: SeatLayerPickerPartBuilder?
    public var actionError: SeatLayerPickerPartBuilder?
    public var checkoutBar: SeatLayerPickerPartBuilder?
    public var loading: SeatLayerPickerPartBuilder?
    /// Stands for a page and for a venue that did not load. Your button calls
    /// `controller.retry()`.
    public var error: SeatLayerPickerPartBuilder?
    public var empty: SeatLayerPickerPartBuilder?
    /// `controller.accessPanelReason` says why it stands. Your button calls
    /// `controller.refreshAccess()` or `controller.retry()`.
    public var accessPanel: SeatLayerPickerPartBuilder?
    public var bookedOverlay: SeatLayerPickerPartBuilder?
    /// Called all the time: wrap the part or take it away. The words themselves are
    /// not handed over.
    public var toast: SeatLayerPickerPartBuilder?

    public init(
        header: SeatLayerPickerPartBuilder? = nil,
        legend: SeatLayerPickerPartBuilder? = nil,
        floorSelector: SeatLayerPickerPartBuilder? = nil,
        floorStrip: SeatLayerPickerPartBuilder? = nil,
        sectionNavigator: SeatLayerPickerPartBuilder? = nil,
        dockBar: SeatLayerPickerPartBuilder? = nil,
        accessibilityFilters: SeatLayerPickerPartBuilder? = nil,
        map: SeatLayerPickerPartBuilder? = nil,
        mapControls: SeatLayerPickerPartBuilder? = nil,
        bestAvailable: SeatLayerPickerPartBuilder? = nil,
        seatConfirmation: SeatLayerPickerPartBuilder? = nil,
        confirmCard: SeatLayerPickerPartBuilder? = nil,
        generalAdmissionPrompt: SeatLayerPickerPartBuilder? = nil,
        tablePrompt: SeatLayerPickerPartBuilder? = nil,
        suiteRequest: SeatLayerPickerPartBuilder? = nil,
        cartList: SeatLayerPickerPartBuilder? = nil,
        cartSheet: SeatLayerPickerPartBuilder? = nil,
        venue3D: SeatLayerPickerPartBuilder? = nil,
        seatViewChrome: SeatLayerPickerPartBuilder? = nil,
        holdCountdown: SeatLayerPickerPartBuilder? = nil,
        holdLapse: SeatLayerPickerPartBuilder? = nil,
        actionError: SeatLayerPickerPartBuilder? = nil,
        checkoutBar: SeatLayerPickerPartBuilder? = nil,
        loading: SeatLayerPickerPartBuilder? = nil,
        error: SeatLayerPickerPartBuilder? = nil,
        empty: SeatLayerPickerPartBuilder? = nil,
        accessPanel: SeatLayerPickerPartBuilder? = nil,
        bookedOverlay: SeatLayerPickerPartBuilder? = nil,
        toast: SeatLayerPickerPartBuilder? = nil
    ) {
        self.header = header
        self.legend = legend
        self.floorSelector = floorSelector
        self.floorStrip = floorStrip
        self.sectionNavigator = sectionNavigator
        self.dockBar = dockBar
        self.accessibilityFilters = accessibilityFilters
        self.map = map
        self.mapControls = mapControls
        self.bestAvailable = bestAvailable
        self.seatConfirmation = seatConfirmation
        self.confirmCard = confirmCard
        self.generalAdmissionPrompt = generalAdmissionPrompt
        self.tablePrompt = tablePrompt
        self.suiteRequest = suiteRequest
        self.cartList = cartList
        self.cartSheet = cartSheet
        self.venue3D = venue3D
        self.seatViewChrome = seatViewChrome
        self.holdCountdown = holdCountdown
        self.holdLapse = holdLapse
        self.actionError = actionError
        self.checkoutBar = checkoutBar
        self.loading = loading
        self.error = error
        self.empty = empty
        self.accessPanel = accessPanel
        self.bookedOverlay = bookedOverlay
        self.toast = toast
    }

    public subscript(part: SeatLayerPickerPart) -> SeatLayerPickerPartBuilder? {
        switch part {
        case .header: return header
        case .legend: return legend
        case .floorSelector: return floorSelector
        case .floorStrip: return floorStrip
        case .sectionNavigator: return sectionNavigator
        case .dockBar: return dockBar
        case .accessibilityFilters: return accessibilityFilters
        case .map: return map
        case .mapControls: return mapControls
        case .bestAvailable: return bestAvailable
        case .seatConfirmation: return seatConfirmation
        case .confirmCard: return confirmCard
        case .generalAdmissionPrompt: return generalAdmissionPrompt
        case .tablePrompt: return tablePrompt
        case .suiteRequest: return suiteRequest
        case .cartList: return cartList
        case .cartSheet: return cartSheet
        case .venue3D: return venue3D
        case .seatViewChrome: return seatViewChrome
        case .holdCountdown: return holdCountdown
        case .holdLapse: return holdLapse
        case .actionError: return actionError
        case .checkoutBar: return checkoutBar
        case .loading: return loading
        case .error: return error
        case .empty: return empty
        case .accessPanel: return accessPanel
        case .bookedOverlay: return bookedOverlay
        case .toast: return toast
        }
    }
}

private struct SeatLayerPickerBuildersKey: EnvironmentKey {
    static let defaultValue = SeatLayerPickerBuilders()
}

private struct SeatLayerPickerStylesKey: EnvironmentKey {
    static let defaultValue = SeatLayerPickerStyles()
}

extension EnvironmentValues {
    var seatLayerPickerBuilders: SeatLayerPickerBuilders {
        get { self[SeatLayerPickerBuildersKey.self] }
        set { self[SeatLayerPickerBuildersKey.self] = newValue }
    }

    var seatLayerPickerStyles: SeatLayerPickerStyles {
        get { self[SeatLayerPickerStylesKey.self] }
        set { self[SeatLayerPickerStylesKey.self] = newValue }
    }
}

struct SeatLayerPickerPartHost<DefaultContent: View>: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @EnvironmentObject private var presentation: SeatLayerPickerPresentationModel
    @Environment(\.seatLayerPickerStyle) private var pickerStyle
    @Environment(\.seatLayerPickerBuilders) private var builders
    @Environment(\.seatLayerPickerStyles) private var styles
    let part: SeatLayerPickerPart
    let defaultContent: () -> DefaultContent

    init(_ part: SeatLayerPickerPart, @ViewBuilder defaultContent: @escaping () -> DefaultContent) {
        self.part = part
        self.defaultContent = defaultContent
    }

    var body: some View {
        let child = AnyView(defaultContent())
        let rendered = render(defaultContent: child)
        rendered.modifier(SeatLayerPickerPartStyleModifier(
            style: styles[part],
            floats: Self.floating.contains(part)
        ))
    }

    /// The parts that float on the map and draw a shadow of their own.
    private static var floating: Set<SeatLayerPickerPart> {
        [.seatConfirmation, .confirmCard, .suiteRequest, .floorSelector, .floorStrip, .error]
    }

    private func render(defaultContent: AnyView) -> AnyView {
        guard let builder = builders[part] else { return defaultContent }
        do {
            return try builder(SeatLayerPickerPartContext(
                part: part,
                snapshot: controller.snapshot,
                controller: controller,
                presentation: presentation,
                themeMode: pickerStyle.mode,
                theme: pickerStyle.theme,
                strings: pickerStyle.strings,
                options: pickerStyle.options,
                style: styles[part],
                defaultContent: defaultContent
            ))
        } catch {
            // Host rendering code cannot take down required picker content.
            return defaultContent
        }
    }
}

private struct SeatLayerPickerPartStyleModifier: ViewModifier {
    let style: SeatLayerPickerPartStyle?
    let floats: Bool

    func body(content: Content) -> some View {
        let radius = style?.cornerRadius ?? 0
        // Without a corner of the host's own there is nothing to cut to, and
        // the cut would take the shadow off a part that floats.
        let room: CGFloat = floats && style?.cornerRadius == nil ? -80 : 0
        content
            .padding(.horizontal, style?.horizontalPadding ?? 0)
            .padding(.vertical, style?.verticalPadding ?? 0)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous).inset(by: room))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(border, lineWidth: style?.borderWidth ?? 0)
            }
            .opacity(style?.opacity ?? 1)
    }

    private var background: Color {
        style?.background.flatMap(UIColor.init(slHex:)).map(Color.init(uiColor:)) ?? .clear
    }

    private var border: Color {
        style?.border.flatMap(UIColor.init(slHex:)).map(Color.init(uiColor:)) ?? .clear
    }
}
#endif
