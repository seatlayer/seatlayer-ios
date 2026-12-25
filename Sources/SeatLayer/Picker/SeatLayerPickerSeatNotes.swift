import Foundation

/// SEAT NOTES — the one list of what a seat's own attributes say.
///
/// A seat can carry twelve accommodations, a wheelchair provision, three
/// selling marks and the organizer's own sentence, and every surface that
/// mentioned any of them used to decide for itself which ones matter: the tap
/// card showed one limited-view line in which restricted beat obstructed, so a
/// seat marked both told the buyer only half; the cart showed two markers;
/// premium reached some surfaces and not others.
///
/// So the answer lives here — `seatLayerSeatNoteRows` decides which rows a seat
/// earns and in what order — and the surfaces only draw it. Two rules are
/// worth naming:
///
/// * **Restricted and obstructed are separate rows.** Collapsing them into one
///   line with restricted winning means a seat behind both a rail and a pillar
///   is told about the rail and never about the pillar.
/// * **A wheelchair seat with a provision gets the provision row instead.**
///   "Empty wheelchair space" already says everything "wheelchair" would, and
///   more precisely; listing both is one seat explained twice.

/// How a note row reads: its meaning is here, its colour is the surface's.
public enum SeatLayerSeatNoteTone: String, Sendable, Equatable, CaseIterable {
    /// An accommodation or a wheelchair provision — a neutral, factual row.
    case access
    /// A view restriction. Surfaces give this the amber caution treatment.
    case warn
    /// A premium seat — the gold tag.
    case premium
    /// The organizer's own sentence, with no attribute of its own.
    case note
    /// Where the seat is: at an aisle, in which kind of booth, by which way in.
    case place
}

/// One row of a seat's notes.
public struct SeatLayerSeatNote: Sendable, Equatable {
    /// Stable identity for the row, for keying and for tests.
    public let key: String
    /// Which glyph this row wears.
    public let iconKey: String
    /// The row's title, already in the buyer's language.
    public let title: String
    /// The tone the surface paints it in.
    public let tone: SeatLayerSeatNoteTone
    /// The organizer's free text, attached to the row it belongs to.
    public let note: String?

    public init(
        key: String,
        iconKey: String,
        title: String,
        tone: SeatLayerSeatNoteTone,
        note: String? = nil
    ) {
        self.key = key
        self.iconKey = iconKey
        self.title = title
        self.tone = tone
        self.note = note
    }
}

private let seatLayerWheelchairNeedKey = "wheelchair"

/// Every row a seat's attributes earn, in reading order.
///
/// The order is fixed and is not discovery order: what kind of booth it is,
/// then what the seat provides (accommodations, then the physical wheelchair
/// fact) and that it is at an aisle, then what a buyer should know before
/// paying (restricted, obstructed, premium), then the organizer's own words,
/// and the way in last. Two seats with the same attributes always produce the
/// same list.
public func seatLayerSeatNoteRows(
    strings: SeatLayerPickerStrings,
    accessibility: [String]? = nil,
    wheelchairSpaceType: String? = nil,
    commercial: SeatCommercialAttributes? = nil,
    aisle: Bool = false,
    boothType: String? = nil,
    entrance: String? = nil
) -> [SeatLayerSeatNote] {
    var rows: [SeatLayerSeatNote] = []
    let provision = wheelchairSpaceType

    if let boothType, let key = seatLayerBoothTypeKeys[boothType] {
        rows.append(SeatLayerSeatNote(
            key: "booth:\(boothType)",
            iconKey: "booth",
            title: strings.text(key),
            tone: .place
        ))
    }

    for type in accessibility ?? [] {
        if type == seatLayerWheelchairNeedKey, provision != nil { continue }
        rows.append(SeatLayerSeatNote(
            key: "access:\(type)",
            iconKey: type,
            title: strings.accessNeed(type),
            tone: .access
        ))
    }
    if provision == "no-seat" {
        rows.append(SeatLayerSeatNote(
            key: "wheelchair:no-seat",
            iconKey: seatLayerWheelchairNeedKey,
            title: strings.text(.emptyWheelchairSpace),
            tone: .access
        ))
    } else if provision == "seat-present" {
        rows.append(SeatLayerSeatNote(
            key: "wheelchair:seat-present",
            iconKey: seatLayerWheelchairNeedKey,
            title: strings.text(.accessiblePhysicalSeat),
            tone: .access
        ))
    }
    if aisle {
        rows.append(SeatLayerSeatNote(
            key: "place:aisle",
            iconKey: "aisle",
            title: strings.text(.aisleSeat),
            tone: .place
        ))
    }
    if commercial?.restrictedView == true {
        rows.append(SeatLayerSeatNote(
            key: "mark:restrictedView",
            iconKey: "restrictedView",
            title: strings.text(.restrictedView),
            tone: .warn
        ))
    }
    if commercial?.obstructedView == true {
        rows.append(SeatLayerSeatNote(
            key: "mark:obstructedView",
            iconKey: "obstructedView",
            title: strings.text(.obstructedView),
            tone: .warn
        ))
    }
    if commercial?.premium == true {
        rows.append(SeatLayerSeatNote(
            key: "mark:premium",
            iconKey: "premium",
            title: strings.text(.premiumSeat),
            tone: .premium
        ))
    }

    seatLayerAddOrganizerNote(commercial?.note, to: &rows, strings: strings)

    let door = entrance?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !door.isEmpty {
        rows.append(SeatLayerSeatNote(
            key: "place:entrance",
            iconKey: "entrance",
            title: strings.text(.entrance),
            tone: .place,
            note: door
        ))
    }
    return rows
}

