import CoreGraphics
import Foundation

/// Where the seat card sits over the map, and how the map moves out from
/// under it.
///
/// **One home, and the map moves instead.** The phone card is a fixed bottom
/// sheet: it rests a constant inset above the foot of the map on every tap, so
/// Cancel and `Add seat` are under the same pixels every time. Nothing about
/// the tapped seat is read when placing it.
///
/// The card used to move to the seat. On a tall phone that read badly — the
/// seat is a small ring in a small hole and the card is at the foot of the map,
/// so the two halves of one question could be hundreds of points apart and the
/// buyer had to hunt for the seat they had just tapped. Keeping the seat and
/// the card together is the MAP's job now: `picker.frameSeat` pans the seat
/// into the band the card leaves clear — x untouched, zoom untouched — and puts
/// it back when the card goes, unless the buyer has moved the map in between.

/// The gap between the fixed sheet and the nearest seat the runtime should
/// keep clear of it.
///
/// The web widget's `NARROW_CONFIRM_SEAT_GAP`: the band the buyer reads the map
/// in ends this far above the sheet's top edge, so a seat framed into it is
/// never pressed against the card asking about it.
public let seatLayerConfirmCardSeatGap = SeatLayerPickerSizeTokens.confirmCardSeatGap

/// Where the card rests: the daylight between its bottom edge and the foot of
/// the map.
public let seatLayerConfirmCardRestInset = SeatLayerPickerSizeTokens.confirmCardRestInset

/// The closest the card may come to the top of the map.
public let seatLayerConfirmCardTopInset = SeatLayerPickerSizeTokens.confirmCardTopInset

/// Where the seat rests once its card has gone: the middle of the band the
/// chrome leaves clear.
///
/// The web sheet undoes its own pans exactly. Over the bridge that sum is not
/// trustworthy: the map is a hosted web view that re-fits itself when it
/// changes size under a collapsing sheet, so a lift can be undone by a refit
/// this side never sees and asked for again — and undoing both then throws the
/// section off the screen. A fixed resting place is honest and predictable;
/// the gesture guard still leaves a buyer who moved the map where they put it.
public let seatLayerSheetRestoreFraction = 0.5

/// Where the card's top edge belongs over a `area`-sized map.
///
/// `topInset` and `bottomInset` are the bands the picker's own chrome stands
/// on. A card taller than the room between them keeps its resting place and
/// rises over the chrome at the top, which is idle while the card asks.
public func seatLayerConfirmCardTop(
    card: CGSize,
    area: CGSize,
    topInset: Double = 0,
    bottomInset: Double = 0,
    restInset: Double = seatLayerConfirmCardRestInset,
    headroom: Double = seatLayerConfirmCardTopInset
) -> Double {
    let top = Double(area.height) - bottomInset - restInset - Double(card.height)
    return top < topInset + headroom ? max(headroom, top) : top
}

/// The strip a card with a view leaves free above itself, under the map's top
/// chrome: two hit targets, where `picker.frameSeat` puts the seat it asks
/// about.
public let seatLayerConfirmCardSeatStrip = SeatLayerPickerSizeTokens.minimumHitTarget * 2

/// What a card with much to say leaves of the map above it.
let seatLayerPickerCardMapStrip = 72.0

/// The share of the screen a card may take where no map gives it a room.
public let seatLayerConfirmCardMaxHeightShare = 0.72

/// How tall a seat card may be over a map `mapHeight` tall.
///
/// The map less its top chrome and its dock, less the seat strip and the
/// card's rest inset, so the card never covers the seat it asks about.
/// Answers `nil` for a map not measured yet.
public func seatLayerConfirmCardRoom(
    mapHeight: Double,
    topInset: Double = 0,
    bottomInset: Double = 0
) -> Double? {
    seatLayerPickerCardRoom(
        height: mapHeight,
        topInset: topInset,
        bottomInset: bottomInset
    )?.withView
}

/// How tall a card may be: with its words alone, and with a view over them.
struct SeatLayerPickerCardRoom: Equatable, Sendable {
    let words: Double
    let withView: Double
}

