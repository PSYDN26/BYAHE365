---
tags: [decisions]
updated: 2026-12-16
---
# Decisions

These rules are fixed. Do not change them without Sherwin's approval.

| # | Decision | Date | Source |
|---|---|---|---|
| D1 | Build in Flutter. Mobile apps for Android and iOS. One web app (Flutter Web). *(Mobile split into two apps by D15.)* | 2026-12-15 | Sherwin |
| D2 | Mobile app is for customers, delivery riders and the organizer scanner. | 2026-12-15 | Sherwin |
| D3 | Web app is for admins, merchants, event organizers. | 2026-12-15 | Sherwin |
| D4 | ~~One role for each account.~~ **Replaced by D38 (2026-12-22): one phone number, several roles.** | 2026-12-15 | Sherwin |
| D5 | Keep screens simple. Each role sees only its own menu. | 2026-12-15 | Sherwin |
| D6 | **Cash only** for the MVP. No GCash, no card, no wallet. | 2026-12-15 | Sherwin |
| D7 | **Alerts and notifications are very important.** They are a Must for every role. See [[Alerts and notifications]]. | 2026-12-15 | Sherwin |
| D8 | Event organizers get a **Scanner** in the mobile app. *(Later, with tickets: D11.)* | 2026-12-15 | Sherwin |
| D9 | Keep the current Supabase backends (Core, Food, Tickets). Flutter calls the same edge functions. *(Replaced by D33.)* | 2026-12-15 | Claude suggestion |
| D10 | MVP covers only the user types that exist today. Rides, rentals, tours, activities and errands come later. | 2026-12-16 | Sherwin (defaults OK) |
| D11 | **Tickets are NOT in this sprint.** No ticket buying, no organizer portal, no scanner yet. The plan keeps them for a later sprint. | 2026-12-16 | Sherwin |
| D12 | The web app gets its own domain (for example `partners.byahe365.com`). | 2026-12-16 | Sherwin |
| D13 | Test on Android first. Build the iOS app at the same time (IPA in parallel). | 2026-12-16 | Sherwin |
| D14 | Team: Sherwin and Claude only. | 2026-12-16 | Sherwin |
| D15 | Two mobile apps from one code base: **Byahe365** (customer, Android + iOS) and **Byahe365 Partner** (rider now; Android first, iOS-ready). | 2026-12-16 | Claude pick; Sherwin confirmed 2026-12-19 (best for scale and upkeep) |
| D16 | Build the **prototype UI first** with sample data. See [[Phase A - Prototype UI]]. | 2026-12-16 | Sherwin |
| D17 | **Hex tracking + route confirmation.** Rider confirms a road route before pickup. GPS trail is saved as H3 cells (res 9). Fee uses the confirmed road km, not a straight line. See [[Hex tracking and routes]]. | 2026-12-16 | Sherwin (details: Claude pick) |
| D18 | Own login only (phone/email + password). No Google/Facebook login, so Apple does not require Sign in with Apple. | 2026-12-16 | Claude pick |
| D19 | Background GPS only during an active delivery, with a visible notification. Partner app only. | 2026-12-16 | Claude pick |
| D20 | **MVP services = Food, Express (parcel), Pasalubong (souvenir shop) only.** Remove every unfinished or "coming soon" feature (Car, Mart, Tickets, Dine Out, Bills, Feed, QR, hotel promos). App stores reject them. Express fee uses the same road-route formula. | 2026-12-17 | Sherwin |
| D21 | **Admin Homepage manager.** Admin changes hero photos, featured deals and featured food. Featured food is Manual (admin picks) or Automatic. See [[Homepage manager and suggestions]]. | 2026-12-17 | Sherwin (scoring: Claude pick) |
| D22 | **Cheapest route for every fee.** Food, Pasalubong and Express fees (and rider pay) use the cheapest road route. The rider may drive another road; the fee stays the same. Replaces "fee uses the confirmed route" in D17. | 2026-12-18 | Sherwin |
| D23 | **Customer-rider chat and voice call** for food and parcel. Numbers stay hidden (in-app call). **Time gate:** open only while the order is active (rider assigned, not delivered or cancelled); then read-only. Customer and rider can **report** a message or the whole chat, during or after the order. Admin sees reports in Chat Reports. | 2026-12-18 | Sherwin (details: Claude pick) |
| D24 | **Item not available.** Customer ticks at checkout: Remove the item (default) or Call me. Merchant marks items not available on a new order; Accept shows the new total; all items out = decline only; Call me = merchant calls (masked) before accept. | 2026-12-18 | Sherwin |
| D25 | **Uploads only, WebP.** Every picture (item photo, store banner, logo, admin hero) is uploaded, never a link. App resizes (item 800 px, banner/hero 1600 px, logo 512 px) and saves WebP (quality 0.8) before upload; server converts if a device cannot. Merchant manages menu categories, items and opening/closing time per day. | 2026-12-18 | Sherwin |
| D26 | **Store categories:** admin manages the list; a store picks up to 3; customers filter by them. | 2026-12-18 | Sherwin |
| D27 | **Large order deposit:** merchant sets the limit (order total ₱) and deposit (% or fixed ₱) and uploads an official deposit QR (admin checks it). Chat posts the request automatically; customer taps "Add proof of deposit"; reminder every 5 min; auto-cancel at 30 min; FOH or POS confirms or cancels. Deposit is deducted from cash on delivery. Money goes to the merchant, not Byahe365. | 2026-12-18 | Sherwin |
| D28 | **Chat hand-off:** one thread per order. Store (FOH) ↔ customer until the rider picks up, then rider ↔ customer. Store reads its part only; rider sees only the rider part; customer sees all. | 2026-12-18 | Sherwin |
| D29 | **Store cancels after deposit:** allowed. Customer files a ticket; Byahe365 CSR resolves it. | 2026-12-18 | Sherwin |
| D30 | **Merchant modes, one account:** POS mode (tablet/computer: collapsed icon menu, explorer on the left, **live order list on the right** (Dec 19), no pop-ups, blinks until Accept; Change mode + Log out always available), FOH mode (phone: chat, calls, deposit confirm; only FOH calls), One-phone mode (top bar instead of pop-up). One device per mode. | 2026-12-18 | Sherwin |
| D31 | **Data Protection Officer = Sherwin** (for now). NTC and NPC papers are in process (registrations were paused). Legal pack in `60 Legal/`. | 2026-12-19 | Sherwin |
| D32 | **SMS OTP = Semaphore** (Sherwin's paid account). See [[SMS OTP (Semaphore)]]. | 2026-12-19 | Sherwin |
| D33 | **One new Supabase project** for production with schemas `core` and `food` (later `tickets`). Replaces D9. Old projects hold **test data only**, so no data is copied. | 2026-12-19 | Sherwin |
| D34 | **Supabase Auth** for login (phone + password); Semaphore sends OTPs through the Send SMS hook; admin TOTP. Replaces the custom JWT. | 2026-12-19 | Sherwin (with D33) |
| D35 | **Cloudflare** hosts everything outside Supabase: web app (Pages), map tiles (R2), routing server (Containers), calls relay (TURN), security (WAF, Turnstile). | 2026-12-19 | Sherwin |
| D36 | **All 10 unbuilt MVP features must be ready before launch:** support tickets, fare page, notification list, manual rider assignment, rider cash limit, merchant modes, in-app calls, route confirmation and warning, background location during a delivery, store ratings. Tickets B365-027 to B365-036. | 2026-12-25 | Sherwin |
| D37 | **The apps run in the background during an active order**, so orders and deliveries can be tracked, with a live progress notification. Confirms D19 and adds the notification. Tickets B365-035, B365-048 and B365-049. | 2026-12-25 | Sherwin |
| D38 | **One phone number, several roles** (replaces D4). One login per number; the app opened decides the role: Customer app = customer, Rider app = rider, web = merchant (or staff). Rider and merchant roles still need KYC and admin approval; the customer role is instant. Staff (CSR, admins) numbers hold no other role. A rider cannot take their own order or their own store's order; a merchant could not order from their own store until D41. Signing up with a used number says the number has an account and leads to sign-in to add the role. | 2026-12-22 | Sherwin |
| D39 | **Merchant promotions** (adds to D20, which removed platform coupons). A store adds a promotion: auto or voucher (code), start and end date, discount % (1–90), items covered. The merchant absorbs the discount, taken from the base price (items only; delivery fee and rider pay unchanged). No stacking. Customers claim a voucher, then use it; the merchant sets its rules (uses per customer, total uses, claim limit, minimum spend, shown or secret). Deposit and cash due use the discounted total. Part of the P1 launch set (launch highlight). Spec F-18. | 2026-12-26 | Sherwin |
| D40 | **Paying the store.** The rider pays the store in cash at pick-up and collects everything from the customer, or the customer pays the store directly outside the app (e.g. GCash; no in-app payment). Direct payment works like a full deposit (F-13): proof in chat, the store confirms, the rider collects only the delivery fee. Rider cash owed counts only the delivery part. Spec F-13. | 2026-12-27 | Sherwin |
| D41 | **A store owner may order from their own store with the same number** (changes D38). The server saves each step, message and alert under the role that did it (customer or store). The owner cannot deliver that order or rate their own store. | 2026-12-28 | Sherwin (rating and delivery limits: Claude) |
| D42 | **No route confirmation for Food, Express and Pasalubong.** The system picks the shortest road route. The fee, the rider's pay and the line on the map use that one route, and it will be the guide route when turn-by-turn navigation is built. Replaces the rider's Confirm step in D17 and D36. The off-route warning stays. Ride hailing (TNVS) is not covered. | 2026-12-29 | Sherwin (keeping the warning: Claude) |
| D43 | **POS is the default merchant mode** (changes D30). A live store opens in POS with no question. The mode choice shows only from Change mode, or when another device used POS in the last 10 minutes. One device per mode stays. | 2026-12-29 | Sherwin (10 minutes: Claude) |
| D44 | **Account deletion and keep periods ("Balanced").** A person deletes the whole account or only the rider or merchant role. It closes at once, can be kept for 30 days, then is erased. Orders and rider cash 7 years without the customer's name; rider and merchant ID photos 1 year, their name and business details 2 years; support tickets and reports 2 years; chat 180 days, chat photos 90 days; a code of a banned person's number and ID 5 years. Erasing waits while a rider holds Byahe365 cash or a report is open. Full table: Privacy Policy section 5. A lawyer still checks the periods. | 2026-12-29 | Sherwin |
| D45 | **A store's calls ring in every mode, POS too** (changes D30: only FOH calls). POS is now the default (D43), so a store with one device would never hear a call. The first device that answers gets the call. Starting a call from the store is still FOH or One phone only. | 2026-12-29 | Claude (Sherwin can change it) |
| D46 | **The customer can replace a missing item one time per order** (extends D24). The store marks the item before Accept. The customer is told to ask the store first, then replaces it, adds items or continues without it. The store checks the new items and accepts in the same step. No answer in 10 minutes: the order continues without the item, or is cancelled when nothing is left. New items the store does not have are removed, with no second choice. If the customer already paid the store: a higher total is collected by the rider, a lower one is returned by the store directly. | 2026-12-29 | Sherwin (time limit, no-answer rule and money rules: Claude) |
| D47 | **Moving a store needs staff approval.** The merchant sends a new address, pin and reason from the Store page. The old address stays in use until a manager approves it under Stores > Moves. Approval is refused while the store has open orders or when the new pin is outside the service area. A store that was never live changes its address at once, because the store review checks it. | 2026-12-29 | Sherwin (open-order rule and never-live rule: Claude) |
| D48 | **The map pin and the address must agree.** The pin fills street, barangay and city. The barangay must be the one the pin is in, or a neighbour within 150 m, because the outlines are not exact. The server checks it too. A different street name is only a warning. Data: official NAMRIA/PSA outlines and OpenStreetMap streets, no paid map API. The 150 m and the warning are Claude picks. | 2026-12-29 | Sherwin |
| D49 | **A restaurant accepts a Food order with a preparation time.** It picks 5, 10, 15, 20, 25 or its own number of minutes and confirms it in a message. The customer gets a confirmation with the arrival time (a 10-minute window). Riders see the order when 10 minutes of preparation are left, or at once when the restaurant marks it ready. The store hears "Beep. New order. New order. Beep." Pasalubong and Express stay as they were. Claude picks: own number is 1 to 120, the 10-minute window, the voice repeats every 12 seconds until the store answers. | 2026-12-29 | Sherwin |
| D50 | **Customer pick-up orders, no rider.** At checkout the customer chooses Delivery or Pick-up. A pick-up has no delivery fee; the fee is a flat ₱10 (₱5 booking + ₱5 convenience). The store collects it in cash with the food payment and owes it to BYAHE365. This is for cash payment, for now. Claude picks: Food and Pasalubong stores, the ID check for cash orders stays, the restaurant still gives a preparation time and the customer sees a ready time, the store may cancel a ready order when the customer does not come, and staff see it as late after 60 minutes. | 2026-12-29 | Sherwin |
| D51 | **A parcel can name the person at the pick-up.** The person who books can be the sender or the recipient, so no text calls them the sender. The form has a Sender name and Sender phone, both optional, and the rider sees them on the order. | 2026-12-29 | Sherwin (chose optional) |
| D52 | **Verify the person once, for all roles.** Everyone sends a government ID and a selfie one time, stores too. Each role then adds only its own papers: rider = driver's license, OR/CR, NBI; store = business permit, DTI/SEC, BIR 2303. Staff get one review per person and send back only the bad papers, each with a reason. Claude pick: stores approved before this rule stay active and can send the selfie later. | 2026-12-29 | Sherwin |

## Proposed (Claude picks for implementation, waiting for Sherwin's OK)
| # | Proposal | Note |
|---|---|---|
| P3 | Maps: Mindoro PMTiles on Cloudflare R2; OSRM `moto-cheapest` in a Cloudflare Container (D35); no place-search server in the pilot. | [[Maps and routing]] |
| P4 | In-app calls with WebRTC + Cloudflare STUN/TURN (free tier). | [[Realtime and calls]] |
| P5 | Lean budget: ≈ $30–35/month pilot, ≈ $50–65 at ~10k users, plus SMS. | [[Lean budget]] |
| P6 | Engineering rules: [[No double actions]], [[Security plan]], [[Code standards]], [[QA and testing]], [[Deployment and release]]. | [[Engineering roadmap]] |

## Numbering note
The plan copy on Sherwin's PC (branch `prototype-teal`) used other numbers for the Dec 18–19 items. **This list is the master.** When the branches merge, the PC copy's decision list is replaced by this one.

## Not yet confirmed
- D17 details, D18, D19, D21 scoring weights are Claude picks. Sherwin can change them.
- Is `byahe365.com` on Sherwin's Cloudflare account? See [[Open questions]] Q3.
