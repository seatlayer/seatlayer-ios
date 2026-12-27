# Native picker integration

The SeatLayer iOS native picker has three integration levels. All three use the same
protocol-2 runtime state and typed commands; choose based on how much native
layout the host wants to own.

## 1. Ready-made SwiftUI picker

```swift
import SeatLayer
import SwiftUI

struct TicketPicker: View {
    private let configuration = SeatLayerConfiguration(
        event: "ev_xxx",
        locale: "en-GB",
        currency: "GBP"
    )

    var body: some View {
        SeatLayerPicker(
            configuration: configuration,
            options: SeatLayerPickerOptions(
                layout: .adaptive,
                confirmSelection: true,
                enableBestAvailable: true,
                enable3D: true,
                enableSeatView: true,
                holdTtlMs: 15 * 60 * 1_000
            ),
            onCheckout: { handoff in
                try await checkoutBackend.begin(with: handoff)
            },
            onClose: { dismiss() }
        )
    }
}
```

The ready picker owns the native header, legend, map controls, floor and
section navigation, confirmation, exclusive GA/table prompts, cart, hold
status, availability recovery, checkout, loading/error/empty states, and the
required test-mode truth. Phone and wide layouts reuse one mounted renderer.

The picker opens on the view the chart's author chose, the map or the venue in
3D. `SeatLayerPickerOptions(initialBuyerView: .map)` or `.venue3D` decides it in
the app. The map is drawn first, and it stays where 3D cannot be shown.

## 2. Ready-made UIKit host

```swift
let picker = SeatLayerPickerViewController(
    configuration: SeatLayerConfiguration(event: "ev_xxx"),
    options: SeatLayerPickerOptions(layout: .phone),
    onCheckout: { handoff in
        try await checkoutBackend.begin(with: handoff)
    },
    onClose: { [weak self] in
        self?.navigationController?.popViewController(animated: true)
    }
)

addChild(picker)
view.addSubview(picker.view)
picker.didMove(toParent: self)
```

`picker.pickerController` exposes authoritative runtime state and typed
actions. `picker.presentationModel` exposes native-only prompt/cart/error
state. Connect UIKit navigation to `await picker.handleBack()` and inspect
`picker.nextBackStep` for a non-mutating preview.

Pass `SeatLayerPickerCallbacks` for observations that do not own checkout.
The callback surface covers ready/chart-load, selection and validity,
hold/expiry, access expiry/unavailability, unavailable selected objects,
close/error, resolved theme, focused section, confirmed selection/removal,
seat-view opening, and Continue. `onHoldChanged` retains its original
one-hold closure type; use additive `onHoldTransition` when the host also needs
the optional checkout-handoff transition.

Use `picker.updateAppearance(...)` for in-place theme, locale, or style
changes. It keeps the controller, renderer, session, camera, selection, prompt,
and cart mounted.

## 3. Custom native composition

SwiftUI custom layouts must use one `SeatLayerPickerScope` and retain its
scoped default map:

```swift
let options = SeatLayerPickerOptions(confirmSelection: true)

SeatLayerPickerScope(
    options: options,
    themeMode: .auto,
    strings: SeatLayerPickerStrings(localeIdentifier: "de-DE")
) { controller in
    ZStack {
        SeatLayerPickerMap(
            configuration: SeatLayerConfiguration(event: "ev_xxx"),
            options: options,
            controller: controller
        )

        VStack(spacing: 0) {
            SeatLayerPickerHeader()
            SeatLayerPickerPriceLegend()
            HStack {
                SeatLayerPickerTestModeIndicator()
                Spacer()
            }
            Spacer()
            SeatLayerPickerDockBar()
            SeatLayerPickerCartSheet(onCheckout: checkout)
        }
    }
}
```

Add `.seatLayerBuyerAssets(for: configuration)` to the scope where the venue has
photographs of the view from its seats: the seat card then fetches them, with the
buyer's access token on a private event. `SeatLayerPicker` does that itself.

