import Combine
import Foundation

// What the seat sees, at the top of its card.
//
// The question is "how is it from there", so the view comes first and takes the
// card's whole width: the venue's own photograph where it has one, else a
// picture the page draws.

/// Where the picture at the top of a seat's card comes from.
enum SeatLayerPickerSeatViewSource: Hashable, Sendable {
    /// The venue's own photograph.
    case photograph(reference: String)
    /// The picture the page draws.
    case still(seatId: String)

    var isPhotograph: Bool {
        if case .photograph = self { return true }
        return false
    }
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

    /// Whether the buyer looks from `seat` already, in 3D.
    func isSeated(at seat: SelectedSeat) -> Bool {
        guard let map = snapshot?.map else { return false }
        return map.isVenue3D && map.view3DTargetSeatId == seat.id
    }

    /// What the card of `seat` opens with: the venue's own photograph of the
    /// view, or else the picture the page draws. Nil for a card without a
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
        guard let snapshot, options.seatCard.showView, !isSeated(at: seat),
              cardOffersSeatView(options) else { return nil }
        let inVenue = snapshot.map.isVenue3D
        let whole = snapshot.suite(of: seat) != nil
        if supportsSeatViewThumbnails, !(whole && inVenue),
           let reference = seat.usableSeatViewThumb?.reference,
           loader.resolve(reference) != nil,
           !missed.contains(.photograph(reference: reference)) {
            return .photograph(reference: reference)
        }
        let still = SeatLayerPickerSeatViewSource.still(seatId: seat.id)
        guard !whole, cardOffersVenue3D(options),
              inVenue ? supportsSeatStill : supportsSeatStillOnMap,
              !missed.contains(still) else { return nil }
        return still
    }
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

/// The view from the seat on its card, edge to edge. The whole picture is one
/// button that goes there, and the way to look stands on it.
///
/// The card gives it its height before it has its picture, so nothing under the
/// buyer's thumb moves when that lands.
struct SeatLayerPickerSeatViewLead: View {
    @EnvironmentObject private var controller: SeatLayerPickerController
    @Environment(\.seatLayerBuyerAssetLoader) private var loader
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let source: SeatLayerPickerSeatViewSource
    @ObservedObject var picture: SeatLayerPickerSeatViewPicture
    let palette: SeatLayerPickerPalette
    let strings: SeatLayerPickerStrings
    /// How far the seat is from the stage, on the venue's own photograph.
    let sightlineMetres: Double?
    let look: SeatLayerPickerCardLook?
    let pillStyle: SeatLayerPickerPartStyle?
    /// Goes to the seat, or opens the photograph. Nil while the card is busy.
    let onPress: (() -> Void)?

    var body: some View {
        let image = picture.image(from: source)?.image
        Button { onPress?() } label: {
            // Over a view that takes the frame's own size: the picture's shape
            // must not become the frame's.
            palette.quietGround
                .overlay {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .transition(.opacity)
                    }
                }
                .clipped()
                // A clip does not stop presses on what it cuts off.
                .contentShape(Rectangle())
        }
        .buttonStyle(SeatLayerPickerCardPressStyle())
        .disabled(onPress == nil)
        .accessibilityLabel(strings.text(.viewFromThisSeat))
        .accessibilityAddTraits([.isButton, .isImage])
        .accessibilityIdentifier("seatlayer-confirmation-view")
        .overlay(alignment: .topLeading) {
            if let sightlineMetres {
                SeatLayerPickerSightlinePill(metres: sightlineMetres, strings: strings)
                    .padding(SeatLayerPickerSizeTokens.confirmViewInset)
                    // Clear of the way out in the other corner.
                    .padding(
                        .trailing,
                        SeatLayerPickerSizeTokens.confirmCloseSize
                            + SeatLayerPickerSizeTokens.confirmViewInset
                    )
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let look {
                SeatLayerPickerCardLookButton(
                    look: look,
                    onPicture: true,
                    palette: palette,
                    style: pillStyle
                )
                .padding(SeatLayerPickerSizeTokens.confirmViewInset)
            }
        }
        .task(id: source) {
            await picture.load(source, controller: controller, loader: loader)
        }
        .animation(
            seatLayerPickerAnimation(.crossfade, reduceMotion: reduceMotion),
            value: image != nil
        )
    }
}
#endif