/// The words for each kind of booth. A kind this build has no name for is left
/// out.
private let seatLayerBoothTypeKeys: [String: SeatLayerPickerStringKey] = [
    "inline": .boothTypeInline,
    "corner": .boothTypeCorner,
    "peninsula": .boothTypePeninsula,
    "island": .boothTypeIsland,
]

/// The sentence belongs to the FIRST selling mark on the seat: an organizer
/// writing "pillar at the aisle end" is explaining the restriction, not adding
/// a second unrelated fact. With no mark to explain, it is its own row.
private func seatLayerAddOrganizerNote(
    _ said: String?,
    to rows: inout [SeatLayerSeatNote],
    strings: SeatLayerPickerStrings
) {
    let note = said?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard !note.isEmpty else { return }
    guard let owner = rows.firstIndex(where: { $0.tone == .warn || $0.tone == .premium }) else {
        rows.append(SeatLayerSeatNote(
            key: "note",
            iconKey: "note",
            title: strings.text(.organizerNote),
            tone: .note,
            note: note
        ))
        return
    }
    let explained = rows[owner]
    rows[owner] = SeatLayerSeatNote(
        key: explained.key,
        iconKey: explained.iconKey,
        title: explained.title,
        tone: explained.tone,
        note: note
    )
}

/// The rows a selected seat earns, read from the runtime's own fields.
/// `showEntrance` leaves the way in out of them.
public func seatLayerSeatNotes(
    for seat: SelectedSeat,
    strings: SeatLayerPickerStrings,
    showEntrance: Bool = true
) -> [SeatLayerSeatNote] {
    seatLayerSeatNoteRows(
        strings: strings,
        accessibility: seat.accessibility,
        wheelchairSpaceType: seat.wheelchairSpaceType,
        commercial: seat.commercial,
        aisle: seat.aisle == true,
        boothType: seat.boothType,
        entrance: showEntrance ? seat.entrance : nil
    )
}

/// What the card of a seat that its holder sells on says first, with `count`
/// seats on that card. Nil for any other seat.
func seatLayerResaleNote(
    for seat: SelectedSeat,
    count: Int,
    strings: SeatLayerPickerStrings
) -> SeatLayerSeatNote? {
    guard seat.resale != nil else { return nil }
    return SeatLayerSeatNote(
        key: "resale",
        iconKey: "resale",
        title: strings.text(.resale),
        tone: .access,
        note: count > 1
            ? strings.text(SeatLayerPickerPluralKeys.soldTogether, count: count)
            : strings.text(.resaleHolder)
    )
}

/// The rows of a seat in the cart. One that is sold on its own says no more there
/// than that it is on resale.
func seatLayerCartNotes(
    for seat: SelectedSeat,
    strings: SeatLayerPickerStrings
) -> [SeatLayerSeatNote] {
    let together = seat.soldTogetherCount
    let resale = seatLayerResaleNote(for: seat, count: together, strings: strings).map { note in
        SeatLayerSeatNote(
            key: note.key,
            iconKey: note.iconKey,
            title: note.title,
            tone: note.tone,
            note: together > 1 ? note.note : nil
        )
    }
    return [resale].compactMap { $0 } + seatLayerSeatNotes(for: seat, strings: strings)
}

// MARK: - What a tone paints