UIKit custom hosts create exactly one `SeatLayerPickerMapView` (or
`SeatLayerPickerMapViewController`), observe `pickerController.snapshot`, and
compose native UIKit controls around it. UI events call semantic controller
methods such as `focusSection`, `overview`, `setFloor`, `setCategoryFilter`,
`deselectObjects`, and `checkout`; they never send bridge envelopes directly.
The host also presents Test Mode truth.

## Ticket tiers and immersive inspection

When a selected seat contains authored tiers, both native confirmation forms
show the choices and update the displayed amount immediately. Select calls
`picker.setSeatTier` first and acknowledges the already-selected seat only
after the runtime returns an authoritative snapshot. A failure leaves the
decision open. The chosen `tierId`, unit price, and currency then come from the
runtime cart and typed checkout handoff.

`Look around` and `View from here` are inspection actions, not confirmation actions.
They preserve the pending decision. Venue 3D uses runtime-authored target,
previous/next, and focused-section fields when available; the bounded fallback
for an older runtime never claims authored row boundaries. At a target, native
chrome exposes Back to venue, previous, panorama, next, and recenter. At the
overview, it exposes Seat map, rotate/move, and supported camera controls.

The seat card opens with the view from the seat: the venue's own photograph, or
else the picture the page draws, in 3D with `seat-still-3d-v1` and on the map with
`seat-still-map-v1`. A press opens the photograph, or flies to the seat in 3D. Once
the buyer looks from that seat the card goes without. For a card of your own
`seatStill(_:width:)` answers the drawn picture as a JPEG, or nil where there is none.
`supportsSeatStill` says whether the page draws one in 3D, and
`supportsSeatStillOnMap` whether it does on the map.

