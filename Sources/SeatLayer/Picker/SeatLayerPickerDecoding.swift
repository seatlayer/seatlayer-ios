import Foundation

/// Tolerant on additive fields and malformed optional entries. The four v1
/// identity fields are the only reason a snapshot is rejected as a whole.
func decodeSeatLayerPickerSnapshot(_ value: JSONValue?) -> SeatLayerPickerSnapshot? {
    guard let raw = value,
          let root = raw.objectValue,
          root["schema"]?.stringValue == seatLayerPickerSnapshotSchema,
          let sessionId = nonEmpty(root["sessionId"]?.stringValue),
          let revision = exactInteger(root["revision"]),
          let event = decodePickerEvent(root["event"]) else {
        return nil
    }

    let catalog = root["catalog"]?.objectValue
    let selectionNode = root["selection"]?.objectValue
    let cart = root["cart"]?.objectValue
    let hold = root["hold"]?.objectValue
    let access = root["access"]?.objectValue
    let categories = decodeList(catalog?["categories"], using: decodeCategory)
    let selected = decodeCodableList(selectionNode?["seats"], as: SelectedSeat.self)
    let reportedLines = seatLayerPickerLinesNamingSuites(
        decodeList(cart?["items"] ?? cart?["lines"]) {
            decodeCartLine($0, categories: categories)
        },
        selection: selected
    )
    let suites = decodeSeatLayerPickerSuites(root["suites"])
    // A runtime with a live hold reports the HOLD's lines as the cart and
    // drops a seat the buyer has selected since: back from checkout, every new
    // seat is drawn selected on the map and missing from the cart. The seat is
    // a fact the snapshot still carries, so the cart is completed from it here.
    // The runtime's own continue already replaces the hold with the whole
    // selection, so nothing is invented — only counted.
    let missingLines = cartLinesFor(
        seatsMissingFrom: reportedLines,
        selection: selected,
        currency: cart?["currency"]?.stringValue ?? event.currency
    )
    let cartLines = reportedLines + missingLines
    let partsTotal = cartLines.reduce(0) { $0 + $1.total }
    // A suite costs what the page says it does, not what its lines add up to.
    let lineTotal = suites.isEmpty
        ? partsTotal
        : seatLayerPickerCartTotals(cartLines, suites: suites, pageTotal: partsTotal).total

    return SeatLayerPickerSnapshot(
        schema: seatLayerPickerSnapshotSchema,
        sessionId: sessionId,
        revision: revision,
        event: event,
        branding: decodeBranding(root["branding"]),
        categories: categories,
        zones: decodeList(catalog?["zones"], using: decodeZone),
        sections: decodeList(catalog?["sections"], using: decodeSection),
        generalAdmissionAreas: decodeCodableList(catalog?["gaAreas"], as: GAArea.self),
        bestAvailableZones: decodeList(
            catalog?["bestAvailableZones"],
            using: decodeZone
        ),
        map: decodeMap(root["map"]),
        selection: selected,
        together: SeatLayerSeatsTogether(selectionNode?["together"]),
        selectionValidity: try? selectionNode?["validity"]?.decode(SelectionValidity.self),
        maxSelection: exactInteger(selectionNode?["maxSelection"]) ?? 10,
        // The runtime's own count, its words for it and its total describe the
        // lines it reported; once a line is completed here they are recounted
        // from the lines.
        ticketCount: missingLines.isEmpty
            ? exactInteger(cart?["quantity"]) ?? selected.count
            : cartLines.reduce(0) { $0 + max(0, $1.quantity) },
        cartLines: cartLines,
        cartCountText: missingLines.isEmpty
            ? seatLayerPickerPrintable(cart?["countText"])
            : nil,
        cartTotal: missingLines.isEmpty
            ? finiteDouble(cart?["total"]) ?? lineTotal
            : lineTotal,
        currency: cart?["currency"]?.stringValue ?? event.currency,
        hold: SeatLayerPickerHold(
            active: hold?["active"]?.boolValue ?? false,
            expiresAt: finiteDouble(hold?["expiresAt"]),
            owner: hold?["ownership"]?.stringValue
        ),
        accessConfigured: access?["configured"]?.boolValue ?? false,
        accessStatus: access?["status"]?.stringValue ?? "public",
        accessReason: access?["reason"]?.stringValue,
        line: decodeSeatLayerPickerLine(root["line"]),
        suites: suites,
        offer: decodeSeatLayerTicketOffer(root["offer"]),
        capabilities: enabledCapabilities(root["features"]),
        raw: raw
    )
}

