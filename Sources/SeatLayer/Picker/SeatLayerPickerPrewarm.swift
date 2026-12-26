import Foundation

/// How long an unused renderer host remains transferable by default.
public let seatLayerPickerPrewarmDefaultTTL: TimeInterval = 30

/// How long a picker prepared for an event is kept by default: long enough to
/// read the event screen. A memory warning lets it go at once.
public let seatLayerPickerPrewarmEventTTL: TimeInterval = 300

/// How long a prepared page can still be opened as it stands.
///
/// The page gives up when nobody answers it within ten seconds of its start.
/// An older one is loaded again by the view that takes it, from the cache and
/// in the web process that is already up. Six seconds and not ten, so that the
/// answer to a page taken at the last moment still arrives in time.
let seatLayerPickerPrewarmAnswerWindow: TimeInterval = 6

/// `waits` is a page that was told to wait: it has no such limit.
func seatLayerPickerPrewarmCanAnswer(
    loadedAt: TimeInterval?,
    now: TimeInterval,
    waits: Bool = false
) -> Bool {
    guard let loadedAt else { return false }
    return waits || now - loadedAt < seatLayerPickerPrewarmAnswerWindow
}

/// What a prepared page is told while no view has taken it.
///
/// It is told twice. The first time its scripts are still coming, and the event
/// can come beside them. The second time it has said hello, and from then on it
/// waits for a view until it is let go.
struct SeatLayerPickerPreparedPage: Sendable, Equatable {
    /// The capability of a page that takes `page.prepare`.
    static let capability = "page-prepare-v1"

    /// The event to ask for beforehand, or nil when only the page is prepared.
    private(set) var event: JSONValue?
    private(set) var waits = false

    enum Heard: Equatable {
        /// Nothing the page has to be told. The view that takes it hears it.
        case keep
        /// The view that takes the page has nothing to answer to it any more.
        case drop
    }

    init(event: JSONValue? = nil) {
        self.event = event
    }

    /// What to do with a message, and what to tell the page.
    mutating func hear(_ envelope: Envelope) -> (heard: Heard, answer: Envelope?) {
        if envelope.kind == .evt, envelope.type == "page.opening" {
            return (.drop, event == nil ? nil : prepare)
        }
        if envelope.kind == .hello, BundleInfo(envelope.payload).supports(capability: Self.capability) {
            waits = true
            return (.keep, prepare)
        }
        return (.keep, nil)
    }

    /// Name another event. Answers what to tell the page, if anything.
    mutating func name(_ other: JSONValue?) -> Envelope? {
        guard let other, other != event else { return nil }
        event = other
        return waits ? prepare : nil
    }

    private var prepare: Envelope {
        Envelope(kind: .cmd, type: "page.prepare", payload: event ?? .object([:]))
    }
}

/// Detached page ownership is deliberately short lived. The upper bound also
/// guarantees finite `Date` and `Task.sleep` arithmetic for untrusted host
/// configuration.
func normalizedSeatLayerPickerPrewarmTTL(_ ttl: TimeInterval) -> TimeInterval? {
    guard ttl.isFinite, ttl > 0 else { return nil }
    return min(ttl, 86_400)
}

public enum SeatLayerPickerPrewarmStatus: String, Sendable, Equatable, CaseIterable {
    case idle
    case loading
    case ready
}

/// Pure ownership ledger used by the UIKit pool. It deliberately stores only
/// the immutable page URL and lifecycle metadata—never event configuration,
/// buyer access, selection, or hold state.
struct SeatLayerPickerPrewarmLedger: Sendable, Equatable {
    struct Entry: Sendable, Equatable {
        let generation: Int
        let pageURL: URL
        let expiresAt: TimeInterval
    }

    enum StartDecision: Sendable, Equatable {
        case reuse(generation: Int)
        case replace(previousGeneration: Int?, entry: Entry)
    }

    private(set) var entry: Entry?
    private var nextGeneration = 1

    mutating func start(
        pageURL: URL,
        now: TimeInterval,
        ttl: TimeInterval
    ) -> StartDecision {
        let previous = expire(now: now)
        if let entry, entry.pageURL == pageURL {
            // The page is wanted for as long as the newest call says, and never
            // for less than an earlier one was promised.
            self.entry = Entry(
                generation: entry.generation,
                pageURL: pageURL,
                expiresAt: max(entry.expiresAt, now + ttl)
            )
            return .reuse(generation: entry.generation)
        }
        let replacement = Entry(
            generation: nextGeneration,
            pageURL: pageURL,
            expiresAt: now + ttl
        )
        nextGeneration += 1
        let previousGeneration = entry?.generation ?? previous
        entry = replacement
        return .replace(previousGeneration: previousGeneration, entry: replacement)
    }

    mutating func consume(pageURL: URL, now: TimeInterval) -> Int? {
        _ = expire(now: now)
        guard let entry, entry.pageURL == pageURL else { return nil }
        self.entry = nil
        return entry.generation
    }

    @discardableResult
    mutating func cancel() -> Int? {
        defer { entry = nil }
        return entry?.generation
    }

    @discardableResult
    mutating func expire(now: TimeInterval) -> Int? {
        guard let entry, now >= entry.expiresAt else { return nil }
        self.entry = nil
        return entry.generation
    }
}
