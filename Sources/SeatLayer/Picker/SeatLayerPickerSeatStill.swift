import Foundation

// The view from a seat as a still picture, drawn by the page.
//
// A card asks about one seat while the buyer looks at the map, or at the whole
// hall in 3D. The page can draw what that seat sees without moving its camera,
// so the buyer sees it before going there.

/// The capability of a page that draws the view from a seat as a picture.
let seatLayerSeatStillCapability = "seat-still-3d-v1"

/// The capability of a page that draws it while the map is up too.
let seatLayerSeatStillOnMapCapability = "seat-still-map-v1"

/// The bridge command that asks for that picture.
let seatLayerSeatStillCommand = "picker.seatStill"

@MainActor
extension SeatLayerPickerController {
    /// Whether the open page can draw the view from a seat (`seat-still-3d-v1`).
    /// With a page that can not, `seatStill(_:width:)` answers nil.
    public var supportsSeatStill: Bool {
        supports(capability: seatLayerSeatStillCapability, command: seatLayerSeatStillCommand)
    }

    /// Whether the page also draws that picture while the buyer looks at the
    /// map (`seat-still-map-v1`).
    ///
    /// The page says it for the open event and this phone: a hall that is too
    /// large to build only for a picture has none.
    public var supportsSeatStillOnMap: Bool {
        supportsSeatStill
            && supports(capability: seatLayerSeatStillOnMapCapability)
            && snapshot?.capabilities.contains("seatStillOnMap") == true
    }

    /// The view from the seat `seatId` as a 16:9 JPEG.
    ///
    /// For a card of your own over the 3D venue, and over the map where
    /// `supportsSeatStillOnMap` says so. Nil where the event shows no views from
    /// its seats, and where nothing can be drawn. It can take up to three
    /// seconds: the first picture over the map waits for the venue to be built,
    /// and in 3D for the camera to fly back from another seat. The camera does
    /// not move, and neither the selection nor the hold changes.
    ///
    /// - Parameter width: how wide the picture may be, 160 to 960 pixels; 720
    ///   without it.
    public func seatStill(_ seatId: String, width: Int? = nil) async -> Data? {
        guard supportsSeatStill, let transport else { return nil }
        // Straight to the page, not through the queue of picker actions: no
        // press has to wait for a picture. A failure is not kept as the
        // picker's last error either: a card without its picture is still a
        // card.
        let answer = try? await transport.command(
            seatLayerSeatStillCommand,
            payload: .object(compacting: [
                "seatId": .string(seatId),
                "width": width.map(JSONValue.int),
            ])
        )
        return seatLayerImageBytes(dataURL: answer?["image"]?.stringValue)
    }
}

/// The bytes of a `data:image/…;base64,…` URL, or nil for anything else.
func seatLayerImageBytes(dataURL: String?) -> Data? {
    guard let dataURL, dataURL.hasPrefix("data:image/"),
          let comma = dataURL.firstIndex(of: ","),
          dataURL[..<comma].hasSuffix(";base64"),
          let bytes = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])),
          !bytes.isEmpty else { return nil }
    return bytes
}
