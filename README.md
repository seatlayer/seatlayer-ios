# SeatLayer SDK for iOS: seat map and native seat picker for Swift and SwiftUI

[![CI](https://github.com/seatlayer/seatlayer-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/seatlayer/seatlayer-ios/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/seatlayer/seatlayer-ios)](https://github.com/seatlayer/seatlayer-ios/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-%E2%89%A55.9-F05138.svg)](https://swift.org/)
[![iOS](https://img.shields.io/badge/iOS-%E2%89%A515-000000.svg)](https://developer.apple.com/ios/)
[![License: MIT](https://img.shields.io/badge/license-MIT-111827.svg)](LICENSE)

> **Latest release: 1.0.0.** Add it with Swift Package Manager from this
> repository's `v1.0.0` tag.

The official SeatLayer iOS seat map SDK for Swift and SwiftUI adds an
interactive seating chart and a ready-made native seat picker to ticketing apps.
Buyers see live availability, pick their own seats or the best available, and
hold them while they check out. The header, filters, seat card, cart, hold
timer, checkout hand-off, errors and navigation are SwiftUI and UIKit views
driven by a typed Swift controller; the venue map inside them is SeatLayer's
own, the same map buyers see on the web. SeatLayer is seating chart and
reserved-seat ticketing software built for venues up to stadium scale.

![The seat map picker of the iOS SDK: the whole venue, a section, a seat's card with the view from it and its ticket types, both seats in the cart, the list of sections, and the venue in 3D](https://raw.githubusercontent.com/seatlayer/seatlayer-ios/main/Docs/media/picker-flow.gif)

## What SeatLayer is

SeatLayer is reserved-seat ticketing and seating software: organizers sell with hosted checkout,
a box office, door check-in and season tickets, and platforms add the same seat maps, with 3D
seat views, through the SeatLayer SDK and API. One chart drives the 2D map, the 3D venue and the
view from each seat (3D for venues up to 60,000 seats; the 2D map benchmarked at 200,000 seats).

[Website](https://seatlayer.io/) · [For developers](https://seatlayer.io/developers/) ·
[Season tickets](https://seatlayer.io/season-tickets/) · [Pricing](https://seatlayer.io/pricing/) ·
[Live demo](https://seatlayer.io/demo/)

Season tickets and runs open with [`SeatLayerSeasonPicker`](#sell-a-season) and [`SeatLayerRunPicker`](#sell-a-run).

## Try it

- [Buyer seat-map demo](https://app.seatlayer.io/demo/play) in your browser, no account needed · [All live demos](https://seatlayer.io/demo/)
- [Quickstart](https://docs.seatlayer.io/start/quickstart/): your first event and keys
- [Swift and SwiftUI seat-map guide](https://docs.seatlayer.io/buyer-sdk/ios/) · [Holds and checkout](https://docs.seatlayer.io/buyer-sdk/holds-and-checkout/) · [SDK catalog](https://docs.seatlayer.io/sdk-catalog.json)
- [Pricing](https://seatlayer.io/pricing/): test mode is free; live, the first 100 sold seats each month are free, then 10¢ down to 5¢ per sold seat, with no subscription, and purchased credits never expire.

Two-step shape: the buyer picks and holds seats in the client with your public key, then your server confirms the booking with your secret key while your platform keeps checkout and its own payment provider.

More from SeatLayer:
[SeatLayer reserved-seating platform](https://seatlayer.io/) ·
[SeatLayer Flutter seat map SDK](https://github.com/seatlayer/seatlayer-flutter) ·
[SeatLayer Android seat map SDK](https://github.com/seatlayer/seatlayer-android) ·
[SeatLayer React Native SDK](https://github.com/seatlayer/seatlayer-react-native) ·
[SeatLayer AI Toolkit](https://github.com/seatlayer/seatlayer-ai-toolkit)

## Install

Swift package (SPM), iOS 15+.

In Xcode, choose **File → Add Package Dependencies** and enter:

```text
https://github.com/seatlayer/seatlayer-ios.git
```

Or declare it explicitly in a manifest:

```swift
dependencies: [
    .package(url: "https://github.com/seatlayer/seatlayer-ios.git", from: "1.0.0")
]
```

Add the `SeatLayer` product to your iOS target, then import it:

```swift
import SeatLayer
```

## Ready-made native picker

SwiftUI receives the complete buyer journey in one view. `onCheckout` is
called once with the typed handoff after the runtime creates or reuses the
authoritative hold:

```swift
import SeatLayer
import SwiftUI

struct TicketPicker: View {
    var body: some View {
        SeatLayerPicker(
            configuration: SeatLayerConfiguration(
                event: "ev_xxx",
                locale: "en",
                currency: "USD"
            ),
            onCheckout: { handoff in
                try await checkoutBackend.begin(with: handoff)
            }
        )
    }
}
```

UIKit hosts the exact same component tree:

```swift
let picker = SeatLayerPickerViewController(
    configuration: SeatLayerConfiguration(event: "ev_xxx"),
    onCheckout: { handoff in
        try await checkoutBackend.begin(with: handoff)
    },
    onClose: { navigationController?.popViewController(animated: true) }
)
```

Use `picker.handleBack()` from UIKit navigation to consume the deterministic
prompt → cart → confirmation → section → venue → host ladder. Call
`updateAppearance(theme:themeMode:strings:styles:)` to change appearance
without remounting the renderer or losing selection/camera state.

`SeatLayerPickerCallbacks` exposes typed ready/load, selection/validity,
hold/expiry, access, unavailable-object, close/error, theme, section, seat,
seat-view, and Continue observations. The original one-argument
`onHoldChanged` callback remains source compatible; `onHoldTransition` adds
the optional hold/handoff lifecycle without changing that closure type.

Applicable Adult/Child/Companion tiers render natively and are applied before
confirmation, with the authoritative tier and price retained through cart and
checkout. In 3D, native controls let the buyer step to the previous or next seat
in the row, look around the view from a seat, and go back to the overview or the
map without confirming the seat. They appear when the event's map supports them.

**Prepare the picker in advance (optional).** Call `SeatLayerPicker.prewarm()`
when the event screen appears. With the `configuration` you will open, the event's map
comes in advance too, for an event with a public key and with a page that names
`page-prepare-v1`. The next picker that opens uses it. It is let go after five minutes
or on a memory warning, and `SeatLayerPicker.cancelPrewarm()` lets it go early.

```swift
Task { try await SeatLayerPicker.prewarm(configuration: configuration) }
```

**Stay current when the buyer returns.** The ready SwiftUI picker observes
`scenePhase`; the ready UIKit host observes application notifications. On
foreground they report lifecycle state to the runtime, consume any hold-lapse
or lost-inventory outcome, optionally request fresh availability, and then
synchronize the authoritative snapshot before new buyer actions.

`SeatLayerPickerOptions(refreshOnResume: false)` skips the optional explicit
availability request; runtime lifecycle truth is still consumed.
`announceHoldLapse: false` keeps reconciliation but leaves the visible lapse
message to the host. A custom host can call `controller.lifecycle`,
`controller.refreshAvailability()`, and `controller.synchronize()` directly.

See [Native picker integration](Docs/native-picker.md) and
[security and hold ownership](Docs/native-picker-security.md).

## Sell a run

A **run** is a few performances sold to one buyer as one hold.

```swift
SeatLayerRunPicker(
    configuration: SeatLayerRunConfiguration(run: "pg_your_run"),
    onContinue: { handoff in await bookOnYourBackend(handoff.operationId) },
    onClose: { dismiss() }
)
```

- `onContinue` hands over the hold. Your server books it by `operationId`, at
  your prices. A run's handoff carries no prices.
- `initialOperationId` with `initialHoldId` opens a hold again only for the
  buyer who placed it, so pass that buyer's `buyerAccessToken` or
  `buyerAccessTokenProvider` with them.
- The bar is a SwiftUI view; the performances, map and cart are SeatLayer's
  page, shown inside your app.

## Sell a Season

A **Season** is a package of dates sold as the same seat for every date.

```swift
SeatLayerSeasonPicker(
    configuration: SeatLayerSeasonConfiguration(season: "sea_your_season", publicKey: "pk_your_key"),
    onContinue: { handoff in await bookOnYourBackend(handoff.operationId) },
    onClose: { close in dismiss() }
)
```

- `onContinue` hands over the hold. Your server books it by `operationId`, at
  your prices, then the app calls `controller.markBooked`.
- With seats held, close asks the buyer whether to release or keep them.
  `onClose` says how it ended: `kept` comes with the hold's `operationId`, to
  open it again with `initialOperationId`.
- `initialOperationId` opens a hold again only for the buyer who placed it, so
  pass that buyer's `buyerAccessToken` or `buyerAccessTokenProvider` with it.
- For a Season, the hold belongs to the buyer access session that placed it.
  To open it again, give the page that same session's token while it is
  still valid: a new session made for the same buyer does not see the hold.
  The Season then opens with nothing held, and `errors` gets `.bridge` with
  code `season_operation_not_found`.
- With `themeMode: .auto` the page follows the app between light and dark
  without a reload.

## Works as a native picker

**Every buyer control is native SwiftUI or UIKit.** The seat map itself (venue,
seats, labels, the 3D scene and the view from a seat) is the SeatLayer map from
the web, shown inside your app. The SDK draws the header, price and floor rails,
map controls, seat decisions, cart, hold timer, checkout button, loading and
error states, and accessibility labels. Each picker has one map, so changing the
native look never reloads the map or loses the buyer's position, selection or
hold.

The three supported integration levels are a ladder. Customization keeps the
ready flow; composition keeps the controller, runtime truth, and checkout
contract:

| Level | You want | You write | You keep |
| --- | --- | --- | --- |
| **1** | The complete buyer flow | `SeatLayerPicker` or `SeatLayerPickerViewController` | Native layout, states, holds, and checkout |
| **2** | The flow in your brand and words | Theme, styles, strings, options, or builders | Canonical layout and behavior |
| **3** | Your own screen | `SeatLayerPickerScope` plus public components | Runtime snapshots, typed actions, holds, and handoff |

```mermaid
flowchart TD
  A["SeatLayerConfiguration<br/>event + buyer access"] --> B{"How much<br/>does the app own?"}
  B -->|"The journey"| C["SeatLayerPicker<br/>SwiftUI or UIKit"]
  B -->|"The look"| D["theme · styles<br/>strings · options · builders"]
  B -->|"The screen"| E["SeatLayerPickerScope<br/>+ public components"]
  C --> F["onCheckout(handoff)"]
  D --> F
  E --> F
  F --> G["Your backend inspects<br/>and books the hold"]
```

## Customize the picker

Four public layers change presentation without rebuilding inventory or hold
behavior.

**Colors: a semantic theme.** Native chrome and the renderer receive the same
approved roles, and `.auto` tracks the current iOS color scheme without
remounting:

```swift
let theme = SeatLayerPickerTheme(
    background: "#0F1522",
    surface: "#1A2234",
    text: "#EEF1F8",
    accent: "#FF6584",
    onAccent: "#111827",
    map: SeatLayerPickerMapTheme(
        background: "#0F1522",
        rowLabelColor: "#D7DEEA",
        textColor: "#EEF1F8",
        selectionColor: "#FF6584"
    )
)
```

**One surface: a typed style slot.** A style changes appearance, not ownership
or inventory truth:

```swift
var styles = SeatLayerPickerStyles()
styles[.checkoutBar] = SeatLayerPickerPartStyle(
    background: "#FF6584",
    cornerRadius: 18,
    horizontalPadding: 12,
    verticalPadding: 8
)
```

**Visibility and words: options and strings.** Chrome gates remove optional
default parts, while the 43 bundled locale dictionaries resolve exact BCP-47,
then language, then English:

```swift
let options = SeatLayerPickerOptions(
    chrome: SeatLayerPickerChromeOptions(floorStrip: false)
)
let strings = SeatLayerPickerStrings(
    overrides: [
        .continueWord: "Review order"
    ],
    localeIdentifier: "fr-FR"
)
```

**Levels.** A phone draws one small button that opens the list of levels, and a
tablet draws them as a strip in the side panel. `floorStrip: true` draws the strip
on a phone's map, and `floorStrip: false` draws the button on a tablet too. In 3D
the button stands on both, says "Levels & zones" and lists the levels and the
zones, each zone with what it starts at.

**3D limit.** `SeatLayerPickerOptions(max3DSeats:)`: 3D opens for venues up to 60,000 seats; on a touch screen the default is 30,000 unless you set this option.

**Opens in 3D.** A chart whose author chose "Opens in 3D" in the Designer opens in
3D. Set `initialBuyerView: .map` or `.venue3D` in `SeatLayerPickerOptions` to
decide it in the app. `open3DFromSeats: 500` opens a chart left on Automatic in 3D
from 500 seats on; it needs a page that names `first-view-by-size-v1`. Where 3D cannot
be shown the map stays. `leaveSlow3D: true`
takes a picker that opened in 3D back to the map, with a message, on a device that
draws 3D too slowly; it needs a page that names `leave-slow-3d-v1`.

**Choose from a list.** With a map page that names `seat-list-v1` the Map | 3D
control has a third part, List: the sections, the rows of the one that is open,
and a button for every free seat, with VoiceOver too. `setBuyerView("list")` opens
it from a button of your own, and `initialBuyerView: .list` opens the picker in it,
with a page that names `first-view-list-v1`. `enableList: false` takes the list out,
for a picker with only the map and 3D.

**3D made ready ahead.** While the buyer looks at the map the page makes 3D ready,
so that it opens at once. `prepare3D: false` waits for the press and saves a
download of about 330 kB for buyers who never open it.

**The seat card** opens with the view from the seat, names it, and offers the
free seats beside it with one count, so three seats together are one press on
"Add 3 seats". Say what it shows, and add a line of your own:

```swift
let options = SeatLayerPickerOptions(
    seatCard: SeatLayerSeatCardOptions(
        showSeatsTogether: true, // needs a page that names seats-together-v1
        text: { seat, _ in
            seat.sectionLabel == "Floor" ? ["Standing room in front of you"] : nil
        }
    )
)
```

**Your own prices.** Show the prices your backend charges on the price list, the
seat card and the cart, by category and by single seat:

```swift
let options = SeatLayerPickerOptions(
    pricing: SeatLayerPickerPricing(
        categories: ["stalls": SeatLayerCategoryPricing(base: 45, tiers: ["child": 20])],
        objects: [
            "A-12": SeatLayerSeatPricing(60),
            "A-13": .tiers(["adult": 60, "child": 30]),
        ]
    )
)
```

A seat's own price wins over its category's. New options reach the open map, as
does `controller.setPricing(pricing)`. These prices are for display: charge from
your server.

**Only some seats.** `SeatLayerConfiguration(selectableObjects: ["A-1", "A-2"])` lets
this buyer choose those seats and no others, a guest's own for example.
`unselectableAsUnavailable: true` shows the others as unavailable, with a map page
that names `unselectable-unavailable-v1`.

**Levels.** `SelectedSeat.floorId` and `levelName` name a seat's level on a chart
with two or more.

**One whole part: a builder.** Each builder receives the live snapshot,
controller, presentation state, style, and the canonical `defaultContent`:

```swift
var builders = SeatLayerPickerBuilders()
builders.header = { context in
    AnyView(
        context.defaultContent
            .background(.ultraThinMaterial)
    )
}
```

A builder is called while its part stands on the screen. The parts for loading,
an error, an empty venue, ended access, a booked order, a lapsed hold and a failed
action are called only while they have something to show. [The guide](Docs/native-picker.md#whole-part-builders)
lists all 29 parts with their layout.

**Your own "Try again".** `context.controller.retry()` loads the map again, in the
ready-made picker and in a layout of your own. One press loads it once:

```swift
builders.error = { context in
    AnyView(
        VStack {
            Text("The map did not load.")
            Button("Try again") { context.controller.retry() }
        }
    )
}
```

For a panel about ended access, `controller.accessPanelReason` says why it stands,
and `controller.refreshAccess()` asks for a new token without a new page.

Missing or throwing builders fall back to the canonical component. Test Mode
intentionally has no builder slot and follows runtime event truth. The picker
draws no "Powered by SeatLayer" line.

Pass `theme`, `themeMode`, `styles`, `strings`, `options`, and `builders` to
`SeatLayerPicker`; UIKit can apply theme/string/style changes in place with
`updateAppearance(theme:themeMode:strings:styles:)`.

## Build your own native picker

`SeatLayerPickerScope` gives a custom SwiftUI tree one controller, one
presentation model, and one renderer session. Use `SeatLayerPickerMap` for the
map and any of the public native components around it:

```swift
let options = SeatLayerPickerOptions(confirmSelection: true)

SeatLayerPickerScope(options: options) { controller in
    ZStack {
        SeatLayerPickerMap(
            configuration: SeatLayerConfiguration(event: "ev_xxx"),
            options: options,
            controller: controller
        )
        VStack {
            SeatLayerPickerHeader()
            SeatLayerPickerPriceLegend()
            HStack {
                SeatLayerPickerTestModeIndicator()
                Spacer()
            }
            Spacer()
            SeatLayerPickerDockBar()
            SeatLayerPickerCartList()
        }
    }
}
```

Where the venue has photographs of the view from its seats, add
`.seatLayerBuyerAssets(for: configuration)` to the scope, and the seat card shows
them. `SeatLayerPicker` does that itself.

Callbacks observe rather than own the flow. `SeatLayerPickerCallbacks` covers
ready/load, selection and validity, holds and expiry, access failures,
unavailable selected objects, theme, section, seat, seat-view, close/error,
and Continue. The controller exposes typed semantic actions such as
`focusSection`, `overview`, `setFloor`, `setCategoryFilter`,
`refreshAvailability`, and `checkout`; custom UI never talks to the map directly.
`await controller.seatStill(seat.id)` answers the view from a seat as a JPEG for a
card of your own, on the map and in 3D, and `openSeatView(seat.id)` opens it.

**A waiting line.** For a big on-sale an event can let buyers in by turn. The
page runs the line, and the picker shows it: in the checkout button, in a note
above the cart, and in the place of the hold clock while it is the buyer's
turn. In your own screen observe `controller.waitingLine`, whose `line` has a
`button`, a `note` and a `turn` (each can be nil, with words ready to print).
It changes once a second during a countdown, so observe it only where you draw
it. When `button.joins` is true, a press calls `controller.joinLine()`. While
the line speaks for a sale that has not opened, `snapshot.event.salesClosed`
can be true: print the line's words and not "sales closed". Without a line
`snapshot.event.salesState` says why sales are closed: `setup` or `testable`
before they open, `paused` or `live` once online sales have closed (with
`venueSelling` where the box office sells on), and `ended` after the event.
`controller.notices` has the page's short messages ("It's your turn"), and
`controller.selectionLimits` the ticket limit when a tap runs into it.

**Whole suites.** An event can sell a section as one suite, all of its seats to
one buyer. One tap selects all of them, and the picker shows one seat card and
one cart card. In your own screen, `snapshot.suites` lists each suite that is
chosen or held, with its words and its price. A seat with a `suite` and the
cart lines with the same `suiteId` stand for the whole of it:
`snapshot.suite(of:)` finds it for a seat or a line. Print `suite.price`,
because each line has only a part of the price, and print
`snapshot.cartCountText` in the place of a ticket count when it is there.
Removing any one line, or deselecting any one seat, gives back the whole suite.
The checkout handoff keeps one line per seat, each with its `suite`.

**A suite sold on request** needs no code in the ready-made picker: a press on it
opens a card that says "Price on request" and a form, and the organizer answers
by email. Nothing joins the cart. In a layout of your own, set
`SeatLayerPickerOptions(suiteRequests: true)` and put a
`SeatLayerSuiteRequestCard()` over the map. Or draw it yourself:
`controller.suiteRequest` has every word of the card and the form,
`controller.sendSuiteRequest(name: …, email: …)` answers with what is wrong
beside a field or that it was sent, and `controller.dismissSuiteRequest()` takes
the light off the suite. `suiteRequests: false` switches it off: a press on such
a suite then does nothing.

**A ticket offer,** such as an early bird, needs no code. A banner says its
name, its price, how many tickets are left and when it ends. Each price it sets
has the offer's mark, with the price before it struck through. In your own
screen, draw `SeatLayerPickerOfferBanner()`, read `snapshot.offer` for its
words, and call `snapshot.priceOffer(of: categoryKey, tierId: …)` for one price.

`overview`, `zoom`, `fit` and `colorblind` of `SeatLayerPickerChromeOptions` are
the master switches of the map controls. A phone keeps the overview and the
color-blind colors in its native sheets by default; enable `phoneOverview` or
`phoneColorblind` to have an enabled one directly on the map as well.
A tablet's side panel lists the venue's sections only with
`SeatLayerPickerChromeOptions(sectionNavigator: true)`, with your own
`sectionNavigator` builder, or while VoiceOver is on.

UIKit apps that own all chrome use `SeatLayerPickerMapView` or
`SeatLayerPickerMapViewController`, observe `pickerController.snapshot`, and
call the controller's typed semantic actions. Never create a second map for
the same scope. They also own truthful Test Mode presentation.

## Native component catalogue

Every default component works inside `SeatLayerPickerScope`; the ready picker
is composed from the same public surface.

| Part | Public default component | Responsibility |
| --- | --- | --- |
| `header` | `SeatLayerPickerHeader` | Event identity, active hold or turn in the waiting line, close |
| `legend` | `SeatLayerPickerPriceLegend`, on a tablet `SeatLayerPickerPriceList` | Runtime price/category filters |
| `floorSelector` | `SeatLayerPickerFloorSelector` | The level button on a phone's map, and the levels and zones in 3D |
| `floorStrip` | `SeatLayerPickerFloorStrip` | The strip of levels in a tablet's side panel |
| `sectionNavigator` | `SeatLayerPickerSectionNavigator` | Section context and stepping, where a tablet's side panel lists the sections |
| `dockBar` | `SeatLayerPickerDockBar` | Focused section and cart entry, with `SeatLayerPickerChromeOptions(showDockBar: true)` |
| `accessibilityFilters` | `SeatLayerPickerAccessibilityFilters` | Runtime-authored access needs |
| `map` | `SeatLayerPickerMap` | The single renderer-owned venue surface |
| `mapControls` | `SeatLayerPickerMapControls` | Fit, overview, zoom, access, Map/3D/List |
| `bestAvailable` | `SeatLayerBestSeatsForm` | Quantity/category/zone request |
| `seatConfirmation` | `SeatLayerPickerSeatConfirmation` | Seat/tier decision on a tablet |
| `confirmCard` | `SeatLayerConfirmCard` | Seat/tier decision on a phone |
| `generalAdmissionPrompt` | `SeatLayerPickerGeneralAdmissionPrompt` | The card of a standing area: ticket type and number |
| `tablePrompt` | `SeatLayerPickerTablePrompt` | How many guests at a table. The ready-made seat card asks it itself; this is for a seat card of your own. In a layout of your own that asks for the guests itself: `SeatLayerConfirmCard(asksForGuests: false)` |
| `suiteRequest` | `SeatLayerSuiteRequestCard` | A suite sold on request, and the form that asks for it |
| `cartList` | `SeatLayerPickerCartList` | Confirmed lines, a whole suite as one, and removal. `changesGuests: true` puts "Change" on a table where `SeatLayerConfirmCard` stands too |
| `cartSheet` | `SeatLayerPickerCartSheet` | A phone's expandable cart, under the waiting line's note |
| `venue3D` | `SeatLayerVenue3D` | Runtime-authored 3D navigation chrome |
| `seatViewChrome` | `SeatLayerSeatViewChrome` | Panorama caption and inspection chrome |
| `holdCountdown` | `SeatLayerPickerHoldCountdown` | Snapshot-derived expiry |
| `holdLapse` | `SeatLayerHoldLapseNotice` | Recoverable foreground lapse |
| `actionError` | `SeatLayerPickerActionError` | In-context retryable action error |
| `checkoutBar` | `SeatLayerPickerCheckoutBar` | Quantity, total, Continue, or the waiting line's words |
| `loading` | `SeatLayerPickerLoadingView` | From the start until the map has its place |
| `error` | `SeatLayerPickerErrorView` | A page or a venue that did not load, with "Try again" |
| `empty` | `SeatLayerPickerEmptyView` | Sold-out truth over the map |
| `accessPanel` | `SeatLayerPickerAccessPanel` | Expired or unavailable access, with its one action |
| `bookedOverlay` | `SeatLayerPickerBookedOverlay` | "You're all set" once a hand-off is booked |
| `toast` | `SeatLayerPickerToastBand` | Short notices on the map, with their action, and the page's own messages |

`SeatLayerPickerTestModeIndicator` is a public truth component outside the 29
replaceable parts. So is `SeatLayerPickerOfferBanner`: the ticket offer that
runs, or the next one.

The picker accepts only newer revisions from its active runtime session,
serializes inventory-changing actions, and joins repeated checkout taps into
one flight. Private buyer tokens remain in memory and never enter an ordinary
snapshot.

## Raw map quick start

`SeatLayerView` is the map alone, with the original chart commands that match
the web `SeatingChart` one to one:

```swift
let map = SeatLayerView()
map.delegate = self

var config = SeatLayerConfiguration(event: "ev_xxx", currency: "USD")
config.apiBase = "https://api.seatlayer.io"

let info = try await map.load(config)
if case .test = info.mode { showTestBadge() }   // books no real inventory

let hold = try await map.hold()
```

For private channel inventory, mint short-lived sessions on your backend for
the exact allowed origin `https://cdn.seatlayer.io` and provide renewals in
memory:

```swift
config.buyerAccessTokenProvider = { context in
    try await buyerBackend.mintSeatLayerAccess(reason: context.reason)
}
```

Give `SeatLayerView` an explicit height or make it full-screen.

## Security boundary

The iOS app **selects and holds** inventory. Your trusted backend **inspects and
books** the hold after payment or order validation.

- Never ship a SeatLayer secret key in the app binary or in any app configuration.
- Treat the checkout handoff as opaque client-to-backend data. Do not log,
  display, persist, or place its `holdId` in analytics.
- Calculate the charge from server-inspected hold items, not app input.
- Reuse your stable order id as `bookingRef` for safe booking retries.
- When your backend has booked the hold, call `controller.markBooked()`. The
  picker then shows "You're all set" and calls `onBooked` once. A hold that
  only runs out or is released is never shown as a sale.
- To give the buyer your own sentence when checkout fails, throw an error that
  conforms to `SeatLayerPickerBuyerFacingError`; its `buyerMessage` is shown as
  it is.

The native picker keeps buyer credentials in memory only, keeps no session data
after it closes, and accepts messages only from the SeatLayer map. If your
checkout callback throws, the picker rejects that exact hand-off and keeps the
buyer in the picker.

Ordinary picker snapshots deliberately omit the opaque `holdId`; only
`SeatLayerPickerCheckoutHandoff` crosses that capability boundary. Before a
successful handoff the picker owns the hold and close may release it. After the
host accepts the handoff, close preserves it and the host owns booking,
rejection/release, or expiry. `initialHoldId` restores a host-owned hold;
`readOnly: true` refuses inventory mutation in the controller and runtime, not
only in hidden UI.

Continue with
[seat holds and secure server-side checkout](https://docs.seatlayer.io/buyer-sdk/holds-and-checkout/)
before connecting payment and booking.

## Layout requirement

**The map must be a fixed-height or full-screen box.** Do not put it inside a
`UIScrollView`, `List`, or SwiftUI `ScrollView`. The canvas consumes pan and
pinch to drive its own zoom, so an enclosing scroll view and the map fight over
every gesture and neither behaves. Give it a definite frame.

The SDK already turns off the scrolling, bounce, double-tap zoom, long-press
callout and text selection that would fight the map's own gestures.

## Raw chart API

`hold` · `resumeHold` · `extendHold` · `release` · `releaseLabels` ·
`bestAvailable` · `holdGA` · `setSeatTier` · `getSelection` · `getCurrentHold` ·
`selectObjects` · `deselectObjects` · `clearSelection` · `selectCategories` ·
`deselectCategories` · `setSelectableObjects` · `setMaxSelection` ·
`getSelectionValidity` · `refreshAccess` · `getGAAreas` · `getFloors` ·
`setFloor` · `setColorblindSafe` · `setViewMode` · `getViewMode` · `zoomIn` ·
`zoomOut` · `zoomToFit` · `destroy`. All are
`async throws`, all named to match the web `SeatingChart` so the two SDKs read
as one product.

Events reach `SeatLayerViewDelegate`, which has a no-op default for every
method: `seatLayerViewDidBecomeReady`, `selectionDidChange`,
`selectionValidityDidChange`, `selectionDidBecomeValid`,
`selectionDidBecomeInvalid`, `didReachSelectionLimit`, `buyerAccessDidExpire`,
`buyerAccessBecameUnavailable`, `selectedObjectsBecameUnavailable`,
`holdDidChange`, `holdWasRestored`, `seatLayerViewHoldDidExpire`, `didFailWith`,
`didReceiveHint`, `didTapGAArea`, `seatHoverDidChange`, `didTapFloor`, plus
`didReceiveUnknownEvent` for anything a newer map version adds. Most are
argument labels of `seatLayerView(_:...)`, for example
`seatLayerView(_:selectionDidChange:)`.

## What 1.x promises

An app that builds with one 1.x version also builds with every later one. Public names stay, and a setting keeps its meaning. A name that gets a better one is marked as deprecated and works until 2.0.

What can come in any update:

- New values in lists of values, such as error codes, notices and busy states. Keep a default case where you handle them.
- New settings. Pass settings by name, not by position.
- Changes to how the ready-made picker looks and moves. Your own theme, styles and parts stay as you set them.

Each version of the SDK loads one fixed version of the map page. That page changes only when you update the SDK.

## Moving from 0.x to 1.0

1.0 is 0.10 without what did nothing, and with the command names of the other
SeatLayer SDKs. An app that uses `SeatLayerPicker` with its options, style and
callbacks builds as it is. Swift Package Manager does not take 1.0 by itself: change
the version of the package to `from: "1.0.0"`, or in Xcode to "Up to Next Major
Version" from 1.0.0.

These have a new name. The old one works until 2.0, and Xcode offers to replace it:

| 0.x | 1.0 |
| --- | --- |
| `removeCartLine(label:)` | `removeObject(_:)` |
| `holdGeneralAdmission(areaId:quantity:…)` of the picker | `setGeneralAdmissionQuantity(areaId:quantity:…)` |
| `setLimitedViewFilter(_:)` | `setLimitedViewHidden(_:)` |
| `setVenue3DNavigationMode(_:)` | `set3DNavigationMode(_:)` |
| `setInteractionEnabled(_:)` | `setMapInteractionEnabled(_:)` |
| `rejectHandoff(_:)`, with the id | `rejectCheckoutHandoff(_:)`, with the handoff |
| `SeatLayerPickerChromeOptions(dock:)` | `SeatLayerPickerChromeOptions(showDockBar:)` |

These are gone:

- `SeatLayerPickerAttribution` and `attribution` of the chrome options, which drew
  nothing.
- `phoneZoom` and `phoneFit` of the chrome options. `zoom` and `fit` count on a phone
  as well.
- `compact` of `SeatLayerPickerBuyerViewControl`, `SeatLayerPickerSeatNotes` and
  `SeatLayerPickerTicketTiers`, which changed nothing.
- `SeatLayerPickerSizeTokens` and the other token lists, and helpers that measure,
  move and word the ready-made parts. Put a number of your own where you used one.

## Forward compatibility

Apps built against an older SDK keep working when the SeatLayer map adds new
values. Every enum the SDK decodes has an `unknown(String)` case, and unknown
fields are ignored. Error `code` is an open string set, so API codes like
`sold_out` pass through, and an unknown command returns `unsupported_command`
instead of crashing. `BundleInfo.supports(command:)` lets you hide UI that an
older map version lacks.

## Differences from the web SDK

The Swift API matches the web `SeatingChart` one to one. Two things differ on
iOS: a command that gets no answer within 15 seconds fails with a timeout error
(a late answer is dropped), and the hover tooltip is off by default on touch
screens, so draw your own seat sheet from `seatHoverDidChange`. An app built against an older SDK keeps working when the map gains new events: an unknown event reaches
`seatLayerView(_:didReceiveUnknownEvent:payload:)` and is otherwise safe to ignore.

## Run the example app

`Example/SeatLayerDemo.xcodeproj` is a UIKit host for the ready-made native
picker. Set `SEATLAYER_API_BASE` (for example `https://api.seatlayer.io`; the
example never assumes one) and `SEATLAYER_EVENT_KEY`, an authorized test event,
in the scheme's **Run → Arguments → Environment Variables**; when the API base
is absent, the example shows setup guidance and does not mount a picker.
Optional `SEATLAYER_DEMO_THEME`, `SEATLAYER_DEMO_LOCALE`,
`SEATLAYER_DEMO_WIDE` and `SEATLAYER_PREWARM` values demonstrate the public
configuration, adaptive layout, theme, locale and `prewarm()` APIs.
`SEATLAYER_RUN_KEY` opens a run instead, and `SEATLAYER_SEASON_KEY` with
`SEATLAYER_PUBLIC_KEY` a Season.
Never commit credentials or customer event identifiers to the shared scheme.

To build and test the package itself, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Frequently asked questions

### Which seat map SDK should I use for an iOS ticketing app?

SeatLayer gives an iOS app a ready-made seat picker in SwiftUI or UIKit, with
live availability, seat holds, best available, and a 3D view of the venue with
the view from each seat for venues up to 60,000 seats. Every control is native
SwiftUI or UIKit, and the seat map itself is the SeatLayer map from the web,
shown inside your app. You pay only for sold seats: 100 a month are free, then
10 cents down to 5 cents a seat, and buyers see no SeatLayer badge on any plan.
The same charts run on the web, Android, Flutter and React Native, and your own
server and payment provider keep the order and the money.

### How do I add a seat map to an iOS app?

Add the Swift package and present `SeatLayerPicker` in SwiftUI or
`SeatLayerPickerViewController` in UIKit. That is the complete buyer flow: live
availability, filters, section/floor navigation, confirmation, cart, holds, 3D inspection for venues up to 60,000 seats, and a
typed checkout handoff. Use `SeatLayerView` only when the app deliberately owns every buyer control and hold
interaction.

### What is native in the SeatLayer iOS SDK?

Everything around the seat map: the header, filters, seat card, cart, hold timer
and checkout hand-off are SwiftUI and UIKit views, and your code works only with
typed Swift commands, payloads, errors and events. The seat map itself is the
SeatLayer map from the web, shown inside your app, so a seat, its price and its
3D view (for venues up to 60,000 seats) are the same on iOS, Android, Flutter
and the web. The API matches the web `SeatingChart` one to one.

### How much does the SeatLayer iOS SDK cost?

Building and testing is free: test mode has no time limit, needs no card and
uses no credits. Live, you pay per sold seat: the first 100 sold seats each
month are free, then 10 cents down to 5 cents a seat, with no subscription, and
credits you buy never expire.

### How do temporary seat holds work?

When a buyer goes to checkout, the SeatLayer picker holds the seats they picked
for that buyer for a set time, which you can change per event, so no other buyer
can take them. A hold that is never booked lapses on its own: the picker tells
the buyer once, and `onHoldExpired` tells your app (`seatLayerViewHoldDidExpire`
on the raw map, where your code calls `hold()` itself). `extendHold` and
`resumeHold` cover longer checkouts and app restarts.

### Can I try the SeatLayer iOS SDK without an account?

You can see the SeatLayer picker in the live browser demo with no account, and
the package's own tests run with no account or network. To run the iOS picker on
live seats, create a test event and set its key as `SEATLAYER_EVENT_KEY` in the
example app's scheme. Test mode is free, with no time limit and no card, and it
uses no credits.

### Do buyers see a SeatLayer badge in my app?

No. Buyers see no SeatLayer badge, on any plan, so the picker shows only your
event's name, logo and theme. The test-mode label stays on test events, so
nobody mistakes a test for a live sale.

## Continue your iOS integration

- [Follow the Swift and SwiftUI seat-map guide](https://docs.seatlayer.io/buyer-sdk/ios/)
  for setup, lifecycle, commands, events, and runtime requirements.
- [Use the native picker integration guide](Docs/native-picker.md) for the
  ready SwiftUI/UIKit hosts, customization, public parts, state ownership and
  `prewarm()`.
- [Connect seat holds to secure server-side checkout](https://docs.seatlayer.io/buyer-sdk/holds-and-checkout/)
  without exposing booking credentials in the app.
- [Run the complete checkout example](https://docs.seatlayer.io/examples/complete-checkout/)
  to connect the buyer hold id to payment and idempotent booking.
- [Compare SeatLayer's mobile seat map SDKs](https://docs.seatlayer.io/buyer-sdk/mobile/)
  when choosing between native iOS, Flutter, React Native, and Android.
- [See how the 3D seat map works](https://seatlayer.io/3d-seat-map/): the 3D
  venue and the view from each seat, built from the same chart, on every plan,
  for venues up to 60,000 seats.
- [Browse the SeatLayer documentation index](https://docs.seatlayer.io/llms.txt)
  (`llms.txt`) for a compact map of the documentation.

## SeatLayer SDK ecosystem

| Surface | Package or source |
| --- | --- |
| JavaScript | [`@seatlayer/js`](https://www.npmjs.com/package/@seatlayer/js) |
| React | [`@seatlayer/react`](https://www.npmjs.com/package/@seatlayer/react) |
| Vue | [`@seatlayer/vue`](https://www.npmjs.com/package/@seatlayer/vue) |
| Angular | [`@seatlayer/angular`](https://www.npmjs.com/package/@seatlayer/angular) |
| React Native | [`@seatlayer/react-native`](https://www.npmjs.com/package/@seatlayer/react-native) |
| iOS | [`seatlayer-ios`](https://github.com/seatlayer/seatlayer-ios) (this package) |
| Flutter | [`seatlayer`](https://pub.dev/packages/seatlayer) |
| Android | [`seatlayer-android`](https://github.com/seatlayer/seatlayer-android) |
| Server SDKs | [Node.js, Python, PHP, Ruby, .NET, Java, and Go](https://docs.seatlayer.io/server-sdk/install/) |

## Scale evidence

Benchmarked on public 100,000-, 150,000- and 200,000-seat venue fixtures on 15 September 2026: 200,000 seats chart-ready in 1.95 s, desktop, local production build. Tested at 10,000 simulated concurrent buyers on one 12,000-seat event (18 September 2026): engine-side hold latency p99 9 ms, zero server errors. Method, fixtures and run files: https://github.com/seatlayer/seatlayer-performance. Live 200,000-seat stadium demo: https://app.seatlayer.io/demo/play/century-stadium-200k.

## License

MIT © SeatLayer
