import Combine
import Foundation

// What the seat sees, at the top of its card in 3D.
//
// Over the map the card carries the venue's photograph as a strip under the
// seat's name. In 3D the question is "how is it from there", so the view comes
// first and takes the card's whole width.

/// Where the picture at the top of a seat's card in 3D comes from.
enum SeatLayerPickerSeatViewSource: Hashable, Sendable {
    /// The venue's own photograph.
    case photograph(reference: String)
    /// The picture the open 3D view draws.
    case still(seatId: String)
}

@MainActor
extension SeatLayerPickerController {
    /// Whether a seat's card may show the way to the view from its seat.
    func cardOffersSeatView(_ options: SeatLayerPickerOptions) -> Bool {
        options.enableSeatView
            && supportsSeatView
            && snapshot?.capabilities.contains("seatView") == true
    }

    /// Whether a seat's card may show the way into the 3D venue.
    func cardOffersVenue3D(_ options: SeatLayerPickerOptions) -> Bool {
        options.enable3D
            && supportsVenue3D
            && snapshot?.capabilities.contains("venue3d") == true
    }

    /// What the card of `seat` opens with in 3D: the venue's own photograph of
    /// the view, or else the picture the scene draws. Nil for a card without a
    /// picture.
    ///
    /// The buyer who already looks from the seat has the view itself, and a
    /// whole suite is not one seat's view. A photograph `loader` can not ask
    /// for counts as none.
    func seatViewSource(
        for seat: SelectedSeat,
        options: SeatLayerPickerOptions,
        loader: SeatLayerBuyerAssetLoader,
        missed: Set<SeatLayerPickerSeatViewSource>
    ) -> SeatLayerPickerSeatViewSource? {
        guard let snapshot, snapshot.map.isVenue3D,
              snapshot.map.view3DTargetSeatId != seat.id,
              snapshot.suite(of: seat) == nil,
              cardOffersSeatView(options) else { return nil }
        if supportsSeatViewThumbnails,
           let reference = seat.usableSeatViewThumb?.reference,
           loader.resolve(reference) != nil,
           !missed.contains(.photograph(reference: reference)) {
            return .photograph(reference: reference)
        }
        let still = SeatLayerPickerSeatViewSource.still(seatId: seat.id)
        guard cardOffersVenue3D(options), supportsSeatStill, !missed.contains(still) else {
            return nil
        }
        return still
    }
}

/// The most of the screen's height the picture takes.
private let seatLayerPickerSeatViewShare = 0.22

/// The picture's height where the card needs the room for something else.
private let seatLayerPickerSeatViewShort = 84.0

/// Under this much room for the card, the picture takes only the short height.
private let seatLayerPickerSeatViewFullRoom = 300.0

/// The most height the picture on a card in 3D may take. It is 16:9 of the
/// card's width where that is less.
func seatLayerPickerSeatViewMaxHeight(
    screenHeight: Double,
    cardRoom: Double,
    ticketTypes: Int
) -> Double {
    ticketTypes > 1 || cardRoom < seatLayerPickerSeatViewFullRoom
        ? seatLayerPickerSeatViewShort
        : screenHeight * seatLayerPickerSeatViewShare
}

/// The pictures one question about a seat has fetched, and those that did not
/// come.
///
/// It outlives the card's view: the card leaves for the panorama and is made
/// again when the buyer turns the phone, and then finds its picture here.
@MainActor
final class SeatLayerPickerSeatViewPicture: ObservableObject {
    /// The sources that had no picture to give.
    @Published private(set) var missed: Set<SeatLayerPickerSeatViewSource> = []
    @Published private var drawn: (source: SeatLayerPickerSeatViewSource, image: SeatLayerPickerDecodedImage)?

    nonisolated init() {}

    /// The picture from `source`, once it is there.
    func image(from source: SeatLayerPickerSeatViewSource) -> SeatLayerPickerDecodedImage? {
        drawn?.source == source ? drawn?.image : nil
    }