The renderer owns 3D/panorama pixels and gestures. Native owns only the
capability-gated wording and controls. Ordinary floors, dock, access, and map
controls stand down while an immersive surface owns navigation, except in a 3D
view that [names its levels and zones](#levels-and-zones-in-3d); the cart and
required test truth remain. While panorama is open, hardware Escape and
Command-[ are left to the renderer's close surface.

## Seats together

On a page with `seats-together-v1` the card of a new seat has a count. The picker
sends `setSelectionFocus(_:count:)` with 1 when the card opens and with the new
number at each press, and the page chooses the free seats beside the first one and
lights them. `snapshot.together` (`SeatLayerSeatsTogether`) names them in row order
in `seatIds`, and `most` is the largest number the card can offer. None of these
seats is in the cart until the buyer's answer: `setSelectionFocus(nil)` takes them
all, and giving the pressed seat back with `deselectObjects` gives them all back.

`SeatLayerPickerOptions(seatCard:)` takes `SeatLayerSeatCardOptions`: whether the
card shows the price, the category, the view, seats together and the entrance, and
`text`, up to two lines of your own about a seat. A line is cut after 160 letters,
and the card goes without your words where the function throws.

## Seats that their holders sell on

A seat that its holder sells on has `resale` (`SeatResale`) in `snapshot.selection`.
Its `seatIds` are the seats that go together, itself among them; one id is a seat that
is sold on its own. The card and the cart say "Resale" for it.

On a page with `resale-together-v1` the page keeps such seats together: one chosen
chooses the others, and one given back gives back the others, in one snapshot. Where the
buyer's limit leaves no room for all, none is chosen. The card asks about all of them
with one button, and `snapshot.together` has `whole` set: there is no other number of
them. `onSeatSelected` and `onSeatRemoved` are called for each. A seat that comes up for
sale while the page is open is named alone at first, and with the others in the next
snapshot; it needs no answer of its own.

## The waiting line

On a page with `waiting-line-v1` an event can let buyers hold seats only in
their turn. The page joins the line, waits and takes the turn; the picker draws
what it says.

| What the page sends | Where to read it |
| --- | --- |
| `snapshot.line`, and `picker.line` between snapshots | `controller.line`, published by `controller.waitingLine` |
| `picker.notice` | `controller.notices` |
| `selection.limit` | `controller.selectionLimits` |

`SeatLayerPickerLine` has three parts, and each can be nil:

- `button` takes the place of the checkout button's own words, also with an
  empty cart. It is disabled unless `joins` is true; a press then sends
  `picker.joinLine` through `controller.joinLine()`. `fill` (0 to 100) is how
  far the buyer has come. Seats already held keep their own button.
- `note` is a heading and a sentence above the cart.
- `turn` is a clock to `endsAt` in the header, in milliseconds since 1970. It
  is nil while seats are held.

`controller.waitingLine` is an observable object of its own because its words
change once a second during a countdown: a view that observes it redraws, and
the rest of the picker does not. A hold asked for outside the turn fails with
the code `line_waiting`; the cart stays, and the picker shows the page's
sentence. `controller.supportsWaitingLine` is false on a page that cannot run a
line, and `controller.line` is then always nil.

When an error has `details.buyerMessage`, the picker shows that sentence before
any of its own for the code.

## Whole suites

On a page with `whole-suites-v1` an event can sell a section as one suite. The
page selects and gives back all of its seats together, and a ticket limit counts
the suite as one.

- `snapshot.suites` lists each suite that is chosen or held
  (`SeatLayerPickerSuite`): its name, guests, words, `price` and `currency`.
- `SelectedSeat.suite` and `SeatLayerPickerCartLine.suite` name the suite a seat
  or a line belongs to; `SeatLayerPickerCartLine.suiteId` is its id. The lines of
  the checkout handoff carry it too, one line per seat.
- `snapshot.suite(of:)` gives the whole suite for a seat or a line. For a moment
  after a suite is chosen it can lack a `price`; the next snapshot has it.
- `snapshot.cartCountText` ("1 suite · 8 guests") takes the place of the ticket
  count. `presentation.confirmedCountText` is the same for the confirmed cart:
  while a card asks about something new it stays as it was before.
- `controller.removeCartLine(label:)` with any one label of the suite, or
  `controller.deselectObjects(_:)` with any one of its seats, gives back all of
  it. Send one command, not one for each seat.

The price of a suite is `SeatLayerPickerSuite.price`. Each cart line has only a
part of it.

## Suites on request

On a page with `suite-ask-v1` an organizer can sell a suite on request. It is no
question about the cart: a press on it selects nothing. The page lights the suite
and hands the picker the words of a card and a form, the buyer fills the form in,
and the organizer answers by email.

- `SeatLayerPickerOptions.suiteRequests` says whether the page asks. Nil, the
  default, asks in the ready-made layout with its seat card
  (`SeatLayerPickerChromeOptions.confirmCard`) and in no other. Set it to true in
  a layout of your own, and with your own `map` builder in the ready-made one. A
  read-only picker never asks.
- `controller.suiteRequest` (`SeatLayerPickerSuiteRequest`) is the suite that was
  pressed, with every word ready to print, and its `form` the words and the limits
  of the fields. It is nil again after a press on another place, on a new page,
  and after `dismissSuiteRequest()`, which takes the light off the suite.
- `controller.sendSuiteRequest(name:email:phone:message:)` sends what was typed.
  The page checks it: `SeatLayerSuiteRequestAnswer` says that it was `sent`, or
  what is wrong with the name and the email address. The card stays up until it
  is dismissed. It throws when the page gives no answer.

`SeatLayerSuiteRequestCard` draws the card and its form in a layout of your own,
and nothing while there is no suite. Put it at the foot of the map. While the
form is open the keyboard does not resize what is inside `SeatLayerPickerScope`,
so the map does not fit itself anew behind the form.

## What a category costs

On a page with `category-prices-v1` the prices of a category are those of the
places a buyer can take now: seats with a price of their own, every ticket type,
private channels and whole suites.

- `SeatLayerPickerCategory.priceMin` and `priceMax` are the lowest and the highest
  of them. An older page gives the category's own price, or those of its ticket
  types.
- `hasPrice` tells a category at 0, which is free, from one without a price.
- `wholeSuites` (`SeatLayerCategorySuites`) is there where the two prices are not
  the whole answer. With `beside`, single seats sell too, and the suites are a line
  of their own with its `label`. Without it, its prices stand in the place of the
  category's. While buyers ask for all of them both prices are nil, and `priceText`
  says "On request".

The ready-made picker prints both ends in the list beside the map and the lowest
on a chip. An amount of 0 reads `SeatLayerPickerStringKey.free`, unless
`SeatLayerPickerPricing.formatter` writes amounts.

## Ticket offers

On a page with `ticket-offer-v1` an event can have an early bird or another
offer. The page counts it down and says it in its own words; the picker prints
them.

- `snapshot.offer` (`SeatLayerTicketOffer`) is the offer that runs, or the next
  one: its `kicker`, `name`, `line`, and the `detail` behind an "i". Without a
  `kicker` the offer is on some ticket types only. While it counts down, a new
  snapshot comes with each minute.
- `SeatLayerPickerCategory.onOffer` and the `onOffer` of its `tiers`
  (`SeatLayerPriceOffer`) are there only while an offer sets that price. A
  selected seat's own `tiers` do not have it.
- `snapshot.priceOffer(of: categoryKey, tierId: …)` finds the offer of one
  price, and `snapshot.priceOffer(of: line)` that of a cart line.
- `previousPrice` is the price before the offer, to strike through. It is nil
  where the price was not higher.

`SeatLayerPickerOfferBanner` draws the offer in a layout of your own, and nothing
while there is none. `SeatLayerPickerTicketTierChoices` takes the offers of its
ticket types in `offers`, by the type's id.

## Levels and zones in 3D

On a page with `venue-3d-places-v1`, `snapshot.map.view3DPlaces` says where a
buyer can go in the 3D view. It is nil on the map, and in 3D until the page has
read the places. The ready-made picker then keeps the map's buttons in 3D, in the
same places, while no seat is the target: the accessibility filters, the zoom
buttons and the whole venue. Its level button says `Levels & zones` and lists
both, each zone with what it starts at. A choice flies there, and the button then
says where the buyer is.

For your own layout:

- `floors` (lowest first) and `areas` (`id`, `kind`, `label`, `floorId`, `note`)
  are the chart's levels and its zones, or the sections of a chart without zones.
  `note` is what an area starts at, in the page's words. A list that offers no
  choice is empty.
- `floorId` is the level shown alone, and `areaId` the area last gone to. Each is
  nil while there is none.
- `setFloor(_:)` with a level's id shows that level alone, and `showAllFloors()`
  every level. `focusSection(_:)` with an area's id flies there, a zone's id too,
  and `overview()` shows the whole venue again.
- The filters for prices, accessible seats and seats with a limited view work in
  3D as on the map, with the same commands.
- `SeatLayerPickerFloorSelector` and `SeatLayerPickerMapControls` do all of this
  by themselves. Beside `SeatLayerPickerMapControls`, give `SeatLayerVenue3D` the
  argument `showsSceneControls: false`, which leaves out its own zoom buttons. With
  an older page they stay.

An app's own `mapControls` builder stays on the map. The 3D view then keeps its
own zoom buttons.

## The venue while the map loads

On a page with `venue-sketch-v1` the ready-made picker shows the venue's own
blocks while the page builds the map, in the place the map will take. Its loading
picture gives way to them. A loading picture of your own
(`SeatLayerPickerBuilders.loading`) stays as it is, and the page is then not asked
for blocks.

For your own layout:

- `SeatLayerPickerMap(showVenueWhileLoading: true)` asks for them. It is read when
  the page loads.
- `SeatLayerPickerController.venueShown` is true once they are on the page. Take
  your own cover off the map then. `SeatLayerPickerLoadingView` inside the
  `SeatLayerPickerScope` does it by itself. With an older page, or a chart without
  blocks, it stays false.
- They stand on the background of `mapTheme`, or on the picker's own. On a
  see-through background there are none.
- Call `setViewportInsets(_:)` once the picker is ready, with `.zero` too where
  nothing covers the map. The blocks then move to the map's place and fade.
  Without it they leave after half a second.

## Whole-part builders

Builders replace or wrap one complete ownership point in the ready tree:

```swift
var builders = SeatLayerPickerBuilders()
builders.header = { context in
    AnyView(
        context.defaultContent
            .background(.ultraThinMaterial)
    )
}

var styles = SeatLayerPickerStyles()
styles[.checkoutBar] = SeatLayerPickerPartStyle(
    background: "#111827",
    cornerRadius: 16,
    horizontalPadding: 12
)

SeatLayerPicker(
    configuration: configuration,
    styles: styles,
    builders: builders,
    onCheckout: checkout
)
```

Every `SeatLayerPickerPartContext` contains `part`, `snapshot`, `controller`,
`presentation`, `themeMode`, `theme`, `strings`, `options`, `style`, and
`defaultContent`. An absent builder renders the default. Wrapping
`defaultContent` preserves component behavior. A replacement for `.map` must
retain the scoped default map unless the host deliberately takes ownership of
the single renderer instance. Builder execution is fail-safe: an absent or
throwing builder renders `defaultContent` rather than a blank or partially
owned buyer surface.

A builder is called while its part stands on the screen. `loading`, `error`,
`empty`, `accessPanel`, `bookedOverlay`, `holdLapse` and `actionError` are called
only while they have something to show, so a view of your own does not have to
hide itself.

The canonical 29 parts are:

| Part | Default component | Layout | When it stands |
| --- | --- | --- | --- |
| `header` | `SeatLayerPickerHeader` | Both | Always |
| `legend` | `SeatLayerPickerPriceLegend`, in the wide layout's side panel `SeatLayerPickerPriceList` | Both | There are prices to list |
| `floorSelector` | `SeatLayerPickerFloorSelector` | Both | The chart has two levels or more. In the wide layout with `floorStrip: false`, and in 3D |
| `floorStrip` | `SeatLayerPickerFloorStrip` | Both | The chart has two levels or more. In the phone layout with `floorStrip: true` or a builder of your own |
| `sectionNavigator` | `SeatLayerPickerSectionNavigator` | Wide only | With `sectionNavigator: true`, a builder of your own, or VoiceOver on |
| `dockBar` | `SeatLayerPickerDockBar` | Both | With `dock: true`, while a section is open |
| `accessibilityFilters` | `SeatLayerPickerAccessibilityFilters` | Both | In the sheet of the accessibility button |
| `map` | `SeatLayerPickerMap` | Both | Always |
| `mapControls` | `SeatLayerPickerMapControls` | Both | On the map. A builder of your own is not called in 3D |
| `bestAvailable` | `SeatLayerBestSeatsForm` | Both | The cart is empty and the event is on sale. In the phone layout inside the open cart |
| `seatConfirmation` | `SeatLayerPickerSeatConfirmation` | Wide only | The buyer is asked about a seat |
| `confirmCard` | `SeatLayerConfirmCard` | Phone only | The buyer is asked about a seat |
| `generalAdmissionPrompt` | `SeatLayerPickerGeneralAdmissionPrompt` | Both | The buyer pressed a standing area |
| `tablePrompt` | `SeatLayerPickerTablePrompt` | Both | The buyer pressed a table that takes a number of guests, and the seat card is one of your own, switched off, or not asked for (`confirmSelection: false`). The ready-made seat card asks for the guests itself, unless you give this builder. Your builder then asks alone, and a second press on the table offers to remove it. End it with `presentation.confirmTable(_:)` or `cancelTable()` |
| `suiteRequest` | `SeatLayerSuiteRequestCard` | Both | The buyer pressed a suite sold on request |
| `cartList` | `SeatLayerPickerCartList` | Both | There are tickets in the cart |
| `cartSheet` | `SeatLayerPickerCartSheet` | Phone only | On the map. The wide layout has the side panel, whose parts have builders of their own |
| `venue3D` | `SeatLayerVenue3D` | Both | The 3D venue is open |
| `seatViewChrome` | `SeatLayerSeatViewChrome` | Both | The view from a seat is open |
| `holdCountdown` | `SeatLayerPickerHoldCountdown` | Both | A hold runs. It stands inside the ready-made header, so a `header` of your own draws it itself |
| `holdLapse` | `SeatLayerHoldLapseNotice` | Both | A hold ran out while the buyer was away |
| `actionError` | `SeatLayerPickerActionError` | Both | The buyer's last action failed |
| `checkoutBar` | `SeatLayerPickerCheckoutBar` | Both | Always, with an empty cart too |
| `loading` | `SeatLayerPickerLoadingView` | Both | From the start until the map has its place. It stands over the map; the wide layout's side panel has grey bars of its own |
| `error` | `SeatLayerPickerErrorView` | Both | The page or the venue did not load |
| `empty` | `SeatLayerPickerEmptyView` | Both | The event is sold out. Closed sales leave the map in sight, and the cart says why |
| `accessPanel` | `SeatLayerPickerAccessPanel` | Both | The buyer's access ended or is not to be had |
| `bookedOverlay` | `SeatLayerPickerBookedOverlay` | Both | The order is booked, unless `showBookedOverlay` is false |
| `toast` | `SeatLayerPickerToastBand` | Both | Always. Wrap it or take it away: its words are not handed over |

"Wide" is the layout with the side panel, as on an iPad, and "phone" the one with
the cart at the foot of the map. `SeatLayerPickerOptions(layout:)` sets one. The
flags in the table belong to `SeatLayerPickerChromeOptions`.

### Load the map again from a view of your own

An error view, an access panel or a panel for a paused event needs a button that
does something. `SeatLayerPickerController` has the calls:

- `retry()` loads the map again. It works in the ready-made picker and in your
  own layout around `SeatLayerPickerMap` or `SeatLayerPickerMapView`. Two quick
  presses load it once. The new page asks again for the hold the buyer had.
- `refreshAccess()` asks your `buyerAccessTokenProvider` for a new token and
  keeps the page. It returns false when the page cannot do that: call `retry()`
  then.
- `accessPanelReason` says why the access panel stands, and is nil once access is
  back.

```swift
builders.error = { context in
    AnyView(
        VStack {
            Text("The map did not load.")
            Button("Try again") { context.controller.retry() }
        }
    )
}
builders.accessPanel = { context in
    AnyView(
        VStack {
            Text("Your access has ended.")
            Button("Go on") {
                Task {
                    let refreshed = (try? await context.controller.refreshAccess()) ?? false
                    if !refreshed { context.controller.retry() }
                }
            }
        }
    )
}
```

In a layout of your own, `SeatLayerPickerErrorView()` and
`SeatLayerPickerAccessPanel()` make these calls by themselves.

`SeatLayerPickerTestModeIndicator` is a truth component and intentionally is not
a builder point. The ready picker always owns its placement. A custom
composition must include the test indicator in its own chrome.

## Strings and themes

`SeatLayerPickerStrings` resolves an exact BCP-47 locale, then its base
language, then English. It ships the same 43 canonical locale dictionaries as
Flutter and React Native. Host overrides are keyed by `SeatLayerPickerStringKey`:

```swift
let strings = SeatLayerPickerStrings(
    overrides: [
        .continueWord: "Review order"
    ],
    localeIdentifier: "fr-FR"
)
```

The small set of iOS-only accessibility and disclosure keys currently uses
host-overridable English fallback text when the canonical shared catalog has
no translation. This exception is explicit and does not alter the 43-locale
source lock.

`SeatLayerPickerTheme` controls semantic native roles. Its nested
`SeatLayerPickerMapTheme` exposes only the approved renderer background, row
label, text, and selection roles. `auto`, `light`, and `dark` are supported.

`SeatLayerPickerChromeOptions` contains the default-part visibility gates.
`overview`, `zoom`, and `colorblind` remain Boolean master gates for source
compatibility. Compact layouts place these actions in their native sheets by
default; `phoneOverview`, `phoneZoom`, and `phoneColorblind` opt an enabled
master action into direct map chrome. `sectionNavigator`, off by default, lists
the venue's sections in the wide layout's side panel; the list is drawn all the
same for a `sectionNavigator` builder and while VoiceOver is on. Layout remains `adaptive`, `phone`, or
`wide` through `SeatLayerPickerLayoutMode`.

The picker draws no "Powered by SeatLayer" line, on any plan. The `attribution`
Boolean and `SeatLayerPickerAttribution` are kept so that your app still builds,
and do nothing.

## State ownership

- `SeatLayerPickerSnapshot` is immutable runtime truth. Only strictly higher
  revisions from the active session are accepted.
- `SeatLayerPickerController` owns the runtime session and serialized typed
  commands.
- `SeatLayerPickerPresentationModel` owns local unanswered confirmation,
  exclusive prompt, expanded-cart, action-error, back, and checkout-flight
  state.
- The newest unanswered seat is excluded from the confirmed cart. Confirming
  it is local because runtime selection already contains it; cancelling sends
  one exact-label deselection. For a whole suite one answer is for all of its
  seats, and none of its lines is in the confirmed cart before it.
- Back consumes exactly one native layer at a time: exclusive prompt, the form
  of a suite on request, its card, expanded cart, pending confirmation, focused
  section, immersive venue, then host close. Inside the runtime-owned immersive
  venue it resolves panorama → target → 3D overview → map; the original pending
  decision remains unanswered and returns after the map step.

## Layout and accessibility

Give the map a fixed-height or full-screen container and do not wrap it in a
scroll view. The map owns pan and pinch. Native chrome reports its visible
insets to capable runtimes so seats are not framed below controls. Controls
have independent accessibility elements, at least 44-point iOS hit targets,
localized labels, Dynamic Type, and native focus/VoiceOver behavior.

With VoiceOver on, every section, standing area and free seat of the map is a
button and every row a heading, so a buyer can choose a seat by touch or by
swiping. It needs a page with `screen-reader-map-v1`
(`controller.supportsScreenReader`). On an earlier one the map is one element
that names the venue, and the sections are listed beside it on a wide screen.
`SeatLayerPickerMap` and `SeatLayerPickerMapView` tell the page about VoiceOver
themselves; leave the map view's `isAccessibilityElement` at false.

Runtime-authored access groups and counts are shown only when the complete
`access-needs-v1` capability and command legs exist. Accessibility, limited
view, and colorblind-safe mutations remain independent; applying one family
never clears another. Reduce Motion removes generated motion and selection
flight, Reduce Transparency makes material surfaces opaque, and immersive
status-bar foreground remains legible.

## Transferable prewarm and load traces

Prewarm the immutable page before navigation, then create the picker normally:

```swift
Task { try await SeatLayerPicker.prewarm() }

// Later: consumes the matching host once.
let picker = SeatLayerPickerViewController(
    configuration: configuration,
    callbacks: SeatLayerPickerCallbacks(
        onChartLoad: { load in
            metrics.record(tapToReadyMs: load.tapToReadyMs, trace: load.trace)
        }
    ),
    onCheckout: checkout
)
```

UIKit-only hosts can call `SeatLayerPickerPrewarming.prewarm()` and inspect
`SeatLayerPickerPrewarming.status`. The default TTL is 30 seconds; call
`cancelPrewarm()` when an anticipated journey is abandoned.

Prewarm loads only the pinned page in a nonpersistent `WKWebView`. It stores no
event configuration, bearer, token provider, controller, selection, or hold.
Only a matching page URL can consume it, consumption happens once, and expiry,
cancellation, memory pressure, or termination releases it. Event configuration
and any credentials are supplied in memory only after the host belongs to the
real picker.

`onChartLoad` fires only when the runtime advertises both
`chart-load-trace-v1` and `telemetry.chartLoad`. The typed trace keeps unknown
additive fields in `raw`, merges native tap-to-ready timing, and is not logged
or transmitted by the SDK.

Continue with [security and hold ownership](native-picker-security.md) before
connecting checkout.