/// How tall a card may be in an area `height` tall, over the chrome at its foot
/// and the daylight under a card that floats. Nil for an area not measured yet.
///
/// The chrome at the top is idle while a card asks, so words may stand over it.
/// A picture is no reason to hide the seat: with one the card stops under that
/// chrome and the strip for the seat.
func seatLayerPickerCardRoom(
    height: Double,
    topInset: Double = 0,
    bottomInset: Double = 0,
    restInset: Double = seatLayerConfirmCardRestInset
) -> SeatLayerPickerCardRoom? {
    guard height > 0 else { return nil }
    let over = height - max(0, bottomInset) - restInset
    return SeatLayerPickerCardRoom(
        words: max(0, over - seatLayerPickerCardMapStrip),
        withView: max(0, over - max(0, topInset) - seatLayerConfirmCardSeatStrip)
    )
}

/// How the seat card shares its height out between its parts.
struct SeatLayerPickerCardPlan: Equatable {
    /// How tall the view is; 0 for a card without one.
    let view: Double
    /// The most the words may take. They scroll where they want more.
    let words: Double
}

/// The height of a card's view and words, in `room` points.
///
/// The buttons always have their height (`foot`), and the words theirs as long
/// as there is room. The view (`view` tall, nil for none) gives way first, down
/// to `viewMinimum`; where the words would still have to scroll, the card goes
/// without it. Only then do the words scroll. Past `viewRoom` a card with a
/// view would cover what it asks about.
func seatLayerPickerCardPlan(
    room: Double,
    viewRoom: Double,
    foot: Double,
    words: Double,
    view: Double?,
    viewMinimum: Double
) -> SeatLayerPickerCardPlan {
    let over = min(room, viewRoom) - foot - words
    let shown = view.map { over < min($0, viewMinimum) ? 0 : min(over, $0) } ?? 0
    return SeatLayerPickerCardPlan(view: shown, words: max(0, room - foot - shown))
}

/// What the raised sheet covers, as a bottom viewport inset for the runtime.
///
/// The runtime frames every fit and every focus glide INSIDE the insets the
/// host reports, so this is what moves the map out from under the card on a
/// runtime too old to pan a seat itself: a sheet the runtime has not been told
/// about is a sheet the venue is framed underneath. Measured from the foot of
/// the map surface up to `seatGap` above the card's top edge, so the clear band
/// ends in daylight rather than against the card's own shadow.
///
/// Answers 0 when the sheet would leave no band at all: a host short enough
/// that the card fills it has nowhere to put the seat, and an inset taller than
/// the viewport would ask the runtime to frame into nothing.
public func seatLayerConfirmSheetBand(
    cardTop: Double,
    area: CGSize,
    topInset: Double = 0,
    seatGap: Double = seatLayerConfirmCardSeatGap
) -> Double {
    let band = Double(area.height) - cardTop + seatGap
    return Double(area.height) - topInset - band <= 0 ? 0 : max(0, band)
}

/// Where, within the band the runtime knows about, the seat has to rest so
/// that it sits at `at` of the band the SHEET leaves clear.
///
/// The runtime frames between `top` and `mapHeight − bottom` — the chrome the
/// layout reports as insets — and knows nothing of the sheet, which is
/// deliberately NOT reported (an inset re-frames and re-zooms the section). So
/// the sheet is folded into the fraction instead. Clamped to the band; 0 when
/// there is no band at all.
public func seatLayerSheetLiftFraction(
    mapHeight: Double,
    top: Double,
    bottom: Double,
    sheet: Double,
    at: Double = seatLayerSheetSeatFraction
) -> Double {
    let band = mapHeight - top - bottom
    let clear = mapHeight - top - sheet
    guard band > 0, clear > 0 else { return 0 }
    return min(1, max(0, (clear * at) / band))
}

