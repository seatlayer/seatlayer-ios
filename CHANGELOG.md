# Changelog

## 1.0.0

The picker looks and works as in 0.10, and from here on an update of 1.x builds without a
change in your app: [what 1.x promises](README.md#what-1x-promises). Few apps have a line
to change: [moving from 0.x to 1.0](README.md#moving-from-0x-to-10).

**The map: 1.7.19 to 1.8.0**

**Changed**

- **The picker's commands have the names of the other SDKs:** `removeObject(_:)`,
  `setGeneralAdmissionQuantity(areaId:quantity:tierId:ttlMs:)`, `setLimitedViewHidden(_:)`,
  `set3DNavigationMode(_:)`, `setMapInteractionEnabled(_:)` and
  `rejectCheckoutHandoff(_:)`. `dock` of the chrome options is `showDockBar`. The old names
  work until 2.0.

**Removed**

- `SeatLayerPickerAttribution`, `attribution`, `phoneZoom` and `phoneFit` of the chrome
  options, and `compact` of three parts that look the same on every width.
- The token lists such as `SeatLayerPickerSizeTokens`, and helpers that measure, move and
  word the ready-made parts, are not public any more.

**Fixed**

- **The cart opens and closes as one sheet.** It was cut away at the press, and the ground
  of the bar sank below its words and came back. The map's buttons ride on the sheet now.
- **The checkout button stays while a ticket leaves the cart.** It turned grey for up to
  two seconds. A press on it goes after the ticket on its way out.
- **"Securing your seats" stands on the button only at checkout.** It came for a moment
  when a table was added or a ticket taken out.
- **The word on the pressed button changes at once.** "Added" faded in over "Add seat", and
  neither could be read.
- **The view from a seat in 3D looks at the part above the card.** What the buyer wants to
  see stood behind it.
- **A press on a section shows no seat's name first.** The name of the seat under the
  finger stood there for a moment.
- **A turned tablet keeps the seat of an open card in sight.**
- **The whole venue stays in the 3D picture** when the buyer presses a stand, a price or a
  ticket.
- **A Season or a run on a phone:** the number of tickets in the cart is never cut, and a
  long date fits on its button.

## 0.10.0

**The map: 1.7.16 to 1.7.19**

**Added**

- **Choose from a list.** With a map page that names `seat-list-v1` the Map | 3D control
  has a third part, List: the sections, the rows of the one that is open, and a button for
  every free seat. It is for a buyer who knows the row already, and for one who gets on
  better with a list than with a map. The seat card, the filters and the cart are the ones
  of the map, and VoiceOver goes into the list. In your own layout:
  `setBuyerView("list")`, `supportsSeatList` and `snapshot.map.isList`.
- **`initialBuyerView: .list` opens the picker in the list,** with a map page that
  names `first-view-list-v1`. An older page opens on the map.
- **`enableList: false` in `SeatLayerPickerOptions` takes the list out,** for a picker
  with only the map and 3D.
- **3D opens at once from the map.** The venue is drawn behind the map while the buyer
  looks at it, and again when they come back to the app.
- **A Season or a run opens with the seat card of any event:** the view from the seat, the
  price for the dates chosen, the ticket types and seats together. The dates open in the
  card, and a press on one leaves it out.
- **A very large hall opens sooner in a Season or a run.**
- **`open3DFromSeats: 500` opens a large hall in 3D,** where the chart's author left
  "Opens in" on Automatic, with a map page that names `first-view-by-size-v1`. A smaller
  hall opens in the map, as every such chart did.
- **`leaveSlow3D: true` leaves 3D where the device draws it too slowly,** with a map page
  that names `leave-slow-3d-v1`. A picker that opened in 3D goes back to the map and a
  message says why. A buyer who pressed 3D, or chose a seat in it, stays.
- **`SeatLayerConfiguration(unselectableAsUnavailable: true)` shows the seats left out of
  `selectableObjects` as unavailable,** on the map, in 3D and in the list, with a map page
  that names `unselectable-unavailable-v1`. They looked free, and a press on one did
  nothing.

**Improved**

- **The cart takes much less room.** The seats of one row share a card: "215 · Row 28"
  and "4 × €80" once, and each seat as its number with a × of its own. Seats with
  different prices stand beside theirs, and seats with a note or a view to open are
  listed one under the other. A ticket alone in its row is one line instead of two. The
  line under the total says a shared row once as well: "215 · Row 28 · 5, 6, 10".
- **A ticket added after the seats were held looks like one.** Its outline is dashed, and
  the button says "Secure 2 more & checkout" for as many as the page says are not held.
  Where your app has the hold, only the seats on it have the lock, and the new ones can
  be swiped out of the cart again. It needs a map page that names `cart-line-held-v1`. In
  your own cart: `held` on a cart line.
- **Standing tickets have the seat card.** It says what the place is and costs, and how
  many tickets are left, and the button carries the number and the total: "Add 2 tickets ·
  €50". An area that is sold to one party asks for its guests. The words come from the
  page: `displayLabel`, `displayType` and `entrance` of `GAArea`.
- **A table that is sold as one has the whole seat card,** with the view from it. "Guests"
  asks how many come, "2 to 6 at this table", the price is the one of them all, and the
  button says "Add table for 4". A table sold whole says that nobody else sits there.
- **The guests of a table can be changed in the cart.** "Table V6 · 4 guests · Change"
  opens the card again, with "Keep 4 guests", "Change to 5 guests" and "Remove table"; a
  second press on the table does the same. In a cart of your own,
  `SeatLayerPickerCartList(changesGuests: true)` puts "Change" there where
  `SeatLayerConfirmCard` stands too.
- **The map goes with the card of a table,** with a map page that names `table-card-v1`.
  As many chairs are marked as guests come, a table at the edge of the screen comes into
  sight as a whole, and on a wide screen the card leaves its chairs free. For a card of
  your own: `setSelectionFocus(table.id, count: guests)`, and `screenSize` of the table.
- **`SeatLayerConfirmCard` asks about a table of any size.** A layout of your own needs no
  `SeatLayerPickerTablePrompt` beside it, and where that is up, the card leaves the table
  to it. Where your layout asks for the guests in a way of its own, write
  `SeatLayerConfirmCard(asksForGuests: false)`. The ready-made picker uses the prompt
  where you replace the seat card or give a `tablePrompt`.
- **Standing tickets that are the same are one line in the cart:** "Dance Floor · 2
  tickets · Standard €50", with one × that takes them off together. With a map page that
  names `cart-lines-remove-v1` they leave with one command. The list after the booking
  says "Dance Floor × 3". In your own cart: `controller.removeCartLines(…)`.
- **`SeatLayerPicker.prewarm(configuration:)` prepares the picker of one event.** With a
  map page that names `page-prepare-v1` the event's map is there before the buyer opens
  it. Without a configuration it prepares the page alone, as before.
- **The map comes sooner,** with a map page that names `page-prepare-v1`. It asks for the
  event while it loads, not after it.
- **Seven measures of the old cart card are deprecated,** and keep their values:
  `cartCardLineGap`, `cartNameLineHeight` and `cartFactLineHeight` of
  `SeatLayerPickerSizeTokens`, and `cartCardName`, `cartCardPosition`, `cartCardValue` and
  `cartCardAmount` of `SeatLayerPickerTypeTokens`.

**Changed**

- **The map stays in sight while sales are closed.** A card about closed sales stood in
  the middle of it, and a press on the map did nothing. The buyer can look around now,
  and the cart says why nothing can be bought, the side panel of an iPad too. The part
  `empty` is asked for a sold-out event only.

**Fixed**

- **Under the total a table is "Table 7".** It said "7", which reads like a row or a
  seat. The cart named it right already.
- **A step back in 3D closes the seat card first,** before it leaves the 3D view.
- **On a tablet a small hall can be zoomed out again.** `−` stayed off after `+` until a
  card was opened and closed.
- **On an iPad the ticket is seen flying to the cart.** It went behind the side panel.
- **On an iPad the test mode sign stands beside the way back out of a section,** no
  longer on it.
- **The sheet with the accessibility and colour options has one colour down to its
  foot.** A grey strip stood under the last row.
- **The outline of a venue that stands while the map loads is drawn cleanly.** Slanting
  lines tied its rows together, and the light that passed over them wiped them out.
- **An event whose sales closed long ago no longer says that they have just closed.**
  The header says why, as in the other SDKs.
- **A seat nobody has is "available" in English, never "free".** "Free" is the word for
  a price of 0. It stood beside the kinds of seat in the accessibility list, and in the
  words after a hold has ended.
- **The number of seats in the accessibility list is never cut.** Longer words, Greek
  ones for example, take their room from the name beside them, and in large type the
  number stands under the name.
- **The picker says why tickets can not be bought.** An event that has not opened yet
  reads "Sales haven't opened yet", one whose online sales are over "Online sales have
  closed" with the box office where it sells on, and a past one "This event has ended"
  with its date. All three read as an event whose sales had closed. It needs a map page
  that sends `event.salesState`; an older page keeps the words it had. New:
  `SeatLayerPickerEventDetails.salesState` and `venueSelling`, and `salesState` of
  `SeatLayerPickerCheckoutCtaInput`.
- "Find seats together" is not drawn while sales are closed.
- Long words about closed sales leave the event's name its half of the header.
- **While sales are closed a press on the map is given back,** and a message says why. The
  seat went into a cart that could not be paid. In a layout of your own the press is given
  back without a message.
- **A standing area with nothing for this order opens no card.** A message says that it is
  sold out, or that the order is full.
- **Two tickets taken out quickly both go.** The second one stayed, with an error.
- **A second press on a ticket that no card asked about offers to take it out,** with
  `confirmSelection: false` and after your app's checkout. The card asked to add it.
- **A seat card that can't take its ticket out says why.** It stayed open without a word.
- **A chair of table 5 says "Table 5, seat 3".** The seat card said "Row 5", and the cart
  left the number of the chair out.
- **A cart card says the seat's number in a section of the same name.** Seat 6 in section
  6 stood there with its row only.
- **A ticket that leaves the cart closes its place.** The cards under it jumped up. A
  swiped card goes on out at the finger's speed, is asked for at once, and comes back
  if its ticket stays.
- **The card of a table that is sold whole says what all of its guests cost.** It gave
  the price of one guest, and the cart then the whole amount. The price of one stands
  over it.
- **The close button closes the picker, at once and from everywhere.** It took one step
  back instead, out of the section or the open cart, and in a venue without zones or
  while the map was loading it did nothing at all. If your app counted on the step
  back, it will notice this. `handleBack()` goes one step at a time as before, and
  closes in such a venue too.
- **A picker prepared with `prewarm()` opens after a longer wait too.** The prepared page
  gives up after ten seconds, so a buyer who read the event screen for longer got an
  error instead of the map. Such a page is loaded again now, from the cache.
- **A message on a phone's map stands over the level button.** It covered the
  button's words.
- **The test badge never runs into the Map | 3D control.** On a very narrow phone with
  large text it goes under the control.
- **The cart's number answers the ticket as it lands.** It grew half a second later.
- **The growing number stays clear of the button.** A long amount grew into it.
- **The ticket springs into the cart.** It stood still there, faint, for a third of a
  second before the number answered. It flies straight now, goes a little past the cart
  and comes back, as in the other SDKs.
- **In 3D the pressed seat stays in view over its card,** with a map page that names
  `seat-over-card-3d-v1`. A seat low in the view was covered by its own card. For a
  card of your own there is `seatOverCard3D(_:covered:)` with `supportsSeatOverCard3D`.
  It is so again when the buyer comes back from the view of a seat.
- **A long connection message in 3D stands under "Back to venue".** It covered the
  button's words.
- **"Back to venue" is one press while a seat card is open.** The first press closed the
  card and gave the seat back. Now it goes back, and the card stays.
- **A long name on a button in 3D takes a second line.** "360°-Ansicht des
  Veranstaltungsorts" was cut.
- **An offer stands beside the name of its ticket type,** as in the other SDKs. It took
  a line of its own, also where there was room.
- **A picker that opens in 3D shows no flat map first.** The venue is built beside the map,
  and its picture stays until 3D stands. The page
  opens in the app's colours, so it builds 3D once.
- **A Season lists only the ticket types it sells.** The others stood there without a use.
- **A hold whose answer never came is asked for again,** and the buyer keeps the seats they
  had when other seats are taken instead.
- **"Look around" and "Add table for 2" stand beside each other wherever both fit.** On a
  tablet they stood under one another, and the higher card covered chairs of its own table.
- **A press right after a card has closed counts.** The map took none for half a second,
  so a buyer who closed one seat and pressed the next had to press again.
- **A curved block carries its name in its middle.**
- **The thin lines over a ticket's notes and between the filters are as clear as every
  other line.** They could hardly be seen.

## 0.9.0

**The map: 1.7.14 to 1.7.16**

**Added**

- **A new seat card.** It opens with the view from the seat, edge to edge, and
  then says "Row D, seat 3" with its section, its category and its price. A
  photograph of the venue comes first; without one the page draws the view, on the
  map too with a page that names `seat-still-map-v1`. Before, a buyer saw a small
  picture at best, and had to fly to a seat in 3D and back to know what it sees.
  The card closes by its cross, by a press beside it or by a push down. A seat
  without a view has the same card without the picture.
- **Seats together.** With a page that names `seats-together-v1` the card has a
  count: a buyer who wants three seats presses plus twice, sees the free seats
  beside theirs light up on the map, and adds all three with one press. The card
  says which seats they are and what they cost, and one ticket type counts for all
  of them. The light on the map covers all the seats asked about. Nothing is in the
  cart until the press on "Add".
- **Seats that their holders sell on.** With map 1.7.15 a resale seat has two
  arrows on the map, and the card and the cart say "Resale". Seats that one holder
  sells together are one question on the card, with their names, their price and
  "Add 2 seats", and one press in the cart takes them all out.
  `SelectedSeat.resale` names the seats that go together, and `whole` on
  `snapshot.together` says that there is no other number of them.
- **Where the seat is:** the card says that a seat is on the aisle, which entrance
  leads to it, and how many sides of a booth are open, where the page knows it.
- **`SeatLayerPickerOptions(seatCard: SeatLayerSeatCardOptions(...))`** says what
  the card shows (the view, the price, the category, seats together, the entrance)
  and adds one or two lines of your own about a seat.
- **For your own card:** `SeatLayerPickerController.seatStill(_:width:)` answers
  the view from a seat as a JPEG, with `supportsSeatStill` for 3D and
  `supportsSeatStillOnMap` for the map. `setSelectionFocus(_:count:)` asks for
  seats beside each other, and `snapshot.together` (`SeatLayerSeatsTogether`)
  names them. `SeatLayerSeatNoteTone` has a new case, `place`, so a `switch` over
  it needs one more branch.

**Improved**

- **3D opens sooner.** With a page that names `prepare-3d-v1` the venue is built
  while the buyer looks at the map, and a press on 3D only draws it.
  `SeatLayerPickerOptions(prepare3D: false)` waits for the press.
- **The whole venue stands clear of the map's buttons** where there is room above
  them, as on the web, and is as large as before. Your own layout can say what its
  buttons cover with `SeatLayerPickerViewportInsets.corner`.
- **An open seat card stands still.** The light that crossed "Add seat" and the
  breath after it are gone, so a card that waits for an answer costs no drawing.
  `SeatLayerPickerMotionDurationTokens.invite…` went with them, and so did the
  size, type and opacity tokens that only the old card used.

**Fixed**

- **The ticket types on the seat card cost what the cart says.** While an offer ran,
  the card listed each type at its price before the offer, and the cart had the
  price to pay. With map 1.7.16 both say the price to pay, and so does a standing
  area.
- **The pressed seat stays in view with a ticket in the cart.** After the first
  ticket the map did not move up any more when a card opened, so a seat in the
  lower half of the map lay behind its own card, without its light.
- **The ticket that flies into the cart can be seen.** It was almost
  see-through all the way. It now leaves the card and lands on the number of
  tickets, on a phone and in the wide layout.
- **"Test mode" stands clear of "Back to venue" in 3D,** on the line of the
  Map | 3D control as on the map.
- **Colour-blind-safe colours in 3D.** The venue in 3D takes the ticket colours of
  the map when the setting is on.
- **The whole venue is as large as the map lets it be.** The picker kept 56 points
  free at each side of the map for the buttons in its corner, so a hall was drawn
  at two thirds of its size, a stadium at half, and many section names had no
  room. The buttons now stand over the corner, as on the web.
- **The venue's own photographs show on the seat card.** `SeatLayerPicker` never
  asked for them: only an app that added `.seatLayerBuyerAssets(for:)` itself saw
  them. The picker binds them now, with the buyer's access token on a private
  event. A transport the app has bound above the picker stays. A layout of your own
  in `SeatLayerPickerScope` still adds `.seatLayerBuyerAssets(for: configuration)`,
  and the README says so.
- **VoiceOver reads the short messages over the map,** such as "Seat D-14
  was just taken by another buyer" or that no more seats can be chosen. Before,
  only a buyer who saw the screen learned of them.

## 0.8.0

**The map: 1.7.9 to 1.7.14**

Views load `https://cdn.seatlayer.io/seatlayer-js@1.7.14/mobile.html`.

- **3D says as much as the map.** A zone has its name and what it starts at, a
  row with room its letter, and every free chair its number up close. Areas,
  stages, gates and signs are named, and free accessible places are marked
  from the first view on.
- **3D moves with less work.** While the hall moves, only the chairs in the
  picture are drawn, and of a far chair only the sides that face the eye. On a
  slow phone the light is filtered in a cheaper way.
- **3D stands on the ground its map has.** A light map has a light hall and a
  dark one a dark hall, also when the theme changes while 3D is open. Before, 3D
  did not follow the colours of the app.
- **A taken seat in 3D** is folded and dark grey, and a free one stands open in
  the full colour of its ticket. A seat somebody else takes while the buyer
  looks gets the ring it has on the map.
- **A press in 3D** takes a booth anywhere on it, and a whole suite on its room.
  A press while the camera flies to a seat is not lost.
- **On the map** a tap beside a block opens it, and a phone turned on its side
  and back shows the part it showed before.
- **"Find best seats"** offers only the zones the event sells from, and a
  balcony right over the stalls too. It looks for the needs the buyer chose
  under accessibility, and gives wheelchair spaces and companion seats to others
  last.
- **The page's advice reaches the buyer** as a short message: that the seats
  found include a wheelchair space nobody asked for, that some seats are no
  longer theirs, or that a companion ticket needs the place beside it. Before,
  the picker showed none of them.
- **Sports fields and race tracks** are drawn on the map and in 3D, with the
  names of their stands.
- **Sofas for two** are drawn as such, and the chairs at a rectangular table
  face the table.
- **The price of a buyer's private channel** shows before the hold too, not only
  after it.
- **A hold whose answer breaks off on the way** counts as a lost connection, not
  as a refusal, so a buyer no longer meets their own seats as taken. A seat
  given back without an answer is remembered.

**Added**

- **Ticket offers,** with a page that names `ticket-offer-v1`. While an early
  bird or another offer runs, a banner says its name, its price, how many
  tickets are left and the time left. It stands over the prices beside the map,
  and at the top of the phone's open cart. A price on offer has the offer's
  mark, and the price before it is struck through beside it: in the price chips
  and in the price list. A ticket type on offer says so on the seat card, and a
  ticket in the cart has the mark. All words come from the page, in its
  language. Before, only the new price was shown.
- **For your own layout with an offer:** `SeatLayerPickerOfferBanner`,
  `SeatLayerPickerSnapshot.offer` (`SeatLayerTicketOffer`), `priceOffer(of:)`,
  and `SeatLayerPickerCategory.onOffer` and `CategoryTier.onOffer`
  (`SeatLayerPriceOffer`).
- **A price of 0 reads "Free",** in the prices, on the seat card, in the ticket
  types and in the cart. Where everything is free the prices name the categories
  only, under "Seat categories". An app with its own price formatter still writes 0
  itself. The words are `SeatLayerPickerStringKey.free` and `seatCategories`.
- **The picker opens in 3D where the chart says so,** with a page that names
  `first-view-v1`. A chart whose author chose "Opens in 3D" always opened on the
  map in an app. `SeatLayerPickerOptions(initialBuyerView:)` takes `.chart` (the
  default), `.map` or `.venue3D`.
- **Levels and zones inside 3D,** with a page that names `venue-3d-places-v1`.
  The level button stands over the 3D view too, says "Levels & zones" and lists
  both, each zone with what it starts at. A choice flies there. The accessibility
  button and the zoom buttons keep their places from the map, in place of the
  row at the foot of the 3D view, and the accessibility and price filters work in
  3D. Before, a buyer had to go back to the map for any of them.
- **For your own layout in 3D:** `snapshot.map.view3DPlaces`
  (`SeatLayerPickerVenuePlaces`), and `showsSceneControls` on `SeatLayerVenue3D`
  to leave out its own zoom buttons.
- **Choosing seats with VoiceOver,** with a page that names
  `screen-reader-map-v1`. Every section, standing area and free seat of the map is
  a button inside it, and every row a heading: "Row A, Seat 12, Standard, €45,
  Wheelchair space". A press opens the section or the seat card, and afterwards
  the reader is back on the seat. With an earlier page, and in 3D, the map is one
  element that names the venue. Before, VoiceOver found nothing there, and a buyer
  who does not see the map could only take the best seats.
  For a map view of your own: `SeatLayerPickerController.supportsScreenReader`
  and `setScreenReaderEnabled(_:)`.
- **`controller.retry()` loads the map again,** for the button of your own error
  view, access panel or paused panel. It works in the ready-made picker and in
  your own layout with `SeatLayerPickerMap`. One press loads the page once.
  `controller.accessPanelReason` says why the access panel stands.
  `SeatLayerPickerErrorView()` needs no argument any more, and
  `SeatLayerPickerAccessPanel()` in your own layout has a button that works.
- **Asking for a suite without a price,** with a page that names `suite-ask-v1`.
  An organizer can sell a suite on request. A press on one opens a card with its
  guests, where it is, what comes with it and "Price on request", and a form for
  a name, an email address, a phone number and a message. The organizer answers by
  email. Before, such a press did nothing.
  `SeatLayerPickerOptions(suiteRequests: false)` switches it off.
- **For your own layout with such a suite:**
  `SeatLayerPickerOptions(suiteRequests: true)`, the view
  `SeatLayerSuiteRequestCard`, and `SeatLayerPickerController.suiteRequest`
  (`SeatLayerPickerSuiteRequest`), `sendSuiteRequest(name:email:phone:message:)`
  and `dismissSuiteRequest()`. `SeatLayerPickerBuilders.suiteRequest` replaces the
  card in the ready-made layout.
- **Prices as the web picker lists them,** with a page that names
  `category-prices-v1`. A category's price now covers the seats that have a price
  of their own, private channels and whole suites, and follows what is still on
  sale. The list beside the map prints both ends, "€30–€40"; a chip keeps "€30+".
  Whole suites have a line of their own where single seats of their category sell
  too, and read "On request" while buyers ask the organizer. For your own layout:
  `SeatLayerPickerCategory.wholeSuites` (`SeatLayerCategorySuites`) and `hasPrice`.
  Two chips of `SeatLayerPickerLegendModel` can now have one `categoryKey`; their
  `id` tells them apart.
- **The venue's own blocks while the map loads,** with a page that names
  `venue-sketch-v1`. The loading picture was the same for every venue. Now it
  gives way to this venue's blocks, in the place the map will take, a second or
  more before a large map is there. A loading picture of your own
  (`SeatLayerPickerBuilders.loading`) stays as it is. For your own layout:
  `SeatLayerPickerMap(showVenueWhileLoading: true)` and
  `SeatLayerPickerController.venueShown`.

**Fixed**

- A long price in large text goes under its name in the price list beside the
  map. It pushed the name off the row.
- **`onChartLoad` has its `hostMs`.** It was nil, with `bootMs`, `documentMs`
  and `handshakeMs`, when the page measured a fraction, for example 804.9. They
  are rounded.
- **Every builder of `SeatLayerPickerBuilders` is used now.** No slot is new.
  - `error` did nothing. Your own error view now stands for a page and for a venue
    that did not load, on phones and tablets.
  - `loading` was called only for the last moment. It is now called from the start
    until the map has its place, and your view stays the same one, so its motion
    does not start again.
  - `holdLapse` did nothing on a tablet. The side panel now draws yours.
  - `accessPanel` was called all the time, so a view of your own covered the map
    from the start. It is now called only while the buyer's access has ended or is
    not to be had. If yours waits for the event itself, read
    `controller.accessPanelReason` in its place.
  - `holdLapse` and `actionError` are called only while there is a lapse or an
    error.
  - The guide lists every part with its layout and when it stands.
- A tablet says in the side panel that a hold ran out and offers the seats back,
  as a phone does. It showed a short message only.
- **"Try again" works for a venue that did not load.** The error stood there, but
  the button took no press.
- The access panel leaves once `controller.refreshAccess()` has renewed the
  access.
- **The venue stands in the middle of an iPad's map.** The side panel's width was
  counted twice, so the venue was drawn small and far to the left.

## 0.7.0

**The map: 1.2.0 to 1.7.9**

Views load `https://cdn.seatlayer.io/seatlayer-js@1.7.9/mobile.html`.

- **The 3D view looks closer to the real place.** Open-air venues have a lower
  sun and shade, tall stands have a roof you see from below, grass is mown in
  bands, and courts, ice and tracks have their own surface. A chart with a brand
  colour, a logo or a name shows them on the boards. The colourblind-safe
  colours reach the stands in 3D too.
- **A venue whose levels lie around one another opens on all of them.** It
  opened on its lowest level. Levels drawn one above the other still open on the
  lowest.
- **An area that is not for sale** reads "SOLD OUT" on the map, and a free
  standing place reads "Free".
- **A busy hold tries again by itself,** for up to 30 seconds. The seats stay in
  the cart.
- **Exact totals.** 19.99 + 12.50 is 32.49, never 32.489999999999995.
- **A Season opens on its packages:** one card for each, with its dates and its
  lowest price. One press opens its seats.
- **A run shows its dates above the map,** each with "Available", "Selling fast"
  or "Sold out". With a date open, one tap on a free seat puts it in the cart
  for that date.
- **Runs and Seasons follow other buyers live.** A seat someone else takes turns
  grey in about half a second, not up to 5 seconds, on up to 8 dates. Their hold
  clocks count on SeatLayer's time, so a phone with a wrong clock shows the
  right time left.
- A Season or a run with one date no longer speaks of every date: the lines that
  say the same seats are held for every date, or count the dates, are hidden.

**No "Powered by SeatLayer"**

- The line is gone from the iPad's side panel and the iPhone's map, on every
  plan. `SeatLayerPickerAttribution` is deprecated and draws nothing, and the
  `attribution` option has no effect. Remove them from your app when it suits
  you.
- On an iPhone the controls at the foot of the 3D venue and of the view from a
  seat stand 22 points lower, in the room the line had.

**A calmer seat card**

- The seat card is one compact card. It says "Stalls D · Row D · Seat 6" after
  a dot in the category's colour, with the price at the end and the category
  small under it. Then come the notes and the ticket types, and one row with a
  square to close the card, "See it in 3D" and "Add seat". The three labelled
  cells and the band in the category's colour are gone.
- The button that closes the card shows a cross. VoiceOver still calls it
  Cancel.
- A long section name wraps and keeps the row and the seat together on a line of
  their own. Ticket types each say their own price, so the first line leaves it
  to them. The card that asks to remove a seat has a bin on its button.
- The veil behind the card is lighter, and the card's shadow is softer.
- On an iPad the card stands beside its seat and never covers it. The map keeps
  its colours behind it, and the side panel stays as it is. A press beside the
  card gives the seat back, as on an iPhone. A second tap on a seat in the cart
  asks to remove it there too, where nothing came before.

**The iPad's side panel names every price**

- The panel opens with "Ticket prices": one row per category with its colour, its
  name and its price. A press shows only that category on the map, and a second
  press shows everything again. The row of prices across the top of the map is
  gone on an iPad, so the map starts right under the header. The iPhone keeps it.
- Under "Your seats" stands the best-seats card, and the tickets once there are
  any: the card is there while the cart is empty, as on an iPhone. The foot of
  the panel always has the number of tickets, the total and the button, with an
  empty cart too, so the button never moves.
- While the event loads the panel shows its own shape in grey bars.
- The header's second line says when and where, where the page sends the date.
- The panel is 360 points wide, and was 320.
- The list of sections is no longer in the panel by default, because the map is
  the way to a section. `SeatLayerPickerChromeOptions(sectionNavigator: true)`
  puts it back. It is there with your own `sectionNavigator` builder and while
  VoiceOver is on, as before.
- For your own screen: `SeatLayerPickerPriceList` is this list. Your own `legend`
  builder is drawn in its place in the panel. Your own `checkoutBar` builder is
  now drawn on an iPad with an empty cart too, under the line with the total.

**Cart lines that say the whole place**

- The first line is the category's dot and the section's name. Under it stand
  "Row D · Seat 6", the price and the ×, so the seat number is never cut. A
  table, a whole suite and a standing area have the same two lines. A ticket
  type that the buyer chose ends the line.

**Lighter buttons on the map**

- The round buttons and the Map | 3D control are white, or raised dark on a dark
  map, with a soft shadow and no dark outline. The buttons are 40 across, and a
  button with nothing to do is faded as a whole. With Increase Contrast on, the
  outline is there in the text colour.
- The button for the whole venue shows the corners of a frame.
- The half of the Map | 3D control that is on, and the level that is shown, are
  in the full accent colour. They looked switched off before.

**One small level button on an iPhone**

- A venue with levels has a button in the map's lower corner with the name of
  the level, and a press opens the list. The strip across the top of the map is
  gone, so the venue has that room. On an iPad the strip stands in the side
  panel.
- The view of every level at once is now called "All levels", in every language.
- For your own screen: `SeatLayerPickerChromeOptions(floorStrip: true)` puts the
  strip back on the iPhone's map, and `floorStrip: false` gives the iPad the
  button too. `showsFloorStrip(wide:)` says which one a layout draws. Your own
  `floorStrip` builder is drawn as before, with the button beside it.
  `SeatLayerPickerFloorSelector` in your own layout is this button, and opens
  the system's menu.

**The picker keeps its light or dark look in 3D**

- The prices and the status bar turned dark in the 3D venue. They now stay as
  they are over the map. Only the scene's own controls, the test badge, the
  connection status and the short messages are dark there.
- The Map | 3D control stands over the 3D venue too, so there is always a way
  back to the map.
- The scene's controls at its foot make room for a seat card.
- The scene keeps its colours behind the questions about a standing area and a
  table's guests.

**Nothing cut in large text**

- At a large text size the prices and the tickets in the iPad's side panel
  scroll together, because the tickets had no room left. The checkout and
  best-seats buttons there show all their words on two lines.
- The two buttons under the question about a standing area or a table stand one
  over the other where a long word would break in the middle.
- A seat card that is too short for all its ticket types fades at the end of the
  list, and its first line has the price of the chosen type.
- A long place breaks between two facts, so "Seat" and its number stay together.
- The names in the list of levels take a second line and are never cut.
- The 3D view's caption always shows the whole seat, in the words of the seat
  card. The buttons at the foot of the scene stay on a narrow iPhone's screen.

**Easier to read and to hear**

- A pale or a very dark accent colour is mixed with the text colour where it
  marks the chosen ticket type, level or price, or a button on the map that is
  on. The buttons in your accent colour stay as they are.
- The veil behind a seat card or a question ends at the iPhone's cart row. It
  covered the row and not the strip under it, so the two had different colours.
- On an iPad the seat card stands at the side of its seat where the map has too
  little room over and under it. It could cover the seat.
- VoiceOver reads the side panel after the map, and a card over the map is no
  longer heard between two parts of the panel. "Ticket prices", "Your seats" and
  the event's name are headings. A ticket type is announced as a button.
- Places without a number are no longer called "free entry" in 17 languages,
  where the words said that the tickets cost nothing. In Italian they read "Posti
  non numerati".
- Hungarian speaks to the buyer formally, in the picker as on the map.
- In Arabic, Hebrew and Persian the seat card names the section first, then the
  row and the seat, also where the section's name is in Latin letters. The line
  ran the other way.

**A waiting line for a big on-sale**

- On an event with a waiting line, the checkout button says where the buyer
  stands ("320 ahead of you") and fills as they come closer. Before the opening
  it counts down, and a note above the cart says when tickets go on sale. When
  it is the buyer's turn, the header shows how long the turn lasts. A buyer who
  left the line can join it again with the same button.
- While the line speaks, the picker no longer says that sales are closed for an
  event that has not opened yet.
- The page's short messages ("It's your turn") are shown on the map.
- For your own screen: `controller.waitingLine` and `controller.line` (`button`,
  `note`, `turn`), `controller.joinLine()`, `controller.supportsWaitingLine`,
  `controller.joiningLine` and `controller.notices`.

**Whole suites**

- A section that is sold as one suite is now one thing in the picker. One tap
  opens one card with the suite's name, its guests, what it includes and its
  whole price, and the cart shows one card for it. Before, the picker asked
  about every seat of the suite, one after the other, with the price of one
  seat.
- The cart says "1 suite · 8 guests" in the place of a number of tickets, and a
  ticket limit counts a suite as one ticket.
- For your own screen: `snapshot.suites`, `snapshot.suite(of:)`,
  `snapshot.cartCountText`, `suite` on `SelectedSeat`, `suite` and `suiteId` on
  `SeatLayerPickerCartLine` (also in the checkout handoff), and
  `confirmedCountText` on the presentation model.

**The seat card in the 3D view**

- A seat tapped in the 3D venue opens its card there, on iPhone and iPad:
  "View from this seat", Cancel and Add seat. Before, the tap chose the seat
  and no card came, so the buyer had to go back to the map to add it. The card
  rests over the scene with nothing drawn over the picture.

**Clearer words when something is refused**

- When the page sends a sentence for the buyer with an error, the picker shows
  that sentence as it is. Before, it showed its own words for the error code.
- A hold refused because the buyer's turn has not come says so, and never that
  the seats were just taken. The cart stays as it was.
- A tap past the ticket limit of an order now says what the limit is. For your
  own screen: `controller.selectionLimits`.

**A seat tapped again after Cancel**

- **A seat tapped again after Cancel asks again.** When the runtime's reply
  to Cancel carried the snapshot that dropped the seat, the next tap on that
  seat added it to the cart with no card. The same held for a party table and
  its guests prompt. Now the tap opens the card (or the guests prompt), and
  the seat stays out of the cart until the buyer answers.

## 0.6.0

**The map: 1.0.9 to 1.2.0**

Views load `https://cdn.seatlayer.io/seatlayer-js@1.2.0/mobile.html`.

- A Season opened with an `initialOperationId` that this buyer session may
  not read (another session's hold, for example after your token server made
  a new session, or an unknown id) opens with nothing held, and `errors` gets
  `.bridge` with code `season_operation_not_found`, so your app can forget the
  kept id. With 1.0.9 the page failed to load (`errors` got `not_found`) and
  the Season showed its failure panel until the buyer tapped Try again. The
  other session's hold is not released: it runs out on its own clock.
- A second tap on a whole or party table in the cart opens the Remove card,
  as it does for a seat: the card names the table and its guests ("Guests 2 |
  Table T3"). Cancel keeps the table and its guest count; Remove takes the
  whole table out. With 1.0.9 the table left the cart with no question.
- The map reports where the seat a card asks about is on every camera frame
  (`seat-focus-point-v1`, `picker.focusPoint`). See the next section.

**The seat card names its seat, and the clear circle stays on it**

- The seat card now sends `picker.setSelectionFocus` when it opens and clears
  it when it closes, as the Android, React Native and Flutter pickers do. The
  runtime rings the seat the card asks about and pales its neighbours.
- With a page that names `seat-focus-point-v1`, the page reports where that
  seat is on every camera frame (`picker.focusPoint`), and the clear circle
  in the glass behind the card is drawn there. It was placed from the last
  snapshot plus the card's own pans, so a move the page made by itself, such
  as keeping the seat above the card after a resize, left it off the seat.
  The Remove card gets its circle the same way. An older page places it as
  before.

**A phone held sideways**

- The picker keeps the phone layout on a phone held sideways. The wide
  layout needs a box at least 840 points wide whose shorter side is at least
  600 points, as on React Native and Flutter. Before the first measure the
  size classes decide, and an iPhone held sideways is compact in height.
  `options.layout = .wide` is still honoured.
- The levels stand on the map's top line, between the "Test mode" badge and
  the Map / 3D control, where all three fit. They took a line of their own
  under the control, and the badge a third. Upright nothing moves. The
  connection status goes under that line while the levels hold it.
- The open cart list, and the "Find seats together" tray, leave the map its
  top line (60 points) and scroll below it. On a short map they were taller
  than the map and pushed the whole picker up: the header went off the top
  and the cart row off the bottom.
- The map's controls stand under that top line: beside one another on a map
  too short for one column of them, and not at all on a map too short for
  even one, as under the open list. The filter button stood over the Map / 3D
  control.
- The map's controls follow the picker's layout. They read the size class,
  so on an iPhone Plus or Pro Max held sideways they could follow the wide
  layout while the picker was laid out as a phone.

**Right to left**

- Kurdish reads left to right. The picker's Kurdish is Kurmanji in Latin
  script, and the event, Season and run pickers laid it out right to left,
  mirroring the words. Right to left is now Arabic, Persian and Hebrew, as on
  the web.
- Swiping a card in the open list to remove its seat follows the finger and
  shows the bin. The card moved the other way and covered the bin.
- The seat that flies to the cart starts at the card and lands on the cart.
  Its path was mirrored.
- The wheelchair keeps its shape, as on React Native and Flutter. SF Symbols
  turned it to face the reading way.
- The back chevrons, and the previous and next chevrons of the section bar
  and the 3D bar, point the way the app reads.

**Larger text on the rails**

- The price legend, the level buttons, Map / 3D and the "Test mode" badge
  grow with the phone's text size up to `type.scaleClamp.rail` (1.3), as on
  React Native and Flutter. They stopped at the default size. The legend's
  band and the level buttons grow with their text, and the map is told the
  height that is drawn. Map / 3D and the badge keep their height.

**Your own prices**

- `SeatLayerPickerPricing` takes your prices: `categories` by category key,
  with a base and a price for each ticket type, and `objects` for single seats
  and tables by their label. The price list, the seat card and the cart show
  them, as on React Native and Flutter. A seat's own price wins over its
  category's; a category left out keeps the chart's price.
- New pricing in the options reaches the open map, and so does
  `controller.setPricing(_:)`; `nil` puts the chart's prices back. A map
  without `supportsHostPricing` keeps the chart's prices. These prices are for
  display: your server still charges.
- Anything that is not a price (negative, not a number, or under an empty key)
  is left out.

**Levels**

- `SelectedSeat.floorId` and `levelName` name a seat's level on a chart with
  two or more.

**A party table in the cart names its party**

- A party table in the cart, asked about again on the seat card, reads
  Guests 3, the number of guests the buyer chose. It read the table's range,
  Guests 2–6. Everywhere else, before the buyer chooses and in the 3D
  caption, a party table keeps its range.

**The seat card's answers fit at any text size**

- `Cancel` takes the width its word needs where 34% of the row is too little,
  so at a large text size it no longer prints as "Can…". The primary answer
  takes the rest and may shrink its word to 70%. Where even that does not fit,
  the answers stack: the primary answer on top at full width, then `Cancel`
  with the 3D square in front of it.

**A seat card with many notes leaves its seat in view**

- The seat card stops where the map would no longer show its seat: under the
  map's top controls it leaves a strip of 88 points free, where the map puts
  the seat. Past that the notes and the price choices scroll inside the card;
  the seat's name, its price band, the photograph and the two answers stay
  put, and at least one note always shows. The card took up to 72% of the
  screen, so at a large text size a seat with many notes covered the seat it
  asked about. The same rule as React Native's.
- `SeatLayerPickerSeatConfirmation` takes `maxHeight`, the room a layout of
  your own gives it (`seatLayerConfirmCardRoom` works it out from the map);
  without it the card stops at 72% of the screen.

## 0.5.1

**The map: 1.0.8 to 1.0.9**

Views load `https://cdn.seatlayer.io/seatlayer-js@1.0.9/mobile.html`.

- On a phone held upright the level buttons show short codes, 2, 1, G and
  All, so they take less room. Screen readers keep the full names, and a phone
  held sideways keeps the long labels.
- A Season hold reopened for the buyer who placed it lists its seats in the
  cart, where it said "No seats selected".

**The example app**

- It needs `SEATLAYER_API_BASE` and shows setup guidance without it. It no
  longer falls back to the production API, so a test key never goes there.

## 0.5.0

0.4.0 was never released; the previous release is 0.3.4.

The native picker follows the SeatLayer buyer picker's current phone design
item by item, on hosted runtime `seatlayer-js@1.0.8`. Views load
`https://cdn.seatlayer.io/seatlayer-js@1.0.8/mobile.html`.

**A run of performances, new**

- `SeatLayerRunPicker` opens a run: a few performances sold to one buyer as
  one hold. The app's bar (brand mark, the run's name, the hold clock and
  close) stands over SeatLayer's run page, which draws the performances, the
  map, the seat card and the cart. `onContinue` hands over the hold
  (`SeatLayerRunHandoff`); your server books it by `operationId`, at your
  prices.
- `SeatLayerRunController` publishes the run, its status, the hold and the
  page's line, and sends `continueToCheckout`, `getHeldOrder`, `release`,
  `setSelectionMode`, `markBooked`, `setViewportInsets` and `setForeground`.
- `SeatLayerRunMapView` and `SeatLayerRunMap` host the page alone, for an app
  that draws its own bar.
- A page the system ends is opened again on the buyer's last hold, twice in a
  minute at most, as the event picker's page is. A page that did not load
  shows the event picker's panel, with its offline retries.
- The example app opens a run with `SEATLAYER_RUN_KEY`.

**A Season, new**

- `SeatLayerSeasonPicker` opens a Season: a package of dates sold as the same
  seat for every date. The app's bar (brand mark, the Season's name, the hold
  clock and close) stands over SeatLayer's Season page, which draws the
  package, the dates, the map and the cart. `onContinue` hands over the hold
  (`SeatLayerSeasonHandoff`); your server books it by `operationId`, at your
  prices.
- With seats held, close asks the buyer whether to release or keep them;
  `onClose` gets the outcome (`SeatLayerSeasonClose`). The question has no
  deadline: the buyer takes the time they take.
- `SeatLayerSeasonController` publishes the status (with the dates), the hold
  and the page's line, and sends `holdSameSeat`, `holdBestAvailable`,
  `restoreOperation`, `chooseSeats`, `choosePackage`, `markBooked`, `release`,
  `getHeldOrder`, `requestClose`, `setForeground`, `setThemeMode` and
  `setViewportInsets`. Holds wait up to 45 seconds, as the event picker's do.
- With `themeMode: .auto` the page follows the app between light and dark in
  place, without a reload.
- `SeatLayerSeasonMapView` and `SeatLayerSeasonMap` host the page alone. A
  page the system ends opens again on the buyer's last hold, as the run's does.
- The example app opens a Season with `SEATLAYER_SEASON_KEY` and
  `SEATLAYER_PUBLIC_KEY`.

**The map: 0.84.1 to 1.0.8**

Public names stay; these are the changes an app or a buyer can notice.

- 3D touch: one finger moves the view, a pinch zooms, a two-finger twist turns
  the venue and a two-finger drag tilts it. The Rotate / Move control is drawn
  only with `SeatLayerPickerOptions(touchNavigation3D: .classic)`, which also
  keeps the earlier gestures.
- The 3D venue draws a standing crowd. `enable3DCrowd: false` turns it off.
- In a seat's 3D view, a map 560 points or wider shows a small plan of where
  the seat is.
- A venue with several levels opens on its lowest level.
- On a phone, the level stack no longer narrows the whole map: the venue fits
  the full width above the stack, or beside it when it is too tall, and the
  stack never covers seats.
- When the accessibility filter takes the map to another level, the level
  stack marks that level.
- `selectObjects` with a seat on a level that is not drawn returns that seat
  and puts it in the cart at once. A closed section and the accessibility
  filter still refuse it.
- In the snapshot, a whole or party table's `screenPoint` is the middle of its
  chairs, so a spotlight sits on the table. Its `id` stays the first chair's.
- `setViewMode` with iso or perspective shows the flat map.
- A hold the server never answers ends after 40 seconds with "Check your
  connection and try again." A command that can place a hold now waits at
  least 45 seconds (`BridgeClient.holdCommandTimeout`), longer than the map
  waits for the server, so a hold that worked is not reported as failed. Other
  commands keep `commandTimeout`, 15 seconds by default.
- The map has 45 seconds to start (`handshakeTimeout`, was 30).
- A standing area's line in the cart reads the area's name, and keeps its
  "N left" count after a theme or language switch.
- The page names `connection-state-v1`, so the connection status, the offline
  panel and the button's messages below are on.
- A standing-area hold made while seats or tables were selected no longer
  says "Seat T3 was just taken by another buyer." for the buyer's own seats
  the moment the hold lands. A seat another buyer takes later is still
  reported.
- On a map 640 points wide or more, "+" stays on until the seat numbers show.
- VoiceOver names the map's ⓘ buttons and display disc in the page's
  language. What else changed on the map is in the
  [changelog](https://docs.seatlayer.io/changelog/).

**When iOS closes the map page**

iOS can end a web page's process to free memory, mostly while the app is in
the background. Until now the picker then showed "The seat map didn't load"
and the buyer lost the hold handed to checkout.

- The picker loads the page again by itself: at once when the app is in front,
  otherwise when the buyer comes back to the app.
- The new page takes up the hold handed to checkout (else the app's
  `initialHoldId`), so the cart and the hold timer come back as they were.
- A hold lost with the page is not read as a sale: "You're all set" is not
  shown and `onBooked` is not called.
- Two pages ended within a minute are replaced. A third ends in the error view,
  where Try again loads the page and takes up the hold.

**When the connection goes** (with a map page that names
`connection-state-v1`, map 1.0.7 or later; with an older page nothing new is
drawn)

- "You’re offline" on the map's top line three seconds after the page reports
  the line gone, so a blink of the network says nothing. "Updating…" while it
  comes back, and "Back online" for 2.5 seconds once the seats have been read
  again. A line that is only retrying says "Updating…" after 10 seconds.
- With seats held, a second line: "Your seats are still held.", until the
  clock reaches 0:00. While the line is down a clock at 0:00 waits in grey
  until the server has said what happened.
- The status stands after the test badge, short of the Map/3D control. When
  its words do not fit there it takes the map's whole width under that line.
  It takes no touches. "You’re offline" and "Back online" are read once by
  VoiceOver.
- A press without an answer says "Check your connection and try again." in
  the small message, not the red line; the red line stays for refusals. A
  server fault while securing seats says "Couldn’t reach checkout." with "Try
  again", which runs the app's checkout again. From 10 seconds into a hold or
  a best-seats search: "This is taking longer than usual. Please wait…".
- Opening: after 8 seconds, "The seat map is taking longer to load. Please
  wait…". A page that did not load because nothing answered shows "You’re
  offline" with "Try again", and while the app is in front opens itself again
  after 10 and 20 seconds, then every 30. A page whose server answered with an
  error now fails at once with its status, and a server fault says "The seat
  map didn’t load" without the line about the connection.
- `SeatLayerPickerController` publishes `connection` and `connectionShown`,
  and has `supportsConnectionState`.
- Seven new words in the 43 languages: `offline`, `backOnline`, `stillHeld`,
  `updating`, `takingLonger`, `loadingTakingLonger`, `couldNotReachCheckout`.
- iOS apps need nothing new for this.

**Checkout**

- The sale comes from the page. When the app's server has booked the order,
  the app calls `markBooked()` (or `markBooked(holdId:)`). Under
  `hold-mark-booked-v1` the page settles the hold and says whether it was
  booked. Only a booked answer for the hold handed to checkout shows "You're
  all set" and calls `onBooked`, once; `controller.bookings` publishes the
  same. A hold that ends any other way (it runs out, is released, or its page
  closes) is not a sale. `supportsMarkBooked` says whether the loaded page can
  be told; an older page gets nothing and `markBooked()` returns false.
- When sales close, seats already held still go to checkout. With none held,
  the row says "Sales are closed" with the event's date and has no button.
  The snapshot's event gains `startsAtLabel`.
- A refused action says why, in the web picker's sentences: the order limit
  with its number, "We couldn't find 3 seats together", the seats just taken
  by name, the maintenance notice or how long it lasts, access paused, expired
  or revoked, a lost connection. Some have a second line. The code and the
  server's message still go to `onError` only. An error the app's checkout
  throws that conforms to `SeatLayerPickerBuyerFacingError` shows its
  `buyerMessage` as it is; any other says "Check your connection and try
  again."
- `BridgeErrorPayload.meta` carries what the server said beyond the code
  (`max`, `retryAfterS`, `notice`, `status`).
- Standing places the page did not hold (`held: false`) are a refusal:
  `holdGeneralAdmission` throws `hold_unavailable` and the prompt stays open.

**Design system**

- Every colour, size, radius, duration, curve, haptic strength and buyer-facing
  string is now generated from the shared picker design sources
  (`Design/tokens.json`, `Design/locale_strings.json`) into
  `SeatLayerPickerTokens*.g.swift`, checked in and verified in CI; the Swift
  never carries a transcribed number. Strings are typed (`SeatLayerPickerStringKey`),
  every one overridable; English defaults come from the token table and a
  locale dictionary is used only when a host names a locale.
- Both themes are complete ground sets; the accent, its ink, the font and the
  host radius are the organizer's brand in both. `SeatLayerPickerTheme` gains
  `fontFamily`, `logo`, `radius`, `buttonRadius` and `layout` overrides.
- The strings are the ones React Native and Flutter ship: 43 languages (was
  37), with their newer wording.

**The seat card**

- The card is a fixed sheet at the foot of the map. The map is lifted so the
  tapped seat rests above it at unchanged zoom, behind a veil with a clear
  hole around the seat, and returns when the card leaves unless the buyer
  moved the map. The runtime paints the candidate seat (thick ring, halo,
  paled neighbours) while the card asks.
- Section, row and seat as three cells; the category as a full-bleed band with
  its ink chosen per colour; every seat attribute as a band under it
  (accommodation types, wheelchair provision, restricted and obstructed view,
  premium seat, the organizer's note), with the shared glyph set and tones
  that meet 4.5:1 in both themes; a photograph of the view from the seat with
  the distance to the stage, where the runtime offers one.
- `Add seat` invites once, breathes until touched, sweeps and ticks on the
  press; a second tap on a carted seat raises the card in its Remove state
  instead of dropping the seat in silence. Swipe down, tap outside, or the
  platform's back gesture give the seat back. The card answers with haptic
  cues and sizes itself to what it says.
- The card comes up inside the 3D venue too, with `View from this seat`.
- A table booked as one shows how many guests it takes and its name:
  "Gallery | Guests 4 | Table T2", or "Guests 2–6" where the buyer chooses
  how many. It read "Row T2 | Seat T2". The table's name shows with or
  without a section. The card's spoken sentence and the 3D view's caption name
  the table the same way, and its line in the cart reads "Table T2" with
  "Guests 4" under it (it read "T2 · T2").
- The table prompt names the table the same way: "Gallery | Guests 2 |
  Table T3", the guests following the buyer's choice. It read "Number of
  guests 2 | Seat 6 seats". A table with no section has no Section cell, as
  on the card. Its heading wraps instead of being cut.
- The general-admission and table prompts scroll when they are taller than
  the screen (a short phone, large text, many ticket types), and open at
  their foot with the buttons in sight. They ran off the screen.

**The ticket sheet**

- On a phone the cart is one row, as on the web: a circle with a chevron,
  the count and total with the seats' names under them, and the button.
  Tapping the circle or the words opens the list (at most 240 points); a new
  seat closes it. The disc
  handle over the sheet's edge is gone, and the SeatLayer credit is no longer
  drawn under the cart.
- The button is as wide as its words, up to 46% of the row, on two balanced
  lines; longer words step the letters down (14, 12.5, 11.5). When the
  picker's own words still don't fit, or the app gives its own `checkoutBar`,
  the button goes full width under the words.
- Count and total share a line when they fit; else the total goes under the
  count, never cut. The seats line names a shared section once
  ("Dress Circle · C-6, C-7") and a table, booth or standing area by its own
  name, once.
- The cart's text grows with the buyer's text size up to 1.6 times, as the
  design's sheet clamp says; past that the row keeps its size.
- While a seat card asks, the row is faded and takes no taps. A refusal or a
  lapsed hold stands over the row.
- The button says "Securing your seats…" until the seats are held, then
  "Seats secured. Opening checkout…". A sold-out event keeps the row with
  "Select seats" and offers no `Find best seats`; nor does a hold kept by the
  app or a selection the page calls invalid.
- When sales close with nothing held, the row says "Sales are closed" with
  the event's date and has no button.
- Amounts have their currency's decimals and a thousands mark in the picker's
  language (KWD 12.625, ₹125,000, 1.234,50 €), a whole amount none, and
  halves round up as on the map. An app's own price formatter still comes
  first.
- Open, the cart shows one card per ticket (capped at three and a sliver
  before it scrolls), each with its × and its eye; tapping a card takes the
  map to that seat and the sheet stays where the buyer put it; a card swipes
  to remove. Removal is silent and answers the press, not the server.
- An empty cart offers a full-width `Find best seats` that opens the
  best-seats form: `Find seats together` with its ⓘ, a stepper, the ticket
  type and, where the venue has zones, a zone.
- After `Add seat`, a chip flies from the seat to the footer; the count and
  total swell when it lands, and only then does the map pull back.

**The map's chrome**

- Prices sit in a row of their own above the venue, `All prices` pinned first
  and clearing the filter to the whole venue; the Map | 3D control and the
  `Test mode` chip keep their corners; the floor rail is a track on the map.
- One control column in the bottom-right corner: the accessibility control at
  its head, `+`, and `Show whole venue`. `+` retires at the seats or the zoom
  ceiling but keeps its slot; the whole-venue disc is always live.
- Every control drawn over the map tells the runtime where it stands, so a
  tap on native chrome never reaches the seat under it.
- The section dock is off by default on every width (`showDockBar`).

**Accessibility**

- The accessibility sheet applies as its switches are flipped, one line per
  provision with the shared glyph, a note behind ⓘ where the chart authors
  one, live free counts, a `View` group for the two map switches, and a
  count that jumps to the first section holding a matching space. A stepper
  beside the control walks the rest.
- VoiceOver reading order and live regions, Dynamic Type with the design's
  clamps, Reduce Motion (every duration collapses; motion with no reduced
  form is skipped) and Reduce Transparency are honoured on every surface.

**Buyer-facing states**

- Loading draws the venue's silhouette and holds until the runtime has framed
  the map once. A chart that fails to load says so and offers Retry.
- Access lost, sales closed, sold out, a seat taken by another buyer, an
  expired or lapsed hold, and "You're all set" each have their native
  surface; `onBooked` fires once when `markBooked()` books the handed-off
  hold, and
  `showBookedOverlay` lets a host with its own confirmation keep the overlay
  down.
- The hold countdown lives in the header pill only. A buyer back from checkout
  keeps their seats, sees "Your seats are already in checkout" with
  "Release and change seats", and any seat added afterwards joins the cart;
  `Continue` replaces the hold with every seat.

**Runtime contract**

- Protocol 2 with Flutter's required and optional capability sets: an
  optional capability the runtime does not advertise withholds its surface,
  never fails. New: `seat-view-thumbnail-v1`, `accessibility-focus-v1`,
  `section-access-counts-v1`; `seat.retap`; `picker.setSelectionFocus`,
  `picker.setBlockedRegions`, `picker.frameSeat`,
  `picker.focusAccessibilityFilter`, `picker.focusNextAccessibleSection`.
- Composition: three new parts (`accessPanel`, `bookedOverlay`, `toast`),
  each replaceable by name. The picker's own toast band carries the messages
  it has to volunteer.

**Fixed**

- Standing areas and boxes offer only amounts the page accepts. A box is
  sold as all its places, or as a party inside its range; with the wheelchair
  filter on, an area offers its wheelchair places. An area with nothing to
  offer cannot be confirmed. Any other amount the page answered with no hold
  and no reason. New on `GAArea`: `bookingMode`, `minOccupancy`,
  `maxOccupancy`, `wheelchairPlaces` and `wheelchairAvailable`.
- A general-admission hold the page refuses (the places were just taken)
  says why inside the prompt, which stays open. The sentence was drawn behind
  the prompt, where the buyer could not see it. The prompt's second button is
  Cancel, and the table prompt's is Remove, as on React Native and Flutter.
- A table whose guests were still being chosen counted in the cart's total
  and count. It counts once the buyer selects it, and selecting it now tells
  the app (`seatSelections`) as a seat's answer does.
- After a checkout handoff, "Continue to checkout" was off until the app
  called `resumeAfterCheckout()`, so a buyer back from the app's checkout
  without paying could not check out again while the hold ran (since 0.4.0).
  The button now stays on: each press asks the page again and calls the
  checkout handler with the same hold, as React Native does. Apps that call
  `resumeAfterCheckout()` keep working; it still lets the buyer change the
  cart.
- The accessibility sheet puts the map's two switches first and the needs
  under their own heading, "SHOW SEATS FOR". A need's long name wraps and its
  row grows; it was cut. Everything under the title scrolls, so a phone held
  sideways reaches every row; only the needs scrolled, in a strip a row or two
  tall. The title is 17 points, heavy, as on Flutter.
- A sold-out price chip still filters the map when pressed, and is drawn
  faded with a grey dot and its price struck through; it was greyed and did
  nothing. A price is sold out only on the page's live count of free seats
  (`SeatLayerPickerCategory.free`, from a page that names
  `category-availability-v1`): before counts arrived, a price could be struck
  through while seats were still free.
- A level chip on a phone answers a press on the 44 points across it, as the
  other small controls do; it answered on its 28-point chip only. The track
  looks as before. The level being drawn scrolls into view in a track with
  more levels than fit.
- A brand accent's ink is checked against it: white where white reads on it
  at 3:1, else a warm near-black (`#1A1200`, the web picker's). An
  organizer's own ink is kept where it reads; a host's `onAccent` is obeyed as
  given. A pale brand accent carried white text on its buttons and chips.
- The test badge stands on the map's top line, beside Map/3D, or one line
  under the level strip where that is drawn, as on Flutter. It stood a line
  lower, under the Map/3D control. VoiceOver reads it as "Test mode · books
  nothing" only; it added a hint that pressing it explains test mode, which it
  does not.
- The spotlight under a seat card stands on the seat. On a map at its edge,
  which could not move as far as asked, it stood up to 120 points above it.
  The veil is a flat 50 per cent (it was 38) and keeps its clear hole with
  Reduce Transparency on, where it went flat and lost the seat.

**Breaking**

- `onBooked` and "You're all set" no longer follow a hold that disappears.
  The app calls `markBooked()` after its server has booked the order.
- `SeatLayerPickerAccessNeed.count` and `SeatLayerPickerMapState.atVenueFit`
  are optional: "not reported" is no longer read as zero or false.
- Removed: the dense ticket-list helpers and tokens, `fromPrice`, the
  stringly string overrides, the older string-key spellings. Deprecated:
  `phoneZoom`, `phoneFit` (the controls are always drawn).

**Verification**

- 405 unit tests on macOS; 16 simulator golden tests (32 images, light and
  dark) in the example project; the example CI step runs them.

## 0.3.4

- Preserves the `0.2.x` one-argument `onHoldChanged` callback, Boolean
  overview/zoom/colorblind chrome properties, and presentation close/back
  overloads while adding richer hold-transition and close-reason APIs.
- Adds a complete native picker for SwiftUI and UIKit around one headless
  protocol-2 renderer session, while preserving the protocol-1 raw chart API.
- Refines the responsive native chrome with a bounded scrolling legend, fixed
  map/3D selector, compact required truth, measured renderer insets, and
  collision-free compact, large-phone, RTL, and wide decision layouts.
- Adds public native confirmation, GA/table, cart, checkout, accessibility,
  floor, section, 3D, seat-view, hold-lapse, loading/error/empty, attribution,
  and test-mode components.
- Adds native multi-price ticket-tier decisions whose exact tier and quoted
  price are applied to the runtime before confirmation and preserved through
  hold, cart, and the host-owned checkout handoff.
- Adds capability-gated targeted 3D navigation, focused-section previous/next
  state, panorama ownership, and deterministic immersive back navigation
  without confirming an inspected pending seat.
- Adds one-part builders and styles for the canonical 25-part matrix, plus
  scoped custom composition with a public controller and presentation model.
- Adds deterministic back handling, exact pending-seat projection, per-line
  cart removal with exact undo (including the last line), checkout
  single-flight, typed handoff rejection, hold ownership, foreground
  availability reconciliation, and in-place theme updates.
- Ships the canonical 37-locale catalog and design-token locks shared with the
  Flutter and React Native SDKs; supplemental iOS-only strings remain
  host-overridable English fallbacks until the shared catalog expands.
- Pins production to `seatlayer-js@0.71.5/mobile.html`, validates the complete
  protocol-2 handshake surface, and restricts WebKit messages to the configured
  main-frame HTTPS origin (including default-port normalization).
- Adds transferable WebKit prewarming, structured chart-load timing, native
  selection flight and haptics, and Reduce Motion/Reduce Transparency-aware
  presentation behavior.
- Adds portable protocol/schema/concept/behavior/helper fixtures, contract
  tests, and a generic UIKit example for the public picker APIs.
- Hardens command cancellation/timeouts, session-generation ownership,
  superseded loads, WebView teardown, prewarm mismatch/TTL cleanup, and
  retryable/fatal error recovery without adding production logging or
  persistent credential state.

## 0.2.0

- Loads the pinned hosted `seatlayer-js@0.66.0/mobile.html` document at the
  exact buyer-access allowed origin `https://cdn.seatlayer.io`.
- Separates `hostedWebVersion` (`0.66.0`) from the explicit legacy fixture
  version (`0.59.0`) and synchronizes the runnable demo to the verified fixture.
- Adds renewable private buyer access, origin-locked navigation, programmatic
  selection/category controls, exact-count validators, typed validity/access
  events, and fail-closed capability negotiation.
- Retains explicit local fixture loading for demo and contract-test pages.

## 0.1.2

- Updated the vendored buyer runtime to `seatlayer-js@0.59.0` (sha256
  `89bc29fb…`), pulled from the production CDN and byte-verified against the
  published release. Native buyers get the mobile buyer round (an
  always-visible price rail, a section locator that survives a filling cart, a
  venue overview that no longer covers the seats, accessibility filters that
  cannot be missed, and a checkout button clear of the home indicator), plus
  the engine fixes that reach every surface: section focus frames the section
  rather than its whole zone, the price filter dims section blocks and not only
  seats, and map type is sized for the device.

## 0.1.1

- Updated the vendored buyer runtime to `seatlayer-js@0.48.1` (sha256
  `b459b0b6…`) so native buyers receive the current mobile sizing, picker chrome,
  access-token, checkout, and duplicate-title fixes.
- Corrected the SDK and bundled-Web version metadata; 0.1.0 embedded Web 0.35.0
  while reporting 0.29.0, which also left CI red.

## 0.1.0

- Initial Swift Package for iOS 15 and later.
- Vendored SeatLayer web renderer with no separate CDN startup dependency.
- Versioned native bridge with async commands, delegate events, typed errors,
  protocol negotiation and forward-compatible payload decoding.
- Holds, best available, general admission, ticket tiers, floors, view modes,
  colorblind-safe rendering and zoom controls.
- UIKit example application and bridge unit tests.
