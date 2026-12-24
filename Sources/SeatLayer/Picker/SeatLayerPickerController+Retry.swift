import Foundation

/// The map that shows a controller's page and can put a new page in its place.
@MainActor
protocol SeatLayerPickerPageHost: AnyObject {
    /// Loads a new page where the open one stands, once.
    func replacePage()
}

public extension SeatLayerPickerController {
    /// Loads the map again, for the button of an error view, an access panel or
    /// a paused panel of your own. The ready-made views call it too.
    ///
    /// It works in the ready-made picker and in a layout of your own around
    /// `SeatLayerPickerMap` or `SeatLayerPickerMapView`. `phase` is `.loading` at
    /// once, and becomes `.ready` or `.failed` as on the first load. A press
    /// while the page is already loading does nothing, so two quick presses load
    /// it once.
    ///
    /// The new page starts in the theme the map has now, and asks again for the
    /// hold your checkout was handed or the one you started the picker on. Seats
    /// the buyer had chosen without a hold are not chosen on the new page.
    func retry() {
        switch phase {
        case .ready, .failed:
            break
        case .loading where accessPanelReason != nil:
            // Access can be refused before the page is ready.
            break
        case .idle, .loading, .destroyed:
            return
        }
        guard let pageHost else { return }
        // A page whose venue did not load may not have come to the hold either.
        if pageWasReady, chartLoadFailure == nil || snapshot?.hold.active == true {
            initialHoldSpent = true
        }
        leavePage()
        lastError = nil
        accessPanelReason = nil
        retries += 1
        pageHost.replacePage()
    }

    internal func open(on host: any SeatLayerPickerPageHost) {
        pageHost = host
        initialHoldSpent = false
    }

    /// The map is taken down. Another one may already stand in its place.
    internal func close(on host: any SeatLayerPickerPageHost) {
        if pageHost === host { pageHost = nil }
    }
}
