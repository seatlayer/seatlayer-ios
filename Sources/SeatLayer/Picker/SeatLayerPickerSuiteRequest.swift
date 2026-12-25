import Foundation

/// A whole suite that shows no price: the buyer asks the organizer for it.
///
/// The page writes every word of its card and its form in the buyer's
/// language, checks what was typed and sends it. The picker prints and asks.

/// The capability of a page that hands the picker a suite buyers ask for.
let seatLayerSuiteAskCapability = "suite-ask-v1"

/// The page's report that the buyer pressed such a suite.
let seatLayerSuiteAskEvent = "suite.ask"

/// The command that asks the organizer for it.
let seatLayerRequestSuiteCommand = "picker.requestSuite"

/// The suite the buyer has pressed, which the organizer sells on request.
///
/// It is in no cart and in no selection; the map keeps it lit until
/// `SeatLayerPickerController.dismissSuiteRequest()`. All words are ready to
/// print, and one the page did not send is empty.
public struct SeatLayerPickerSuiteRequest: Sendable, Equatable, Identifiable {
    /// What the page calls the suite.
    public let id: String
    /// "Suite 4".
    public let name: String
    /// How many guests it is for.
    public let guests: Int
    /// "12 guests".
    public let guestsText: String
    /// What it is, in the place of a ticket type: "Whole suite".
    public let kindText: String
    /// Where its seats are, "Rows A–B, seats 1–6", or nil on a plan without
    /// rows.
    public let placeText: String?
    /// What comes with it, "Private bar and parking", or nil when the organizer
    /// wrote nothing.
    public let includedText: String?
    /// In the place of a price: "Price on request".
    public let priceText: String
    /// The card's button: "Ask for this suite".
    public let askText: String
    /// Its category in the catalog, whose colour the card shows.
    public let categoryKey: String?
    /// The seat that was pressed: the 3D view and the view from here are its.
    public let seatId: String
    /// The page's ids of all its seats.
    public let seatIds: [String]
    /// The words of the form that asks for it.
    public let form: SeatLayerSuiteRequestForm

    /// The page's own arrives as `SeatLayerPickerController.suiteRequest`.
    public init(
        id: String,
        name: String,
        guests: Int = 0,
        guestsText: String = "",
        kindText: String = "",
        placeText: String? = nil,
        includedText: String? = nil,
        priceText: String = "",
        askText: String = "",
        categoryKey: String? = nil,
        seatId: String,
        seatIds: [String] = [],
        form: SeatLayerSuiteRequestForm
    ) {
        self.id = id
        self.name = name
        self.guests = guests
        self.guestsText = guestsText
        self.kindText = kindText
        self.placeText = placeText
        self.includedText = includedText
        self.priceText = priceText
        self.askText = askText
        self.categoryKey = categoryKey
        self.seatId = seatId
        self.seatIds = seatIds
        self.form = form
    }

    /// What a suite in the cart says of itself, for the parts both cards share.
    var suite: SeatLayerPickerSuite {
        SeatLayerPickerSuite(
            id: id,
            name: name,
            guests: guests,
            guestsText: guestsText,
            kindText: kindText,
            placeText: placeText,
            includedText: includedText,
            seatIds: seatIds
        )
    }

    /// The card's two lines: "Whole suite · 12 guests", then "Suite 4".
    ///
    /// - Parameter showsKind: whether the card says what it is, in the place of
    ///   a seat's category.
    func cardNames(showsKind: Bool = true) -> SeatLayerPickerSeatCardNames {
        SeatLayerPickerSeatCardNames(
            place: [showsKind ? kindText : "", guestsText]
                .filter { !$0.isEmpty }
                .joined(separator: seatLayerPickerFactSeparator),
            title: name
        )
    }
}

/// The words of the form that asks for a suite, and the longest answers.
public struct SeatLayerSuiteRequestForm: Sendable, Equatable {
    /// "Ask for Suite 4".
    public let title: String
    /// Under the title: the guests, and the level on a plan with more than one.
    public let about: String
    /// The name of each field.
    public let name: String
    public let email: String
    public let phone: String
    public let message: String
    /// The button that brings the card again.
    public let back: String
    /// The button that sends the form.
    public let send: String
    /// What stands in its place once the organizer has it.
    public let sent: String
    /// The button under `sent`.
    public let done: String
    /// How many characters each field takes.
    public let nameLimit: Int
    public let emailLimit: Int
    public let phoneLimit: Int
    public let messageLimit: Int