/// The roles a note's colours are mixed from.
///
/// A separate, platform-free spelling of the picker palette so the tone table
/// below — and the contrast gate over it — needs neither SwiftUI nor a
/// simulator. The live chrome fills this in from the resolved palette, which a
/// host's branding may have changed; the tests fill it in from the generated
/// light and dark token sets.
public struct SeatLayerSeatNoteInkPalette: Sendable, Equatable {
    public let surface: SeatLayerPickerInkColor
    public let text: SeatLayerPickerInkColor
    public let mutedText: SeatLayerPickerInkColor
    public let warning: SeatLayerPickerInkColor
    public let warnText: SeatLayerPickerInkColor
    public let premium: SeatLayerPickerInkColor
    public let premiumText: SeatLayerPickerInkColor

    public init(
        surface: SeatLayerPickerInkColor,
        text: SeatLayerPickerInkColor,
        mutedText: SeatLayerPickerInkColor,
        warning: SeatLayerPickerInkColor,
        warnText: SeatLayerPickerInkColor,
        premium: SeatLayerPickerInkColor,
        premiumText: SeatLayerPickerInkColor
    ) {
        self.surface = surface
        self.text = text
        self.mutedText = mutedText
        self.warning = warning
        self.warnText = warnText
        self.premium = premium
        self.premiumText = premiumText
    }

    /// The picker's own colours, as the generated token document names them.
    public static func tokens(dark: Bool) -> SeatLayerSeatNoteInkPalette {
        func hex(_ light: String, _ darkValue: String) -> SeatLayerPickerInkColor {
            SeatLayerPickerInkColor(hex: dark ? darkValue : light)
                ?? SeatLayerPickerInkColor(red: 0, green: 0, blue: 0)
        }
        return SeatLayerSeatNoteInkPalette(
            surface: hex(
                SeatLayerPickerLightColorTokens.surface,
                SeatLayerPickerDarkColorTokens.surface
            ),
            text: hex(
                SeatLayerPickerLightColorTokens.text,
                SeatLayerPickerDarkColorTokens.text
            ),
            mutedText: hex(
                SeatLayerPickerLightColorTokens.mutedText,
                SeatLayerPickerDarkColorTokens.mutedText
            ),
            warning: hex(
                SeatLayerPickerLightColorTokens.warning,
                SeatLayerPickerDarkColorTokens.warning
            ),
            warnText: hex(
                SeatLayerPickerLightColorTokens.warnText,
                SeatLayerPickerDarkColorTokens.warnText
            ),
            premium: hex(
                SeatLayerPickerLightColorTokens.premium,
                SeatLayerPickerDarkColorTokens.premium
            ),
            premiumText: hex(
                SeatLayerPickerLightColorTokens.premiumText,
                SeatLayerPickerDarkColorTokens.premiumText
            )
        )
    }
}

/// A note's four resolved colours.
public struct SeatLayerSeatNoteInk: Sendable, Equatable {
    /// What the note stands on: a quiet box, or for a line that says where the
    /// seat is the card itself.
    public let ground: SeatLayerPickerInkColor
    /// The title's ink.
    public let ink: SeatLayerPickerInkColor
    /// The organizer's second line, one step quieter than `ink`, and measured
    /// against `ground`.
    public let bodyInk: SeatLayerPickerInkColor
    /// The glyph's ink.
    public let iconInk: SeatLayerPickerInkColor
}

/// What `tone` paints on `palette`.
///
/// Pure, so a test can measure the contrast of every pair against the ground it
/// ACTUALLY paints on, in both themes. Only the glyph of a warning and of a
/// premium seat has a colour of its own: the box is the same quiet one for all.
public func seatLayerSeatNoteInk(
    _ palette: SeatLayerSeatNoteInkPalette,
    _ tone: SeatLayerSeatNoteTone
) -> SeatLayerSeatNoteInk {
    let ground = tone == .place
        ? palette.surface
        : SeatLayerPickerInk.quietGround(text: palette.text, surface: palette.surface)
    let iconInk: SeatLayerPickerInkColor
    switch tone {
    case .warn: iconInk = palette.warnText
    case .premium: iconInk = palette.premiumText
    case .access, .note, .place: iconInk = palette.mutedText
    }
    return SeatLayerSeatNoteInk(
        ground: ground,
        ink: palette.text,
        bodyInk: SeatLayerPickerInk.readable(palette.mutedText, on: [ground], toward: palette.text),
        iconInk: iconInk
    )
}