/// The lift the layout makes for a seat card, and its undoing.
///
/// Driven from the layout every frame with what the card and the chrome
/// measure; it sends only when the question has changed. One lift per card: a
/// card replaced by another seat's card without a dismiss in between keeps the
/// first lift standing and the second ADDS to it, so the one restore at the end
/// puts the map back where the buyer had it rather than half way.
@MainActor
public final class SeatLayerPickerSeatLift {
    /// The runtime's pan; see `SeatLayerPickerController.frameSeat`.
    public typealias Frame = @MainActor (
        _ seatId: String,
        _ fraction: Double,
        _ gestures: Int?
    ) async -> SeatLayerSeatFrame?

    /// When the lift is asked again after it first lands.
    ///
    /// The runtime re-fits the section on its own when its surface changes
    /// size, and the web view finishes growing under a collapsing sheet a frame
    /// or two AFTER the layout has settled — so a lift that landed can be
    /// undone by a refit nobody on this side sees. Asking again, with the
    /// gesture count as the guard, costs one `dy: 0` reply when the seat is
    /// already in place and puts it back when it is not.
    public nonisolated static let defaultSettle: [Double] = [0.350, 0.800]

    private let frame: Frame
    private let settle: [Double]
    private let onChanged: (@MainActor () -> Void)?

    private var currentSeatId: String?
    private var fraction: Double = 0
    private var pan: Double = 0
    private var anchor: Double = 0
    private var gestures: Int?
    private var revision = -1
    private var generation: UInt64 = 0
    private var seenHeight: Double?
    private var isPending = false
    private var settleTask: Task<Void, Never>?
    /// Asks made because an answer was news, one at a time.
    private var newsTasks: [Task<Void, Never>] = []
    /// How much is still missing of the way to where the seat was asked to
    /// rest, as far as the answers have said.
    private var short: Double = 0
    /// Whether the question that stands has been answered before, and whether
    /// the last answer found the seat in place.
    private var answered = false
    private var arrived = false
    /// How often the question that stands was asked again because an answer
    /// was news.
    private var news = 0

    public init(
        settle: [Double] = SeatLayerPickerSeatLift.defaultSettle,
        onChanged: (@MainActor () -> Void)? = nil,
        frame: @escaping Frame
    ) {
        self.settle = settle
        self.onChanged = onChanged
        self.frame = frame
    }

    /// The seat the map is lifted for, or nil.
    public var seatId: String? { currentSeatId }

    /// The total pan standing, in screen points.
    public var dy: Double { pan }

    /// The pan made since the snapshot the chrome is reading, in screen points.
    ///
    /// `selection[].screenPoint` is computed when the runtime BUILDS a
    /// snapshot, and `picker.frameSeat` publishes none — it is camera only,
    /// with no revision — so a seat's reported point is where it sat before
    /// this lift. Anything drawn against that point adds this, or it lands a
    /// whole lift band away from the seat. A newer snapshot already contains
    /// the pans made before it, so this resets the moment one arrives rather
    /// than accumulating for the card's life.
    public var anchorDy: Double { anchor }

    /// Whether a lift is waiting for the map to hold still.
    public var pending: Bool { isPending }

    /// Keep the map lifted for `seatId`, or put it back for nil.
    ///
    /// `sheet` is the band the card covers, measured from the map's foot; zero
    /// until the card has been laid out, in which case nothing is sent yet.
    /// `revision` re-asks after every snapshot the runtime publishes, so a
    /// glide that lands with the card up is followed; the runtime answers
    /// `dy: 0` when the seat is already in place and declines outright once the
    /// buyer has moved the map.
    public func sync(
        seatId: String?,
        mapHeight: Double,
        top: Double,
        bottom: Double,
        sheet: Double,
        revision: Int
    ) {
        guard let seatId else {
            release()
            return
        }
        let band = mapHeight - top - bottom
        guard band > 0, sheet > 0 else { return }
        // The map is a hosted web view that resizes as the cart sheet collapses
        // under an opening card, and the runtime pans against ITS height at the
        // moment the command lands. A fraction folded against a height caught
        // mid-animation puts the seat under the card. So a lift is only sent
        // once two consecutive syncs agree on the height.
        guard seenHeight == mapHeight else {
            seenHeight = mapHeight
            isPending = true
            return
        }
        isPending = false
        let next = seatLayerSheetLiftFraction(
            mapHeight: mapHeight,
            top: top,
            bottom: bottom,
            sheet: sheet
        )
        if seatId == currentSeatId, next == fraction, revision == self.revision {
            return
        }
        // A newer snapshot recomputed every screen point against the camera
        // this lift has already moved, so the pans folded into it are no longer
        // the shell's to add.
        if revision != self.revision { anchor = 0 }
        if seatId != currentSeatId || next != fraction { short = 0 }
        answered = false
        arrived = false
        news = 0
        currentSeatId = seatId
        fraction = next
        self.revision = revision
        cancelSettle()
        generation += 1
        let generation = generation
        Task { @MainActor [weak self] in
            guard let self, generation == self.generation else { return }
            await self.lift(seatId: seatId, fraction: next, generation: generation)
        }
    }