    public init(
        title: String,
        about: String = "",
        name: String = "",
        email: String = "",
        phone: String = "",
        message: String = "",
        back: String = "",
        send: String,
        sent: String = "",
        done: String = "",
        nameLimit: Int = 120,
        emailLimit: Int = 254,
        phoneLimit: Int = 40,
        messageLimit: Int = 1000
    ) {
        self.title = title
        self.about = about
        self.name = name
        self.email = email
        self.phone = phone
        self.message = message
        self.back = back
        self.send = send
        self.sent = sent
        self.done = done
        self.nameLimit = nameLimit
        self.emailLimit = emailLimit
        self.phoneLimit = phoneLimit
        self.messageLimit = messageLimit
    }
}

/// What became of a request that was sent.
public struct SeatLayerSuiteRequestAnswer: Sendable, Equatable {
    /// Whether the organizer has it.
    public let sent: Bool
    /// What is wrong with the name, or nil when nothing is.
    public let nameText: String?
    /// What is wrong with the email address, or nil when nothing is.
    public let emailText: String?
    /// Why the request as a whole was refused, or nil when it was not.
    public let messageText: String?

    public init(
        sent: Bool,
        nameText: String? = nil,
        emailText: String? = nil,
        messageText: String? = nil
    ) {
        self.sent = sent
        self.nameText = nameText
        self.emailText = emailText
        self.messageText = messageText
    }
}

// MARK: - Decoding

/// The payload of `suite.ask`, or nil without what a card and its form need.
func decodeSeatLayerPickerSuiteRequest(_ payload: JSONValue?) -> SeatLayerPickerSuiteRequest? {
    guard let item = payload?["suite"]?.objectValue,
          let id = seatLayerPickerPrintable(item["id"]),
          let name = seatLayerPickerPrintable(item["name"]),
          let seatId = seatLayerPickerPrintable(item["seatId"]),
          let form = decodeSeatLayerSuiteRequestForm(item["form"]) else { return nil }
    func words(_ key: String) -> String { seatLayerPickerPrintable(item[key]) ?? "" }
    let seatIds = (item["seatIds"]?.arrayValue ?? []).compactMap { seatLayerPickerPrintable($0) }
    return SeatLayerPickerSuiteRequest(
        id: id,
        name: name,
        guests: wholeNumber(item["guests"]) ?? 0,
        guestsText: words("guestsText"),
        kindText: words("kindText"),
        placeText: seatLayerPickerPrintable(item["placeText"]),
        includedText: seatLayerPickerPrintable(item["includedText"]),
        priceText: words("priceText"),
        askText: words("askText"),
        categoryKey: seatLayerPickerPrintable(item["categoryKey"]),
        seatId: seatId,
        seatIds: seatIds,
        form: form
    )
}

/// `suite.form`, or nil without its title and its button.
func decodeSeatLayerSuiteRequestForm(_ value: JSONValue?) -> SeatLayerSuiteRequestForm? {
    guard let item = value?.objectValue,
          let title = seatLayerPickerPrintable(item["title"]),
          let send = seatLayerPickerPrintable(item["send"]) else { return nil }
    let limits = item["limits"]
    func words(_ key: String) -> String { seatLayerPickerPrintable(item[key]) ?? "" }
    func limit(_ key: String, _ most: Int) -> Int {
        guard let said = wholeNumber(limits?[key]), said > 0 else { return most }
        return said
    }
    return SeatLayerSuiteRequestForm(
        title: title,
        about: words("about"),
        name: words("name"),
        email: words("email"),
        phone: words("phone"),
        message: words("message"),
        back: words("back"),
        send: send,
        sent: words("sent"),
        done: words("done"),
        nameLimit: limit("name", 120),
        emailLimit: limit("email", 254),
        phoneLimit: limit("phone", 40),
        messageLimit: limit("message", 1000)
    )
}

/// The answer to `picker.requestSuite`. One the picker cannot read was not
/// sent.
func decodeSeatLayerSuiteRequestAnswer(_ value: JSONValue?) -> SeatLayerSuiteRequestAnswer {
    let fields = value?["fields"]
    return SeatLayerSuiteRequestAnswer(
        sent: value?["sent"]?.boolValue ?? false,
        nameText: seatLayerPickerPrintable(fields?["name"]),
        emailText: seatLayerPickerPrintable(fields?["email"]),
        messageText: seatLayerPickerPrintable(value?["messageText"])
    )
}

private func wholeNumber(_ value: JSONValue?) -> Int? {
    guard let number = value?.doubleValue,
          let whole = Int(exactly: number),
          whole >= 0 else { return nil }
    return whole
}