    func miss(_ source: SeatLayerPickerSeatViewSource) {
        missed.insert(source)
    }

    /// Fetches the picture from `source`, or has the page draw it, unless it is
    /// here already. An answer that comes after the card has gone is dropped.
    func load(
        _ source: SeatLayerPickerSeatViewSource,
        controller: SeatLayerPickerController,
        loader: SeatLayerBuyerAssetLoader
    ) async {
        guard image(from: source) == nil else { return }
        let bytes: Data?
        switch source {
        case .photograph(let reference): bytes = await loader.load(reference)
        case .still(let seatId): bytes = await controller.seatStill(seatId)
        }
        guard !Task.isCancelled else { return }
        if let image = bytes.flatMap(SeatLayerPickerDecodedImage.init) {
            drawn = (source, image)
        } else {
            // Evicted, so the next card for this seat tries again.
            if case .photograph(let reference) = source { loader.evict(reference) }
            miss(source)
        }
    }
}

#if canImport(UIKit)
import UIKit

/// A picture's bytes, decoded once: a card is drawn again on every frame it is
/// dragged.
struct SeatLayerPickerDecodedImage {
    let bytes: Data
    let image: UIImage

    init?(_ bytes: Data) {
        guard let image = UIImage(data: bytes) else { return nil }
        self.bytes = bytes
        self.image = image
    }
}
#else
/// A picture's bytes, where there is no screen to draw them on.
struct SeatLayerPickerDecodedImage {
    let bytes: Data

    init?(_ bytes: Data) { self.bytes = bytes }
}
#endif

#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI

/// The view from the seat on its card in 3D, edge to edge above the seat's
/// name. The whole picture is one button that goes there.
///
/// The frame has its height from the start, so nothing under the buyer's thumb
/// moves when the picture lands. A picture that does not come takes the frame
/// away again.
struct SeatLayerPickerSeatViewLead: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerBuyerAssetLoader) private var loader
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let source: SeatLayerPickerSeatViewSource
    @ObservedObject var picture: SeatLayerPickerSeatViewPicture
    /// See `seatLayerPickerSeatViewMaxHeight`.
    let maxHeight: Double
    let palette: SeatLayerPickerPalette
    let strings: SeatLayerPickerStrings
    /// Goes to the seat, or opens the photograph. Nil while the card is busy.
    let onPress: (() -> Void)?

    private let ratio: CGFloat = 16 / 9

    var body: some View {
        let image = picture.image(from: source)?.image
        Button { onPress?() } label: {
            // The width that gives `maxHeight` limits the height; the frame
            // around it is as wide as the card all the same.
            Color.clear
                .aspectRatio(ratio, contentMode: .fit)
                .frame(maxWidth: CGFloat(maxHeight) * ratio)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .overlay {
                    ZStack {
                        SeatLayerPickerPhotoGround(palette: palette)
                        if let image {
                            // Over a view that takes the frame's own size: the
                            // picture's shape must not become the frame's.
                            Color.clear
                                .overlay {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                }
                                .transition(.opacity)
                        }
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    // The whole picture is the button; this says what it does.
                    SeatLayerPickerPhotoPillFace(symbol: "eye", label: strings.text(.viewFromHere))
                        .padding(8)
                }
                .clipped()
                // A clip does not stop presses on what it cuts off.
                .contentShape(Rectangle())
        }
        .buttonStyle(SeatLayerPickerSeatViewLeadStyle())
        .disabled(onPress == nil)
        .accessibilityLabel(strings.text(.viewFromThisSeat))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("seatlayer-confirmation-view")
        .task(id: source) {
            await picture.load(source, controller: controller, loader: loader)
        }
        .animation(
            reduceMotion ? nil : seatLayerPickerAnimation(.crossfade, reduceMotion: false),
            value: image != nil
        )
    }
}

/// A press dims the picture a little. While the card is busy the picture stays
/// as it is: the plain style would grey it out.
private struct SeatLayerPickerSeatViewLeadStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.85 : 1)
    }
}
#endif
