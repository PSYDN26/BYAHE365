---
title: Project spec
version: 0.29.0
updated: 2027-01-02
checksum: 155e84e192ef
---
# Project spec

What BYAHE365 is, who it is for and what the MVP must do. This file gives the scope in one page. The full reasons are in `docs/flutter-plan`, and the numbered decisions (D1, D2 and so on) are in `docs/flutter-plan/01 Decisions.md`.

## Summary

BYAHE365 is a local service app for Calapan and Oriental Mindoro. Customers order food and pasalubong (souvenirs) and send parcels. Local riders deliver, and local stores sell.

| Who | Where | Main job |
| --- | --- | --- |
| Customer | Byahe365 app (Android, iOS) and customer web | Order, send a parcel, track, chat |
| Rider | Byahe365 Partner app (Android first, iOS ready) | Go online, take jobs, deliver, see earnings |
| Merchant | Partners web | Take orders, run the menu and store |
| CSR and admin | Partners web | Check people and stores, support orders, run the settings |

## Requirements for the whole product

- MVP services are Food, Pasalubong and Express only (D20). Nothing unfinished or "coming soon" is shown.
- Cash only (D6). A customer needs an approved ID before a cash order.
- The delivery fee uses the shortest road route, which is also the cheapest, never a straight line (D22, D42).
- No percentage in the price (D61). Delivery fee = base fee that covers the first km, then a fee per km, up to the longest trip. The rider gets all of it. Every delivery also has a fixed booking fee and a fixed convenience fee, and these are BYAHE365's share.
- One phone number can hold several roles. The app that is opened decides the role. Rider and merchant roles need approval. Staff accounts stay separate. This replaced D4 on 2026-12-22.
- All pictures are uploaded and stored as WebP, never linked (D25).
- The server decides money, fees and permissions. The app never does.
- Screens follow the approved teal prototype and stay simple.
- Philippine law applies, including the Data Privacy Act.
- Google Play release happens only after every QA check passes.

## Decisions

`docs/flutter-plan/01 Decisions.md` is the full list. Later decisions that change it:

- 2026-12-22: one number, several roles.
- 2026-12-22: place search uses our own OpenStreetMap index, and community places are checked by staff. No Google Maps API.
- 2026-12-22: ads on the waiting page are uploaded pictures. Infomercials are links.
- 2026-12-24: public email sign-up is closed. Sign-up is by phone. Staff join with a set-up code.
- 2026-12-24: rider location is sent only while the app is open. Background location during an active delivery (D19) is added before launch.
- 2026-12-25: all 10 unbuilt features on the MVP list must be ready before launch (D36). They are tickets B365-027 to B365-036.
- 2026-12-25: the apps keep working in the background during an active order, with a live progress notification (D37).

## Open questions

- May Pasalubong stores sell alcohol? This changes the age rating of the app.
- Is there a fixed fee for merchants, and what is the settlement cycle? There is no percentage (D61). The pilot default is no merchant fee.

## Features

Each feature is one heading in the form `F-01: Name`. The first paragraph is its summary on the board. Never reuse a feature's number.

### F-01: Project board

One place where Sherwin and every AI agent can see the specs, the features, the tickets and who handled each phase.

Acceptance:

- An agent can read the project's state with one command before it starts work.
- Each ticket shows who handled each phase.
- An edited spec that was not given a new version is reported.

### F-02: Accounts and roles

People sign up with a phone number and use the same login for every role they hold.

Acceptance:

- Sign-up sends one SMS code. Later sign-ins use a password.
- A number that is already registered is told so, and can add a role.
- Staff sign in by email after using a set-up code, and hold no other role.
- A person can delete the whole account, or only the rider or merchant role, in the app and on a public web page. The password is needed.
- A deleted account closes at once, can be kept for 30 days, and is then erased.
- A number banned from a role cannot apply for it or open its app, also after a new sign-up. The person sees the reason and can ask for a review one time (D53).
- An account has one login in each app: a new sign-in logs the other phone out and says why (D60). Staff are not limited.

### F-03: Identity checks

Each person's documents are checked before that person can order with cash, ride or sell.

Acceptance:

- A person sends an ID and a selfie one time, for all roles. Each role then adds only its own papers, by camera or upload.
- Staff get one review per person, with all roles whose papers are complete.
- The selfie is a guided live selfie without the ID in the hand: oval, turn the head, move closer, then the whole screen shines red, green and blue at full brightness. The colors are a must: without them the selfie goes back, and a person who can't do them (sensitive to light) asks for a video call with staff. The other steps can be skipped after a while; staff then look closer (D58).
- The ID camera has a frame in the shape of a card or a passport. Only the frame is kept, upright and always 1600 dots wide. All photos are stored as WebP, from every browser too.
- Everyone does this first (step 1). Our own server compares the ID face with the live face: a high score with all checks good passes, a middle score goes to staff, a low score is sent back with a reason, and after 3 of those in a day staff decide. A super admin can change the scores (D56).
- A selfie from an old app version is sent back at once with "update the app". Staff do not see it.
- When staff send an ID or selfie back they pick a reason. After a photo problem or a wrong paper the system checks the next one. After "suspicious" staff always check it (D57).
- Riders and stores can send their other papers only after step 1. People check those papers, no AI.
- We keep the score, never a description of the face.
- A customer whose ID and selfie checks all pass can order with cash at once, up to a limit per order and of open orders, until staff check the ID. A super admin can change the limits or turn this off (D55).
- Never automatic: the papers and the approval of riders and stores, a banned number, an ID on another or banned account, a paper that staff sent back as suspicious, or a number used for several accounts.
- Staff decide on everyone in the end. A video call or meeting is needed for riders and doubtful selfies only.
- Reviewers need an authenticator code.
- Staff send back only the bad documents. Each shows its reason and can be sent again; the good ones stay approved.

### F-04: Food and Pasalubong orders

Customers find a store, fill a cart and pay cash on delivery.

Acceptance:

- One search covers food and pasalubong.
- The search also finds a store by the name of a dish or souvenir it has now.
- An order moves from placed to delivered, and every side sees the same status.
- When an item is missing, the total drops and the customer sees which item.
- The customer can then replace it, add items or continue without it, one time per order, after a message to ask the store first. The store checks the new items, and that check accepts the order. Riders see only the final list.
- An order that the store does not answer in 10 minutes is declined automatically, and the customer and the store are told (D66). Staff can set 3 to 60 minutes. An order with a confirmed deposit stays open for staff.
- A restaurant accepts a Food order only with a preparation time (5, 10, 15, 20, 25 or its own minutes) and confirms it (D49). The customer gets a confirmation, and the order shows the estimated arrival until it is delivered.
- With no answer in 10 minutes the order continues without the item, or is cancelled when nothing is left.
- The customer chooses Delivery or Pick-up (D50). A pick-up needs no address and no rider. It costs ₱5 booking and ₱5 convenience and no delivery fee, and it is paid in cash at the store.
- A double tap or a lost connection never makes two orders.

### F-05: Express parcels

Customers send a parcel from one point to another for a fee that is shown first.

Acceptance:

- The fee uses the shortest road route and the parcel size.
- The person who books chooses who pays the rider: the sender or the recipient. They can be either one, so no text calls them the sender.
- The booking can name the person at the pick-up (name and phone, both optional), and the rider sees them with the recipient (D51).
- A rider takes the parcel from pick-up to delivered.

### F-06: Maps, fees and service areas

Pins, road routes and service areas decide what can be delivered and for how much.

Acceptance:

- "Use my current location" puts a pin that the person still confirms.
- Without the phone's location, a typed street and barangay (or a landmark) give spots to choose from, and the person confirms the pin on the map (D63). An order never goes without a pin.
- The map shows the street, barangay and city under the pin while it moves, and the pin fills the address fields (D48). House numbers are typed.
- A pin and a barangay that do not go together cannot be saved, in the app and on the server (150 m margin at barangay edges).
- Orders are taken only in Calapan City (D65). The 14 other towns of Oriental Mindoro each have a ready service area that is switched off; when staff switch a town on, its barangays can be chosen at once. Staff can set services and hours for each town.
- A town takes delivery orders when a rider is online in that town or close to the pick-up.
- A point outside the service area is refused with a clear message.
- Admins can draw areas and set their services and hours.
- Stores set how far they deliver.
- The customer sees the delivery fee, the booking fee, the convenience fee and the total before ordering (D61). A price already shown does not change when staff change the fees.

### F-07: Place search and community places

People find a place by name and can suggest one that is missing.

Acceptance:

- Search returns named places inside active service areas.
- Staff approve, refuse or merge each suggestion.
- Private homes and phone numbers are refused.

### F-08: Rider app

Riders go online, take nearby jobs, deliver and see what they earned.

Acceptance:

- Only an approved and online rider sees jobs, and the first to take a job gets it.
- A Food order shows to riders when 10 minutes of preparation are left, or when the restaurant marks it ready (D49).
- The customer sees the rider move while the delivery is active.
- Riders see their history and earnings.
- The header shows the rider's Online or Offline status on every tab and page, except the full-screen call and delete-account pages.
- The map shows the shortest road route, the same one the fee uses. Nobody confirms it (D42). Leaving it shows a warning.
- Location stays on in the background only during an active delivery, with a visible notice.
- A rider above the cash limit gets no new cash job.