func decodeSeatLayerPickerCheckoutHandoff(
    _ value: JSONValue?,
    categories: [SeatLayerPickerCategory] = []
) -> SeatLayerPickerCheckoutHandoff? {
    guard let item = value?.objectValue,
          let holdId = nonEmpty(item["holdId"]?.stringValue),
          let expiresAt = finiteDouble(item["expiresAt"]) else {
        return nil
    }
    let lines = decodeList(item["lineItems"]) {
        decodeCartLine($0, categories: categories)
    }
    return SeatLayerPickerCheckoutHandoff(
        holdId: holdId,
        expiresAt: expiresAt,
        currency: item["currency"]?.stringValue ?? lines.first?.currency ?? "USD",
        lineItems: lines,
        total: finiteDouble(item["total"]) ?? lines.reduce(0) { $0 + $1.total }
    )
}

func decodeSeatLayerSeatView(_ value: JSONValue?) -> SeatLayerSeatView? {
    guard let item = value?.objectValue else { return nil }
    return SeatLayerSeatView(
        seatId: item["seatId"]?.stringValue,
        title: item["title"]?.stringValue,
        caption: item["caption"]?.stringValue,
        badge: item["badge"]?.stringValue,
        real: item["real"]?.boolValue ?? false,
        generated: item["generated"]?.boolValue ?? false,
        dragHint: item["dragHint"]?.stringValue
    )
}

func decodeSeatLayerPickerAvailabilityOutcome(
    _ value: JSONValue?
) -> SeatLayerPickerAvailabilityOutcome? {
    guard let source = value?.objectValue else { return nil }
    let item = source["result"]?.objectValue ?? source
    guard item["lost"] != nil || item["holdLapsed"] != nil else { return nil }

    let holdLapsed = item["holdLapsed"]?.boolValue == true
    let lapsed = uniqueStrings(item["lapsedLabels"] ?? item["lapsed"])
    let recoverable = uniqueStrings(
        item["recoverableLabels"] ?? item["recoverable"]
    ).filter(Set(lapsed).contains)
    return SeatLayerPickerAvailabilityOutcome(
        refreshed: item["refreshed"]?.boolValue != false,
        lostLabels: uniqueStrings(item["lost"]),
        holdLapsed: holdLapsed,
        lapsedLabels: holdLapsed ? lapsed : [],
        recoverableLabels: holdLapsed ? recoverable : [],
        revision: exactInteger(item["revision"]),
        heldForMs: exactInteger(item["heldForMs"])
    )
}

private func decodePickerEvent(_ value: JSONValue?) -> SeatLayerPickerEventDetails? {
    guard let item = value?.objectValue,
          let key = nonEmpty(item["key"]?.stringValue) else { return nil }
    let rawMode = item["mode"]?.stringValue ?? "live"
    return SeatLayerPickerEventDetails(
        key: key,
        name: item["name"]?.stringValue ?? key,
        mode: EventMode(rawValue: rawMode) ?? .unknown(rawMode),
        currency: item["currency"]?.stringValue ?? "USD",
        venue: item["venue"]?.stringValue,
        startsAt: finiteDouble(item["startsAt"]),
        timezone: item["timezone"]?.stringValue,
        locale: item["locale"]?.stringValue,
        posterURL: item["posterUrl"]?.stringValue,
        salesClosed: item["salesClosed"]?.boolValue ?? false,
        startsAtLabel: item["startsAtLabel"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 },
        salesState: nonEmpty(item["salesState"]?.stringValue),
        venueSelling: item["venueSelling"]?.boolValue ?? false
    )
}

func decodeBranding(_ value: JSONValue?) -> SeatLayerPickerBranding {
    let item = value?.objectValue
    let tokens = item?["tokens"]?.objectValue
    return SeatLayerPickerBranding(
        brandName: item?["brandName"]?.stringValue,
        logoURL: item?["logoUrl"]?.stringValue,
        attributionRequired: item?["attributionRequired"]?.boolValue ?? true,
        accent: item?["accent"]?.stringValue ?? tokens?["accent"]?.stringValue,
        accentInk: item?["accentInk"]?.stringValue ?? tokens?["accentInk"]?.stringValue,
        background: item?["background"]?.stringValue ?? tokens?["background"]?.stringValue,
        surface: tokens?["surface"]?.stringValue,
        text: item?["textColor"]?.stringValue ?? tokens?["text"]?.stringValue,
        muted: tokens?["muted"]?.stringValue,
        line: tokens?["line"]?.stringValue,
        fontFamily: tokens?["fontFamily"]?.stringValue,
        radius: finiteDouble(tokens?["radius"])
    )
}

