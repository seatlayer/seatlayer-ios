import Foundation

// The view from a seat as a still picture, drawn by the open 3D venue.
//
// A card over the 3D venue asks about one seat while the buyer looks at the
// whole hall. The page can draw what that seat sees without moving its camera,
// so the buyer sees it before going there.

/// The capability of a page that draws the view from a seat as a picture.
let seatLayerSeatStillCapability = "seat-still-3d-v1"

/// The bridge command that asks for that picture.
let seatLayerSeatStillCommand = "picker.seatStill"

@MainActor
extension SeatLayerPickerController {
    /// Whether the open page can draw the view from a seat (`seat-still-3d-v1`).
    /// With a page that can not, `seatStill(_:width:)` answers nil.
    public var supportsSeatStill: Bool {
        supports(capability: seatLayerSeatStillCapability, command: seatLayerSeatStillCommand)
    }

    /// The view from the seat `seatId` as a 16:9 JPEG.
    ///
    /// For a card of your own over the 3D venue. Nil on the map, where the event
    /// shows no views from its seats, and where nothing can be drawn. It can take
    /// up to three seconds, while the camera flies back from another seat. The
    /// camera does not move, and neither the selection nor the hold changes.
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