### F-09: Merchant web

Stores take orders, manage the menu and see their earnings.

Acceptance:

- A new order blinks, and a voice says "New order" on every store page until it is accepted or declined.
- The store can switch on Auto accept in Live orders (D67). New orders are then accepted at once with the usual preparing time, while the order page is open.
- The merchant edits categories, items, photos, hours and delivery range.
- History shows orders and earnings by day.
- A device can be set to POS, front-of-house or one-phone mode. The merchant account is open on one device only (D60).
- On a wide screen chats and calls open as small windows, and the orders stay in view and usable.
- For a pick-up order the store hands it over and taps Collected, or cancels it when the customer does not come. History shows the pick-up fees the store owes BYAHE365 (D50).
- The merchant asks to move the store with a new address, pin and reason. The old address stays until staff approve (D47).

### F-10: Admin and support web

Staff run the platform from one site, and each level sees only what it may use.

Acceptance:

- Staff can check people and stores and support orders.
- Managers can ban a number as a rider, as a store owner or fully, with a reason and an optional end date, and lift the ban (D53).
- Staff see how many times a number made and deleted an account, with the days, also after the account is erased (D54).
- Admins manage the homepage, store categories, service areas, ads, delivery fares and the two fixed fees of a delivery.
- Staff can assign a rider, and late orders stand out.
- Staff see the pick-up fees each store owes and record what it pays (D50).
- Every staff change is recorded in the audit log.
- A super admin can switch the site to dark mode; merchants, other staff and sign-in pages stay light.

### F-11: Chat and calls

The customer talks to the store first, then to the rider, without seeing a phone number.

Acceptance:

- Chat is open only while the order is active, then becomes read-only.
- Each side sees only its own part.
- A chat photo opens on the full screen and can be zoomed.
- A message or a chat can be reported, and a person can be blocked.
- Calls are made inside the app.

### F-12: Alerts and notifications

Each role hears about what needs action, even when the app is closed.

Acceptance:

- A new order alerts the merchant, and a new job alerts riders.
- The customer is told about each order change.
- Past notifications can be read again in the app.
- An active order or delivery shows one live progress notification until it ends.

### F-13: Large-order deposits

A store can ask for a deposit on a large order through its own approved QR code.

Acceptance:

- Staff approve the store's QR before a customer sees it.
- The customer uploads proof, and the store confirms it.
- The deposit is taken off the cash due. Without proof, the order is cancelled after 30 minutes.

Paying the store (Sherwin, 2026-12-27, D40):

- By default the rider pays the store in cash at pick-up and collects the full amount from the customer.
- The customer may instead pay the store directly, outside the app (for example GCash). It works like a full deposit: proof in the chat, the store confirms, and the rider collects only the delivery fee and the two fixed fees.
- The rider's cash owed to BYAHE365 leaves out what the rider paid the store.

### F-14: Homepage and ads

Admins choose what customers see first and what applicants see while they wait.

Acceptance:

- Featured food is picked by hand or automatically.
- Waiting riders and merchants see their application status and local ads.

### F-15: Support and ratings

Customers get help with a problem and rate what they received.

Acceptance:

- A customer can file a support ticket, and a CSR closes it.
- A customer can rate a delivered order.

### F-16: Launch

Everything needed to run in production and publish the apps.

Acceptance:

- Production has its own database, keys, web address and backups.
- Android is on Google Play after all QA checks pass.
- iOS is on the App Store after its account is ready.

### F-17: Legal and privacy

The documents and registrations that the law and the app stores require.

Acceptance:

- Privacy Policy, Terms and account deletion have public pages.
- The terms and policies open inside every app, without an account and without internet.
- A lawyer has reviewed the drafts in `docs/legal`.
- Every record of a deleted account is erased on the date in section 5 of the Privacy Policy (D44).

### F-18: Merchant promotions

Stores give a percentage discount on chosen items, either automatically or with a voucher code (D39).

Acceptance:

- The merchant adds a promotion: type (auto or voucher), voucher code (voucher only), start and end date, discount percentage and the items it covers.
- An auto promotion shows the old and new price on the store page and in the cart while it is in effect.
- A voucher applies only when the customer types its code at checkout, and only to the items it covers.
- The server works out every discounted price; the app never sends a price.
- Promotions take effect and end on their dates (Manila time), and the merchant can pause or end one early.

Rules (Sherwin, 2026-12-26):