private func decodeCategory(_ value: JSONValue) -> SeatLayerPickerCategory? {
    guard let item = value.objectValue,
          let key = nonEmpty(item["key"]?.stringValue) else { return nil }
    let tiers = decodeCodableList(item["tiers"], as: CategoryTier.self)
    let prices = tiers.map(\.price)
    let base = finiteDouble(item["price"]) ?? prices.first ?? 0
    let reportedAvailability = exactInteger(item["available"])
    let lowest = finiteDouble(item["priceMin"])
    return SeatLayerPickerCategory(
        key: key,
        label: item["label"]?.stringValue ?? key,
        color: item["color"]?.stringValue ?? "#6e7bff",
        priceMin: lowest ?? prices.min() ?? base,
        priceMax: finiteDouble(item["priceMax"]) ?? prices.max() ?? base,
        available: max(0, reportedAvailability ?? 0),
        availabilityReported: reportedAvailability.map { $0 >= 0 } ?? false,
        notForSale: item["notForSale"]?.boolValue ?? false,
        tiers: tiers,
        free: exactInteger(item["free"]).map { max(0, $0) },
        onOffer: decodeSeatLayerPriceOffer(item["onOffer"]),
        // An older page writes 0 for a category without a price.
        hasPrice: lowest == nil ? nil : true,
        wholeSuites: decodeSeatLayerCategorySuites(item["wholeSuites"])
    )
}

/// `wholeSuites` of a category. Without a name, or without both a price and the
/// words for one, there is no line to draw.
func decodeSeatLayerCategorySuites(_ value: JSONValue?) -> SeatLayerCategorySuites? {
    guard let item = value?.objectValue,
          let label = nonEmpty(item["label"]?.stringValue) else { return nil }
    let lowest = finiteDouble(item["priceMin"])
    let text = nonEmpty(item["priceText"]?.stringValue)
    guard lowest != nil || text != nil else { return nil }
    return SeatLayerCategorySuites(
        label: label,
        beside: item["beside"]?.boolValue ?? false,
        priceMin: lowest,
        priceMax: finiteDouble(item["priceMax"]) ?? lowest,
        priceText: text
    )
}

private func decodeZone(_ value: JSONValue) -> SeatLayerPickerZone? {
    guard let item = value.objectValue,
          let id = nonEmpty(item["id"]?.stringValue) else { return nil }
    return SeatLayerPickerZone(
        id: id,
        label: item["label"]?.stringValue ?? id,
        color: item["color"]?.stringValue
    )
}

/// A line for every selected seat the runtime left out of its own cart.
///
/// The seat carries its own price, category and address, so nothing here is
/// invented; a seat without a price is a line at zero, which the runtime's own
/// hold corrects the moment it is made.
private func cartLinesFor(
    seatsMissingFrom reported: [SeatLayerPickerCartLine],
    selection: [SelectedSeat],
    currency: String
) -> [SeatLayerPickerCartLine] {
    let reportedLabels = Set(reported.map(\.label))
    return selection.compactMap { seat in
        guard !reportedLabels.contains(seat.label) else { return nil }
        return SeatLayerPickerCartLine(
            lineKey: seat.objectId ?? seat.id,
            label: seat.label,
            displayLabel: seat.displayLabel,
            displayType: seat.displayType,
            objectId: seat.objectId ?? seat.id,
            objectType: seat.objectType?.rawValue ?? "seat",
            categoryKey: seat.categoryKey ?? "",
            tierId: seat.tierId,
            tierName: seat.tiers?.first(where: { $0.id == seat.tierId })?.name,
            unitPrice: seat.price ?? 0,
            currency: seat.currency ?? currency,
            quantity: max(1, seat.quantity ?? 1),
            seatId: seat.id,
            sectionLabel: seat.sectionLabel,
            rowLabel: seat.rowLabel,
            seatNumber: seat.seatNumber,
            suite: seat.suite
        )
    }
}