    private func lift(seatId: String, fraction: Double, generation: UInt64) async {
        let answer = await frame(seatId, fraction, gestures)
        guard let answer, generation == self.generation else { return }
        // A refused lift (the buyer has moved the map) leaves the count where
        // it was, so the restore is refused for the same reason.
        if let gestures, answer.gestures != gestures { return }
        gestures = answer.gestures
        let again = answered
        let wasThere = arrived
        let moved = movedBy(answer.dy)
        if moved != 0 {
            pan += moved
            anchor += moved
            onChanged?()
        }
        guard !settle.isEmpty else { return }
        if settleTask == nil {
            settleTask = Task { @MainActor [weak self, settle] in
                for delay in settle {
                    try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
                    guard let self, !Task.isCancelled,
                          generation == self.generation,
                          self.currentSeatId == seatId else { return }
                    await self.lift(seatId: seatId, fraction: fraction, generation: generation)
                }
            }
        } else if again, answer.dy != 0, moved != 0 || wasThere, news < settle.count {
            // The seat moved since the last answer: ask once more, so a map
            // that let go of its edge, or one a refit put back, is followed.
            news += 1
            let delay = settle[0]
            newsTasks.append(Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
                guard let self, !Task.isCancelled,
                      generation == self.generation,
                      self.currentSeatId == seatId else { return }
                await self.lift(seatId: seatId, fraction: fraction, generation: generation)
            })
        }
    }

    /// How far the seat has moved, now that the runtime has asked its map for
    /// `dy`.
    ///
    /// `dy` is the way still left when the runtime was asked, and it answers
    /// so whether or not its map can go there. The first time the map is taken
    /// at its word. A map that is still short the next time stands at its
    /// edge, and the seat is where that answer says it is; one that had
    /// arrived was put back by a refit, and is brought back by this very pan.
    private func movedBy(_ dy: Double) -> Double {
        let moved: Double
        if !answered {
            // The same way short of the same place, on a newer snapshot.
            let stuck = dy != 0 && dy == short
            moved = stuck ? 0 : dy
            if !stuck { short = 0 }
        } else if arrived {
            moved = 0
        } else {
            moved = short - dy
            short = dy
        }
        answered = true
        arrived = dy == 0
        return moved
    }

    private func cancelSettle() {
        settleTask?.cancel()
        settleTask = nil
        for task in newsTasks { task.cancel() }
        newsTasks = []
    }

    /// Put the seat at its resting place, unless the buyer has moved the map,
    /// and forget the lift.
    public func release() {
        let seatId = currentSeatId
        let gestures = self.gestures
        let pan = self.pan
        forget()
        guard let seatId, let gestures, pan != 0 else { return }
        Task { @MainActor [frame] in
            _ = await frame(seatId, seatLayerSheetRestoreFraction, gestures)
        }
    }

    /// Forget the lift without touching the map — the picker is going away.
    public func forget() {
        generation += 1
        cancelSettle()
        short = 0
        answered = false
        arrived = false
        news = 0
        seenHeight = nil
        isPending = false
        currentSeatId = nil
        fraction = 0
        pan = 0
        anchor = 0
        gestures = nil
        revision = -1
    }
}