- The discount is taken from the item's base price and the merchant absorbs it. It lowers the items total only; the delivery fee and the rider's pay do not change.
- No stacking: one voucher per order, and an item gets only the biggest discount that applies to it (auto or voucher).
- Discount from 1% to 90%.
- A customer claims a voucher first, then uses it. The merchant sets each voucher's rules: uses per customer (for example once), total uses, how many customers may claim it, a minimum spend, and whether it shows on the store page or is a secret code.
- The large-order deposit (F-13) and the cash to collect use the discounted total.
- Ready with the P1 launch set: it is a highlight of the launch promotion.

Claude's picks (change on Sherwin's word): a voucher code is 4 to 20 letters or numbers, not case sensitive and unique within the store; a use is given back when the order is declined or cancelled; staff can see and pause any promotion.

## Out of scope

- Tickets and the organizer scanner (D11).
- Rides, errands, tours, rentals and activities (D10).
- Online payment, wallet, platform-paid coupons and feed (D6, D20). Store-paid promotions are F-18 (D39).

## Change log

- **0.29.0** (2027-01-02, claude-code): F-09 Auto accept switch (D67)
- **0.28.0** (2027-01-02, claude-code): F-04 unanswered orders are declined automatically (D66)
- **0.27.0** (2027-01-02, claude-code): F-06: only Calapan City again (D65)
- **0.26.0** (2027-01-02, claude-code): F-06: whole of Oriental Mindoro (D64)
- **0.25.0** (2027-01-01, claude-code): F-04 dish search, F-06 find a typed address (D63)
- **0.24.0** (2026-12-30, claude-code): D61 fixed delivery fees, no percentage
- **0.23.0** (2026-12-30, claude-code): F-02 one login per app, F-09 windows over the POS (D60)
- **0.22.0** (2026-12-30, claude-code): F-17 terms and policies open inside every app
- **0.21.1** (2026-12-30, claude-code): Photos are WebP from every browser
- **0.21.0** (2026-12-30, claude-code): F-03 colors are a must, ID camera with a frame (D58)
- **0.20.1** (2026-12-30, claude-code): F-03 selfie from an old app goes back
- **0.20.0** (2026-12-30, claude-code): F-03 staff reason decides the next check (D57)
- **0.19.0** (2026-12-30, claude-code): F-03 KYC first, face match score (D56)
- **0.18.0** (2026-12-29, claude-code): F-03 live selfie and automatic check for customers (D55)
- **0.17.1** (2026-12-29, claude-code): F-11 chat photos can be zoomed
- **0.17.0** (2026-12-29, claude-code): Use of a number: accounts made and deleted (D54)
- **0.16.0** (2026-12-29, claude-code): Bans by role or fully (D53)
- **0.15.0** (2026-12-29, claude-code): F-03: verify the person once, send back only the bad papers (D52)
- **0.14.0** (2026-12-29, claude-code): F-05: optional name and phone of the person at the pick-up
- **0.13.1** (2026-12-29, claude-code): F-05: the person who books can be the sender or the recipient
- **0.13.0** (2026-12-29, claude-code): F-04, F-09, F-10: customer pick-up orders and store fees (D50)
- **0.12.0** (2026-12-29, claude-code): F-04, F-08, F-09: preparation and arrival times, New order voice (D49)
- **0.11.0** (2026-12-29, claude-code): F-06: pin and address in sync (D48)
- **0.10.0** (2026-12-29, claude-code): F-09: move a store with staff approval (D47)
- **0.9.0** (2026-12-29, claude-code): F-04: replace a missing item one time (D46)
- **0.8.1** (2026-12-29, claude-code): F-08 rider status in every header
- **0.8.0** (2026-12-29, claude-code): Account deletion by role, 30-day wait and keep periods (D44)
- **0.7.0** (2026-12-29, claude-code): F-10 dark mode for super admins
- **0.6.0** (2026-12-29, claude-code): D42: no route confirmation; the shortest road route sets the price and the map line
- **0.5.0** (2026-12-26, claude-code): F-13: two ways to pay the store (D40)
- **0.4.1** (2026-12-26, claude-code): F-18 rules from Sherwin
- **0.4.0** (2026-12-26, claude-code): F-18 merchant promotions (D39)
- **0.3.0** (2026-12-25, claude-code): Sherwin: apps run in the background during an active order, with a live progress notification.
- **0.2.0** (2026-12-25, claude-code): Sherwin decided that all 10 unbuilt MVP features must be ready before launch.
- **0.1.0** (2026-12-25, claude-code): First version, drawn from docs/flutter-plan, AGENTS.md and Sherwin's later decisions.