private func decodeSection(_ value: JSONValue) -> SeatLayerPickerSectionSummary? {
    guard let item = value.objectValue,
          let id = nonEmpty(item["id"]?.stringValue) else { return nil }
    return SeatLayerPickerSectionSummary(
        id: id,
        label: item["label"]?.stringValue ?? id,
        displayLabel: item["displayLabel"]?.stringValue,
        zoneId: item["zoneId"]?.stringValue,
        zoneLabel: item["zoneLabel"]?.stringValue,
        entrance: item["entrance"]?.stringValue,
        color: item["color"]?.stringValue,
        dominantCategoryKey: item["dominantCategoryKey"]?.stringValue,
        seatsLeft: exactInteger(item["seatsLeft"]),
        accessibleFree: exactInteger(item["accessibleFree"]),
        priceMin: finiteDouble(item["priceMin"]),
        priceMax: finiteDouble(item["priceMax"])
    )
}

private func decodeCartLine(
    _ value: JSONValue,
    categories: [SeatLayerPickerCategory]
) -> SeatLayerPickerCartLine? {
    guard let item = value.objectValue,
          let label = nonEmpty(item["label"]?.stringValue) else { return nil }
    let objectId = item["objectId"]?.stringValue ?? label
    let categoryKey = item["categoryKey"]?.stringValue ?? ""
    let tierId = item["tierId"]?.stringValue
    let tierName = nonEmpty(item["tierName"]?.stringValue) ?? categories
        .first(where: { $0.key == categoryKey })?
        .tiers.first(where: { $0.id == tierId })?
        .name
    return SeatLayerPickerCartLine(
        lineKey: item["lineKey"]?.stringValue ?? item["key"]?.stringValue ?? objectId,
        label: label,
        displayLabel: item["displayLabel"]?.stringValue,
        displayType: item["displayType"]?.stringValue,
        objectId: objectId,
        objectType: item["objectType"]?.stringValue ?? "seat",
        categoryKey: categoryKey,
        tierId: tierId,
        tierName: tierName,
        unitPrice: finiteDouble(item["unitPrice"]) ?? 0,
        currency: item["currency"]?.stringValue ?? "USD",
        quantity: exactInteger(item["quantity"]) ?? 1,
        seatId: item["seatId"]?.stringValue,
        sectionLabel: item["sectionLabel"]?.stringValue,
        rowLabel: item["rowLabel"]?.stringValue,
        seatNumber: item["seatNumber"]?.stringValue,
        suite: decodeSeatLayerPickerLineSuite(item, label: label),
        held: item["held"]?.boolValue
    )
}

private func decodeMap(_ value: JSONValue?) -> SeatLayerPickerMapState {
    let item = value?.objectValue
    let reportsView3DPosition = item.map { object in
        [
            "view3dPreviousSeatId",
            "view3dNextSeatId",
            "view3dFocusedSectionId",
        ].contains(where: object.keys.contains)
    } ?? false
    return SeatLayerPickerMapState(
        rung: item?["rung"]?.stringValue ?? "overview",
        viewMode: item?["viewMode"]?.stringValue ?? item?["projection"]?.stringValue ?? "flat",
        buyerView: item?["buyerView"]?.stringValue ?? "map",
        view3DNavigationMode: item?["view3dNavigationMode"]?.stringValue ?? "orbit",
        view3DTargetSeatId: item?["view3dTargetSeatId"]?.stringValue,
        view3DTargetSeat: item?["view3dTargetSeat"].flatMap {
            try? $0.decode(SelectedSeat.self)
        },
        view3DPreviousSeatId: item?["view3dPreviousSeatId"]?.stringValue,
        view3DNextSeatId: item?["view3dNextSeatId"]?.stringValue,
        view3DFocusedSectionId: item?["view3dFocusedSectionId"]?.stringValue,
        reportsView3DPosition: reportsView3DPosition,
        view3DPlaces: decodeVenuePlaces(item?["view3dPlaces"]),
        view3DReturnsTo: item?["view3dReturnsTo"]?.stringValue,
        listSectionId: item?["listSectionId"]?.stringValue,
        activeFloorId: item?["activeFloorId"]?.stringValue ?? item?["floorId"]?.stringValue,
        focusedSectionId: item?["focusedSectionId"]?.stringValue,
        focusedSection: item?["focusedSection"].flatMap(decodeSection),
        colorblindSafe: item?["colorblindSafe"]?.boolValue ?? false,
        hideLimitedView: item?["hideLimitedView"]?.boolValue ?? false,
        canZoomIn: item?["canZoomIn"]?.boolValue ?? true,
        canZoomOut: item?["canZoomOut"]?.boolValue ?? true,
        atVenueFit: item?["atVenueFit"]?.boolValue,
        categoryFilter: uniqueStrings(item?["categoryFilter"]),
        accessibilityFilter: uniqueStrings(item?["accessibilityFilter"]),
        accessNeeds: uniqueAccessNeeds(item?["accessNeeds"]),
        floors: decodeList(item?["floors"], using: decodeFloor),
        floorMode: item?["floorMode"]?.stringValue,
        floorLabelStyle: item?["floorLabelStyle"]?.stringValue,
        viewportInsets: decodeInsets(item?["viewportInsets"])
    )
}

private func decodeVenuePlaces(_ value: JSONValue?) -> SeatLayerPickerVenuePlaces? {
    guard let item = value?.objectValue else { return nil }
    return SeatLayerPickerVenuePlaces(
        floors: decodeList(item["floors"], using: decodeFloor),
        floorId: nonEmpty(item["floorId"]?.stringValue),
        areas: decodeList(item["areas"], using: decodeVenueArea),
        areaId: nonEmpty(item["areaId"]?.stringValue)
    )
}

private func decodeVenueArea(_ value: JSONValue) -> SeatLayerPickerVenueArea? {
    guard let item = value.objectValue,
          let id = nonEmpty(item["id"]?.stringValue),
          let label = nonEmpty(item["label"]?.stringValue) else { return nil }
    return SeatLayerPickerVenueArea(
        id: id,
        kind: item["kind"]?.stringValue ?? "zone",
        label: label,
        floorId: nonEmpty(item["floorId"]?.stringValue),
        note: nonEmpty(item["note"]?.stringValue)
    )
}

private func decodeFloor(_ value: JSONValue) -> SeatLayerPickerFloorInfo? {
    guard let item = value.objectValue,
          let id = nonEmpty(item["id"]?.stringValue),
          let name = nonEmpty(item["name"]?.stringValue) else { return nil }
    return SeatLayerPickerFloorInfo(id: id, name: name, level: exactInteger(item["level"]))
}

private func decodeInsets(_ value: JSONValue?) -> SeatLayerPickerViewportInsets? {
    guard let item = value?.objectValue else { return nil }
    return SeatLayerPickerViewportInsets(
        top: max(0, finiteDouble(item["top"]) ?? 0),
        right: max(0, finiteDouble(item["right"]) ?? 0),
        bottom: max(0, finiteDouble(item["bottom"]) ?? 0),
        left: max(0, finiteDouble(item["left"]) ?? 0)
    )
}

private func uniqueAccessNeeds(_ value: JSONValue?) -> [SeatLayerPickerAccessNeed] {
    var seen = Set<String>()
    return decodeList(value) { entry in
        guard let item = entry.objectValue,
              let rawKey = item["key"]?.stringValue,
              let key = nonEmpty(rawKey.trimmingCharacters(in: .whitespacesAndNewlines)),
              seen.insert(key).inserted else { return nil }
        return SeatLayerPickerAccessNeed(
            key: key,
            count: exactInteger(item["count"]).map { max(0, $0) }
        )
    }
}

private func enabledCapabilities(_ value: JSONValue?) -> Set<String> {
    guard let fields = value?.objectValue else { return [] }
    return Set(fields.compactMap { key, value in
        if value.boolValue == true { return key }
        if let items = value.arrayValue, !items.isEmpty { return key }
        return nil
    })
}

private func uniqueStrings(_ value: JSONValue?) -> [String] {
    var seen = Set<String>()
    return (value?.arrayValue ?? []).compactMap { item in
        guard let string = item.stringValue, seen.insert(string).inserted else { return nil }
        return string
    }
}

private func decodeList<T>(
    _ value: JSONValue?,
    using decode: (JSONValue) -> T?
) -> [T] {
    (value?.arrayValue ?? []).compactMap(decode)
}

private func decodeCodableList<T: Decodable>(
    _ value: JSONValue?,
    as type: T.Type
) -> [T] {
    (value?.arrayValue ?? []).compactMap { try? $0.decode(type) }
}

private func nonEmpty(_ value: String?) -> String? {
    guard let value, !value.isEmpty else { return nil }
    return value
}

private func exactInteger(_ value: JSONValue?) -> Int? {
    switch value {
    case .int(let number):
        return number
    case .double(let number) where number.isFinite && number.rounded() == number:
        return Int(exactly: number)
    default:
        return nil
    }
}

private func finiteDouble(_ value: JSONValue?) -> Double? {
    guard let number = value?.doubleValue, number.isFinite else { return nil }
    return number
}
