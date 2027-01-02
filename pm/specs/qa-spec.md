---
title: QA spec
version: 0.50.3
updated: 2027-01-02
checksum: c19a409e7aed
---
# QA spec

How to prove that each feature in the project spec works. A ticket moves to Done only when the checks for its feature pass. The test plan behind this is `docs/flutter-plan/50 Engineering/QA and testing.md`.

## Coverage by feature

Add a row when a feature is added to the project spec, before anyone builds it. "Order E2E" is `tools/e2e/order_flow_e2e.ts`. "Playwright" is `tools/playwright/test_web_apps.py`, which uses made-up server answers.

| Feature | Manual | Automated |
| --- | --- | --- |
| F-01: Project board | M-01, M-02 | `node --test pm/tests/pm.test.mjs` |
| F-02: Accounts and roles | M-10 to M-13, M-64 to M-66, M-84, M-88, M-89, M-112 for one login, M-115 for the look of the log-in pages | pgTAP (incl. one_login_test), order E2E, widget tests (incl. one_login_test, glass_page_test), Playwright |
| F-03: Identity checks | M-14, M-15, M-85, M-86, M-94 to M-105, M-107, M-108 | pgTAP (incl. verify_person_once_test, live_selfie_auto_pass_test, face_match_test, real_phone_test), Deno face and device tests, widget tests (kyc_review_test, live_selfie_screen_test, live_steps_test) |
| F-04: Food and Pasalubong orders | M-20 to M-22, M-110 for WebP photos, M-70 to M-72 for replacing missing items, M-77 and M-78 for preparation and arrival times, M-80 and M-81 for pick-up orders, M-118 for an order the store never answers | Order E2E, pgTAP (incl. item_change_test, preparation_time_test, customer_pickup_test, store_answer_test), widget tests (search_test, item_change_test, preparation_time_test, customer_pickup_test), Playwright |
| F-05: Express parcels | M-23, M-82, M-83 | Order E2E, pgTAP |
| F-06: Maps, fees and service areas | M-24, M-25, M-75 and M-76 for the pin and address, M-116 for a typed address without location, M-117 for the towns that are on | pgTAP, Deno and widget tests; pin_address_sync_test, find_address_test, whole_province_test, pinned_address_test; Playwright |
| F-07: Place search and community places | M-26 | pgTAP, widget tests |
| F-08: Rider app | M-30, M-31, M-39, M-48 for the cash limit, M-50 for the route, M-56, M-57, M-67 and M-69 for jobs, job alerts and online status | Order E2E, pgTAP (incl. rider_cash_test, delivery_route_test, alerts_per_app_test), widget tests (rider_cash_test, rider_online_test, job_alert_test) |
| F-09: Merchant web | M-32, M-33, M-49 and M-62 for modes, M-73 and M-74 for moving the store, M-79 for the new order voice, M-120 for Auto accept | Order E2E, pgTAP (merchant_modes_test, store_moves_test, auto_accept_test), widget tests (store_modes_test, store_move_test, auto_accept_test), Playwright |
| F-10: Admin and support web | M-34, M-45 and M-114 for fares and fixed fees, M-47 for rider assign, M-63 for dark mode, M-87 to M-90 for bans, M-91 and M-92 for the use of a number, M-106 for the test data wipe, M-109 for test accounts | pgTAP (incl. wipe_test_data_test, setup_test_accounts_test, test_rider_cash_test, fare_admin_test, assign_rider_test, bans_test, number_history_test), widget tests, Playwright |
| F-11: Chat and calls | M-35 for chat, M-93 for chat photos, M-52 for calls, M-68 for ringing while the app is closed, M-53 for the relay usage card, M-113 for the windows over the POS | pgTAP (chat_test, calls_test, calls_ring_test), widget tests (chat_photo_test, calls_test, store_popups_test, call_alerts_test, relay_usage_test), Deno (turn_test) |
| F-12: Alerts and notifications | M-36 and M-43, need Firebase; M-46 for the in-app list; M-119 for the icon size; M-60 for the credit alert | pgTAP for the queue, the list and the progress notification (notification_list_test, order_progress_notification_test), Deno (fcm_test), pgTAP otp_guard_test for system alerts, widget tests (notifications_test) |
| F-13: Large-order deposits and paying the store | M-37, M-55 | Order E2E, pgTAP (store_payment_test), unit tests (store_payment_test) |
| F-14: Homepage and ads | M-38 | pgTAP, widget tests |
| F-15: Support and ratings | M-44 for support tickets, M-51 for ratings | pgTAP (support_tickets_test, store_ratings_test), widget tests (support_test, rate_store_test), order E2E |
| F-16: Launch | M-40, M-41 | CI checks Play rules on every Android build |
| F-17: Legal and privacy | M-13, M-42, M-111 | Widget tests for the terms in the apps (legal_test); pgTAP for deletion, bans and every keep period (account_delete_test); end-to-end run of the daily clean-up with files and sign-in (order_flow_e2e) |
| F-18: Merchant promotions | M-54, M-61 for a deleted store | pgTAP (promotions_test: end on account deletion, pricing, dates, voucher rules, no stacking, place_order), widget tests (promotions_test: form, card, sale price, store strip, checkout voucher) |

## Manual tests

Run these on staging with test accounts. Write down the build label at the bottom left of the screen. Record each failure as a bug ticket with the steps, what happened and the device. Never attach a real ID.

### Board

| Case | Steps | Expected result |
| --- | --- | --- |
| M-01 | Run `node pm/pm.mjs status` | Spec versions, tickets by phase and the next tickets are listed |
| M-02 | Edit a spec without a new version, then run `node pm/pm.mjs validate` | The command fails and names the spec |

### Accounts and identity

| Case | Steps | Expected result |
| --- | --- | --- |
| M-10 | Sign up with a new number, enter the code, close and reopen the app | The person stays signed in |
| M-11 | Sign up again with the same number | The app says that the number has an account and leads to sign-in |
| M-12 | Sign in to the Rider app with a customer account and apply as a rider | No new code is needed, and the waiting page shows the documents to send |
| M-13 | In Profile, delete an account that has a finished order. Try a wrong password first, then the right one | The wrong password is refused. Then the person is signed out and sees the erase date, 30 days away |
| M-14 | Rider and customer phone: in My documents send the ID with the framed camera, then the live selfie. After step 1 is done, send the rider's other papers, one by camera and one from the gallery. On the merchant website choose an ID file. Then turn the internet off, send one more paper, turn it on and tap Send the same photo again | Every upload works, also when Android closes the app while the camera is open. The phone has no gallery choice for the ID (only when its camera does not open). The other papers stay closed until step 1 is done. Without internet the page says that the photo did not arrive and keeps it, and the second try needs no new photo |
| M-15 | As a reviewer with an authenticator code, open a person with two roles in Identity reviews. Send one paper back with a reason and approve the rest | The person is on the list one time, for all roles. They see the reason without a refresh, send only that paper again, and the other papers stay approved |

### Orders

| Case | Steps | Expected result |
| --- | --- | --- |
| M-20 | In the search on the home page type the name of a dish, then of a souvenir, with All, Food and Pasalubong. Open the store, fill a cart and place the order | Each search shows the store that has it, with Has and the name of the dish, under Food Delivery or Pasalubong. One order is made at the fee that was shown |
| M-21 | Take that order through merchant, rider and delivery on three devices | Each side sees each change, and the cash due is right |
| M-22 | Mark one item as not available before accepting, and let the customer tap Continue without it | The customer is told and can answer one time. After that the item is struck out, the total is lower, and the store can accept. M-70 to M-72 test the replacement, no answer in 10 minutes, and a store that was paid directly |
| M-23 | Send an Express parcel to a second address | The fee is shown first, and a rider delivers the parcel |
| M-24 | Add an address and tap "Use my current location", with location allowed and then refused. With location refused, continue with M-116 | Allowed: the pin is right. Refused: the message says what to do, and the map, the search and Use this spot still work |
| M-25 | Choose a point outside the service area | It is refused before a fee is asked |
| M-26 | Search a landmark, then suggest a missing one and approve it as staff | The landmark is found, and the new place appears in search |

### Partners and staff

| Case | Steps | Expected result |
| --- | --- | --- |
| M-30 | Go online, take a job on two rider phones at once | Only one rider gets it |
| M-31 | Deliver while the customer watches the map | The rider moves on the map while the app is open |
| M-32 | Leave the orders page open and place a new order | It blinks and makes a sound until it is accepted |
| M-33 | Add a category and an item with a photo, then open History. Move, zoom and turn the photo before you save. In History, tap an order | The customer sees the item, and earnings match the delivered orders. The photo shows as it was in the frame. History shows the first name and last initial of the customer and the items; a tap opens the whole order |
| M-34 | Sign in as CSR, admin and super admin | Each sees only its own pages, and changes appear in the audit log |
| M-35 | Chat before and after pick-up, then after delivery | The store hands over to the rider, and the chat ends read-only |
| M-36 | Close the app fully and place an order. Then, as the customer, lock the phone or open another app while the store moves the order on. On the merchant website, close or hide the tab and click the alert of a new order | The phone rings for the merchant or rider, and each order step pops up on the screen of the customer. The click on the web alert opens that order |
| M-39 | Start a delivery as a rider, then use another app and lock the phone | A notification shows the delivery step the whole time, the customer still sees the rider move, and it goes away when the order ends. Then let the rider's phone lie still for 15 minutes during a delivery: the rider icon stays on the customer's map and the line under it keeps saying that the location was just updated. Then ride 1 km with the phone locked: the icon follows. The notification shows the new step when the rider opens the app. As customer, rider and store, open the order map, lock the phone (or hide the browser tab) for 5 minutes and unlock: the map is still there and updates within seconds, without leaving the page |
| M-43 | As a customer, place an order and close the app. Then keep the app open during the whole order | One notification shows the order's progress and updates at each step until it ends. With the app open, only the newest alert shows, and it goes away after 6 seconds without a tap |
| M-37 | Place an order above the store's deposit limit. Do it at a store without an approved QR too | The QR is shown, proof is confirmed, and the cash due is lower. Without a QR the order page says how to pay and has a button to ask the store in the chat; the Store page tells the merchant that the QR is missing |
| M-38 | Change a homepage banner and add an ad | Customers see the banner, and waiting applicants see the ad |

### Launch

| Case | Steps | Expected result |
| --- | --- | --- |
| M-40 | Run `status` in the production workflow | The auth check prints "Auth settings ready" |
| M-41 | Install the Play internal test build on a clean phone | Sign-up and one real order work on production |
| M-42 | Signed out on a computer, open the delete-account web page. In the apps open Terms and policies from the log-in page (M-111 has all the steps) | The delete-account page opens without an account and says how to delete. Each policy opens in the app. The texts are still drafts: this case does not mean that a lawyer approved them |
| M-44 | Customer: open a cancelled order, tap Get help, send a message. CSR: Support on the staff site, answer, then close | The customer sees the answer and the closed ticket under Profile > Support; a CSR at level 1 can do it, a merchant cannot. The ticket shows Open, then In progress after the answer, then Resolved (on its own tab) |
| M-45 | Executive: Delivery fares, change the Food base fee with a reason. Manager: open the same page. Customer: get a new quote, and open an older order | Executive saves version 2 and the audit log shows old and new values; the manager can only read; the new quote uses the new fee; the older order keeps its fee |
| M-46 | Place an order, let the store accept it, then open Profile > Notifications (customer and rider apps) or Notifications (staff site). Let the order go on to Delivered without opening the list | Each alert shows once, unread ones have an orange dot that clears after viewing, tapping opens the order. Only the newest step of each order is listed and counted as unread |
| M-47 | As CSR, open Orders while a food order waits over 10 minutes with no rider; tap Assign rider, pick a free rider, write a reason | The order shows in the red late panel and the dashboard 'Late orders' tile; the rider gets the job alert and sees the order in Jobs; a picked-up order has no Assign button |
| M-48 | Staging. As super admin open My account and tap Set up test accounts (one time), then Add completed orders for the rider (the page says how many: it fills up to just under the cash limit with the fees of that day). As the test rider go Online and look at Cash to hand in on Jobs. Deliver one cash order. Place one more cash order. Then as CSR or super admin record ₱100 on Rider cash. Press the button again to repeat | Before: the orders show in the rider's Earnings, the cash is just under the limit, cash jobs show and can be taken. After the delivery (it adds only the booking fee and the convenience fee): the card turns orange, the new cash job is hidden and cannot be taken. (Only a job with no cash to collect would still show, and today every delivery has at least the delivery fee in cash.) After the cash is recorded: 'Cash received' alert, the cash job shows again |
| M-49 | With a live store, open the merchant site on a laptop. Tap Change mode and pick Front of house, then One phone, then POS. Then log in on a phone with the same account | Front of house shows only deposits and chats. One phone shows an orange bar for new orders on every page. The phone opens in POS with no question, and the laptop is logged out (D60) |
| M-50 | As a rider, take a job of each service (Food, Express, Pasalubong) and open it before pick-up; tap Picked up; then ride about 500 m away from the green line | There is no Confirm route button; the card says Shortest route with the km, and it matches the km the customer saw at checkout; Picked up works at once; an orange warning appears within a minute and says the fee stays the same; the order's fee and cash due do not change |
| M-51 | As a customer, open a delivered food order, tap 4 stars, write a note, send; open the order again; open the store page. Tap View store on the delivered order | The rating saves once (the form is gone on reopening); the store page shows the new average and count; the note is not shown publicly. View store opens the page of the store |
| M-52 | Two phones: customer with an active order that has a rider, rider on the same order. Customer taps Call rider; rider app is open. Rider taps Answer, both talk, try Mute and Speaker, then Hang up. Repeat with the rider declining, and with no answer for 45 seconds. Then open an order on the merchant web in POS, Front of house and One phone mode | The rider's app shows the incoming call within a few seconds; voice works both ways; Mute and Speaker work; Hang up closes both screens; Decline shows "Call declined" to the caller; no answer shows "No answer"; no phone number is shown anywhere; Call customer is there in every store mode (D60; M-113 tests the small window); a finished order has no call buttons |
| M-53 | As a manager, open the admin dashboard; then sign in as a CSR | Managers see "Call relay this month" with GB used of 1,000 GB free (or "not set up yet" before the Cloudflare analytics token is added); CSRs do not see the card |
| M-54 | As a merchant, add an automatic 20% discount on one item and a voucher (code LAUNCH10, 10%, 1 use per customer, min. ₱200) on another; as a customer, open the store, claim the voucher, order both items with the voucher; order again and try the voucher a second time; as the merchant, pause the automatic discount. Also claim a voucher with a percent that is not bigger than the store discount on the same item, and pick it at checkout | The store page shows the sale price with the old price struck through and the voucher with Claim; checkout shows the store discount and the lower deposit and cash; the order page shows the discount; the second use is refused with a clear reason and the order is priced without it; after the pause the item shows its normal price; the merchant sees claims and uses go up. A voucher that is used says so. One that is not bigger says that the store discount is already the same or bigger, and it is not used up |
| M-55 | As a customer, order from a store twice: once with "The rider pays the store", once with "I pay the store directly" (send proof in the chat, the store confirms). As the rider, take and deliver both; then open Rider cash as CSR | First order: the rider's job says "Pay the store ₱X at pick-up · Collect ₱Y". Second order: it waits for the store to confirm the payment, the order page says "Paid to the store directly", and the rider collects only the delivery fee and the two fixed fees. Rider cash owed goes up only by the two fixed fees for each order |
| M-56 | Sign in to the Customer app with number A and to the Rider app with number B. Order as A, accept it as the store, then take the job as B. As B, change tabs and close and reopen the app. Then place a second order with number B and look at the Rider app of B | The job stays on the Jobs tab with its steps until it is delivered. For the second order, no customer alert shows in the Rider app, and the Jobs tab says that you cannot deliver your own order |
| M-57 | As a rider, go online, open Earnings and Profile, go back to Jobs, then close the app and open it again. Switch off, close and reopen | Online stays on after the tab change and after the restart, with no change to offline in between. After switching off, it stays off |
| M-58 | With one number that is a customer and a merchant, order from your own store in the Customer app. On the web, accept it, chat as the store and mark it ready. Deliver it with a rider who uses a different number | The order goes through every step; customer alerts show in the Customer app and store alerts on the web; the chat shows which side wrote; the store cannot be rated by its owner |
| M-59 | As staff, open Orders with a late order placed by a customer who is also a rider; tap Assign rider. Then give another late order to a different rider, and give a third one to that same, now busy rider from a dialog opened before | The customer is not in the list of riders; the first hand-over works; the refused one says that rider already has a job, not "No connection"; the orders below the red panel match it |
| M-60 | With the Semaphore balance under the alert limit, tap Resolve on the credit alert in the staff dashboard, then look again the next day | The credit alert does not come back by itself. It comes again only when the balance is half of the last one told, or after 7 days, and there is never more than one credit card |
| M-61 | As a merchant, start one automatic discount and one voucher, then delete the merchant account in Profile. As staff, open Promotions | No promotion of that store is on the staff list. Promotions of other stores are still there |
| M-62 | Sign in as a merchant with a live store, then log out and sign in on the same browser as a merchant with no store yet. Also leave a store on "waiting for approval" on the Orders page while staff approve it | The live store opens in POS with no question. The mode choice shows only from Change mode. The merchant with no store sees "Set up your store" and never the mode choice. The approved store opens in POS within a minute, with no refresh |
| M-63 | Sign in as a super admin on the web. In the side menu, turn on Dark mode, open every page, one order, one chat and one form, then refresh. Log out, then sign in on the same browser as a merchant | All pages are dark and every text is easy to read (maps stay light). Dark mode is still on after the refresh. The sign-in page and the merchant pages are light, and the merchant has no Dark mode switch |
| M-64 | Sign in again to the account from M-13 and tap Keep my account | The account works again with its name, addresses and orders |
| M-65 | With a number that is a customer and a rider, delete only the rider role | The Rider app shows the closing page with Keep my rider account. The Customer app still works |
| M-66 | With a number that is a customer and a merchant, close only the store, then keep it | The store disappears from the Customer app at once and comes back after Keep my store. Its promotions stay ended |
| M-67 | In the Rider app, go online, then open Earnings, Profile, Notifications, My documents, an order and its chat. Tap the status in the header, switch off, and look at the Jobs tab | Every header shows Online. The tap opens the switch and does not go offline by itself. After switching off, the header and the Jobs tab both say offline |
| M-68 | Two Android phones with an active order. On the called phone: allow notifications and the microphone, then (a) go to another app, (b) swipe the app away, (c) lock the phone. Call it each time from the other phone. Do it both ways: rider calls customer, customer calls rider. Then let one call ring out, and hang up one before it is answered. Also call a store whose web page is in a background tab | Within a few seconds the phone rings and vibrates, with a ring screen when locked. Answer opens the call with sound both ways. Decline ends the call on the caller's phone and the app stays closed. Ringing stops when the caller hangs up, and a Missed call alert shows. After 45 seconds the caller sees No answer. In silent mode there is no ringtone. With notifications off, the app shows a card with Open settings. The store's computer shows an alert |
| M-69 | As an online rider, tap Open or See job on a New job alert, from the pop-up, the phone's notification and the Notifications list. Do it once while the job is free, and once after another rider took it | The Jobs tab opens with the job on top under Job from your alert. For the taken job, a short message says that it is not available. No page loads forever |
| M-70 | Order two items. As the store, tick one and tap Mark not available. As the customer, open the alert, tap Replace or add items, ask in the chat, choose another item and send it. As the store, confirm | The customer reads Ask the store first and that only one change is possible. The store has no Accept button until the customer answers, then checks the new items and accepts in one tap. The customer cannot change the order again. The rider gets the job after that, with only the final items and the right cash |
| M-71 | Mark one item again on two new orders. On the first, tap Continue without it. On the second, do nothing for 10 minutes. On a third order, mark every item and do nothing | The first two continue without the item and the store is told that it can accept. The third is cancelled and both sides are told |
| M-72 | Choose I pay the store directly, let the store confirm the payment, then mark one item as not available. Try once with a cheaper replacement and once with a dearer one | Cheaper: both sides see how much the store returns to the customer, and the rider still collects the delivery fee and the two fixed fees. Dearer: the rider collects the difference and pays it to the store at pick-up |
| M-73 | With a live store that has one open order, open Store > Address, tap Move my store, change the street and the pin, write a reason and send it. As a manager, open Stores > Moves. Finish the order, then approve | The old address stays for customers while the move waits. Approve is off until the order is finished, and the open order keeps the old pick-up point. After approval the merchant gets a notification, and a new order uses the new address and fee |
| M-74 | Send a move and take it back. Send it again and reject it as a manager with a reason. Then, with a new store that is not live yet, tap Change address | The address does not change, and the merchant reads the reason. The new store's address is saved at once with no approval |
| M-75 | In the Customer app, add an address. Pin a spot, read the address under the pin while you move the map, tap Use this spot. Then choose a barangay on the other side of the city and tap Save | Street, barangay and city fill from the pin. The other barangay shows a red message and is not saved. "Use (barangay of the pin)" or moving the pin fixes it |
| M-76 | Edit a saved address and move the pin to another barangay. Do the same in Express for the pick-up and drop-off, and in the merchant web for a new store and Move my store | The barangay changes with the pin everywhere. A street from the old spot does not stay. In Express the barangay of the pin is always part of the address |
| M-77 | Place a Food order. As the restaurant, tap Accept without a time, then choose 20 min and confirm the message. Watch the customer's order page and the rider's Jobs. Do nothing more for 10 minutes | Accept needs a time. The customer gets a confirmation with the time and sees the estimated arrival. The rider sees the job only after 10 minutes |
| M-78 | Accept one Food order with 25 min and mark it ready early. Accept another with 5 min. Accept a third with Custom | The first shows to riders as soon as it is ready, and the arrival time gets earlier. The second shows to riders at once. The third takes the typed minutes (1 to 120) |
| M-79 | Open the merchant web on the Menu page and place an order. Then accept or decline it. Reload the page and place another before you click anything | The voice says "New order" with beeps on every store page and repeats until you answer. After the reload an orange bar asks you to tap for sound if the browser blocks it |
| M-80 | As the customer, choose Pick-up at checkout, with no rider online. As the restaurant, accept with 5 min, prepare, mark it ready, then tap Collected. Keep a rider online near the store after the order is placed | No address is asked. The fee is ₱5 + ₱5 and there is no delivery fee. The customer sees a ready time, then a ringing alert to come. The rider never sees the job. The order ends as Collected |
| M-81 | After M-80, open History as the restaurant, then Store fees as staff. Record a payment. Make one more pick-up order and tap Customer did not come when it is ready | History shows ₱10 owed to Byahe365. Staff see the store and cannot record more than it owes. After the payment the amount is gone. The cancelled order adds no fee |
| M-82 | In the new Customer APK, open Express. Book a parcel as the recipient: your own name and number as Recipient, another person at the pick-up, Sender pays | The choices are Sender and Recipient, with no "(me)". The order shows Cash paid by Sender |
| M-83 | Book a parcel with a Sender name and phone, and take it with the new Rider APK. Book another and leave both empty. Try a wrong Sender phone | The rider sees Sender with the name and number, and Recipient below it. Without them the booking still works and no Sender line shows. The wrong number is refused on the form |
| M-84 | With one number that is a rider and a customer, open Account in the new Customer APK, then in the new Rider APK. Repeat after an application as a merchant | The Customer app says Customer and lists Delivery rider with its status. The Rider app says Delivery rider and lists Customer. Merchant reads Not approved yet until staff approve it |
| M-85 | With one number, apply as a rider and add the customer role. Send all five papers. As a reviewer, tick Send this one back on the NBI clearance only, with a reason | Identity reviews shows the person one time, with both roles. The rider sees the reason on the NBI only and sends only that. Cash orders already work in the Customer app. After the NBI is approved the rider role opens |
| M-86 | Apply as a store on a new number. Send the papers, but send back the selfie only. Send a new selfie, then review again | The store page asks for ID, selfie and three business papers. In the second review the approved ID shows beside the new selfie, and Approve waits for the face and live checks |
| M-87 | As a manager open Bans, tap Ban a number, enter a test rider's number, pick Rider and a reason. Open the Rider APK, then the Customer APK, with that number | The Rider app shows "You are banned as a rider" with the reason. The Customer app still works, and Account info lists Delivery rider as Banned |
| M-88 | Ban a test store owner as a store owner while an order is waiting. Then lift the ban | The store is hidden and the order is cancelled with a message to the customer. After the lift the store is back without a new review, and the owner switches accepting orders on |
| M-89 | Ban a test number fully. Try to sign in, delete the account, and sign up again with the same number | Every app shows "Your account is banned" and the reason. The new account with the same number is banned too |
| M-90 | On the ban page tap Ask for a review and write a text. As a manager open Bans | The ban shows Asks for a review with the text, and the person cannot ask a second time |
| M-91 | Delete a test account and keep it again. As staff open the person in User management, and a waiting person in Identity reviews | Both show how often the number made and deleted an account. A tap shows the days. It is orange from the second time |
| M-92 | During the 30 days, sign up again with the number of the deleted account | The app says that the number already has an account. After signing in, the person can only keep the old account |
| M-93 | Send a proof of deposit in an order chat. Open the chat in the Customer app, on the store web and as staff (Orders, Read chat), and tap the photo. In the Rider app, tap a photo if the chat shows one. Pinch, double-tap, use the + and - buttons, and the mouse wheel on a computer. Then hold the photo | The photo opens on the full screen, zooms until the reference number is easy to read, and X, Back or Esc returns to the chat. Holding the photo still opens the report menu |
| M-94 | In the Customer app (Android, then iPhone) open My documents and take the live selfie indoors. Do it again outside in the sun, and on a cheap phone | Each step reacts within a few seconds. The screen goes to full brightness and red, green and blue fill the WHOLE screen, also the top bar, about one a second. After that the old brightness is back. If a step does not work, Go on without this step appears after 15 seconds and the selfie is still sent |
| M-95 | New customer number: send a clear ID with the same name as the account, and a full live selfie. Do not review it. Place an order under ₱500, then a second one, then one over ₱500 | Cash on delivery turns on without staff and shows the limits. The first order goes in. The second waits until the first is finished, and the big one is refused, each with a clear message |
| M-96 | As staff open that person in Identity reviews. Check the big photo and the small ones, then approve. For a new rider do the same | Shows Cash orders on, with limit. After approval the limits are gone. The rider needs the video call box, the customer does not |
| M-97 | As a super admin open Identity reviews, tap Change and turn the automatic check off. Then on again. Try the store website on a laptop with a camera: take the live selfie | Off: the customer in M-95 must wait for staff. The laptop finds the face and saves the selfie |
| M-98 | New number: send your own ID and your own live selfie. Then on another number send your ID and the live selfie of ANOTHER person (with their OK) | The first shows You are verified in a few seconds, or goes to staff. The second is sent back with The face ... look different, or goes to staff. It never says verified |
| M-99 | On the number that was sent back, try again until it stops | After 3 times in a day it says Our staff are checking. The person is not locked out |
| M-100 | New rider and new store: open My documents before and after step 1 | Before: the other papers show Opens after step 1. After You are verified: they can be sent, and wait for staff |
| M-101 | Do the live selfie in front of a video of a face on another screen. As staff open the case and read the Face score card | It does not pass by itself. Staff see the score, the screen color on the face and in the eyes, and why it waits. Write down the numbers for real people too: they set the final limits |
| M-102 | As staff send an ID back with Photo problem. As the person send a clear ID again. Do the same on another number with Suspicious | Photo problem: the system checks it and can say You are verified without staff. Suspicious: it goes to staff, and the person never sees the word suspicious |
| M-103 | With the newest app send a clear, close photo of each kind of ID you have (National ID, driver's license, passport, UMID, PhilHealth). As staff open the case | The table shows one row per check with result, limit and Pass, Staff or Fail. ID number says Read. Write down the kind of ID when it says Not read |
| M-104 | With the newest app tap the ID in My documents. Fit the ID in the frame and take the photo. Move the phone on purpose for a second one. For a government ID try Passport too | The frame has the shape of the ID. The next page shows only the ID, upright, with no table around it. The blurry one shows a warning and Take it again. As staff all ID photos have the same size |
| M-105 | Live selfie: look for a way to skip the colors. Then hold the phone away from the face while the colors shine. On another number tap I am sensitive to light changes | There is no off switch. Without the face the app asks to try again and sends nothing. The other number goes to staff, and Approve waits for the video call box |
| M-106 | As super admin on staging open My account and tap Wipe test data. Type wrong words, then WIPE STAGING. Look at the same page as a manager | It shows how much it removes. Wipe now works only with the exact words. After it only super admins are left, fares and settings stay, and old numbers can register again. A manager does not see the button |
| M-109 | As super admin on staging open My account and tap Set up test accounts. Type two numbers and a password. Sign in to the web as the merchant and to the Rider app as the rider. Order from the store with the merchant number in the Customer app (Add customer account). Press the button again. Then wipe and press it once more | Both sign in with no SMS code and are approved. The store is open with 6 items. The own-store order goes through. The second press adds nothing twice. After a wipe the numbers are still filled in |
| M-107 | After the Google step in `supabase/DEPLOY.md`: do step 1 with the new Android app, and with the iPhone app. Then as staff open Identity reviews and look at the row Real phone, real app. Also try an Android emulator | Android phone: Yes (test build). Emulator: Not a normal phone. iPhone: Yes (test build), or a reason in brackets when the way of installing it does not allow the check. Nobody is stopped |
| M-108 | On two numbers: (1) send a blurry ID photo, (2) turn the head too little in the live selfie | The photo goes back at once with what to do, and staff do not get it. After 3 failed tries in a day staff get it |
| M-110 | On an iPhone open the merchant website in Safari and add a photo to a menu item. Add another one from the Android or iPhone app in the chat of an order. Open the store and the chat as the customer | Both photos show, upright and sharp. The logos look the same as before |
| M-111 | New app, not logged in, internet off after it opened: on the log-in page tap Terms and policies and open each one. At sign-up type a name, then tap Terms and Privacy Policy. Log in and open the profile. Do it in the Customer app, the Rider app and the merchant website | Every text opens inside the app and scrolls to the end. Back returns to the sign-up form with the name still there. The Rider app also has the rider agreement, the website the merchant agreement |
| M-112 | New apps on two phones. Log in to the Customer app on phone A, then with the same number on phone B. Then log in again on phone A. Do the same with the Rider app while the rider is online, and with the merchant website on two computers. Also use the Customer app and the Rider app with one number on one phone | The newest login works and says that the other one was logged out. The other phone goes to the log-in page within a few seconds (or when it is opened again) with You are logged out here and the time. It gets no more alerts or calls. The Customer app and the Rider app work together. Staff can still be logged in on two computers |
| M-113 | Merchant website on a computer or tablet with two open orders. As the customer send a message, then call the store. Answer, and accept the other order during the call. Tap the message and write back. Repeat on a phone | A message shows as a small card with a beep, also on the Menu page. The chat and the call open in the bottom right corner, and the orders stay in view and can be accepted. X closes the chat. On a phone the chat and the call open as full pages |
| M-114 | New Customer and Rider apps, on staging. As an executive or super admin open Delivery fares: look at the amounts, then change the convenience fee to ₱7 with a reason. Order food, order from a pasalubong store and book a parcel. Deliver all three as the rider and look at Earnings and Cash to hand in | There is no percentage and no rider share box. Checkout shows Delivery fee, Booking fee ₱5, Convenience fee ₱7 and the total. The rider earns the whole delivery fee, collects the total, and Cash to hand in goes up by ₱12 for each delivery. An order or a shown fee from before the change keeps its amounts. Put the convenience fee back to the approved amount at the end |
| M-115 | New Customer and Rider apps, and both websites in a wide window. Look at the start, log-in, sign-up and forgot password pages. Turn a phone sideways. Open the keyboard on a small, older Android phone and scroll | Photo, glass and outlined logo as in the pictures (helmet logo in the Rider app). Every text is easy to read, every button can be reached, and scrolling is smooth |
| M-116 | Customer app, with location refused or switched off: add an address. Choose the city and barangay, type a house number and street, and tap Find this address on the map. Pick one, move the map to the gate, tap Use this spot and save. Do it again with a street that does not exist, and with only a landmark. Then, in Express, pin a pick-up with the search on the map, typing a street | The app never needs the location. It shows streets and places in that barangay only, and you confirm the spot on the map. The typed house number stays. With no match the map opens at the barangay and says so. The saved address gives a delivery fee. A spot in another barangay or outside the service area is still refused |
| M-117 | As staff open Service areas. As a customer add an address in Calapan, then look for another town, for example Roxas, and put a pin there. Then as staff switch Roxas on, open the address form again, and switch Roxas off | The list shows 15 areas and only City of Calapan is on. The customer can choose only Calapan, and a pin in Roxas is refused with its name. While Roxas is on, its barangays can be chosen; after it is off they are gone |
| M-118 | As staff open Service areas and set the store answer time to 3 minutes. As a customer place a Food order, and do not touch it on the store page. Place a second order and accept it in time. Then set the time back to 10 | After 3 to 4 minutes the first order leaves Live orders and stops ringing. The customer, the store and the chat say that the store did not answer in time. Staff saw it in the late list before that. The second order continues as normal |
| M-119 | On an Android phone with the newest customer and rider apps, get an order notification in each app while another app (for example Instagram) also has one. As a rider, also start a delivery | In the status bar the Byahe365 icon is white, easy to read and about as tall as the other icons, also for the Active delivery notification. It is not a white square |
| M-120 | On the store page open Orders and turn on Auto accept with 15 minutes. As a customer place a Food order. Then close the store page, wait 6 minutes and place another. Open the page again, accept it, and turn the switch off. Place a third order | The first order goes straight to In progress as Auto accepted, the voice plays one time, and the customer sees about 15 minutes. The second and third orders wait for Accept and ring as before |

## Devices

| Group | Devices |
| --- | --- |
| Low-end Android | 2 to 3 GB of memory, Android 10 to 12 |
| Mid Android | Android 14 to 16 |
| iPhone | One small and one recent, once signing is ready |
| Web | Chrome, Edge and Safari at 1366 by 768 and 1920 by 1080 |

## Load, stress and security tests

- Test a local or separate test copy, never production. Do not load test staging without Sherwin's approval.
- The load model and targets are in `docs/flutter-plan/50 Engineering/Scale to 10000 users.md`.
- The security checks before launch are in section 9 of `docs/flutter-plan/50 Engineering/Security plan.md`.

## Release gate

- Every manual case for a launch feature passes on the device list.
- No P1 or P2 bug is open.
- CI is green on the commit that is released.
- Sherwin signs off on staging.

## Change log

- **0.50.3** (2027-01-02, claude-code): M-39 also checks the map after a locked phone
- **0.50.2** (2027-01-02, claude-code): M-39 also checks a rider who stands still and one who rides with a locked phone
- **0.50.1** (2027-01-02, claude-code): M-39 also checks a rider who stands still
- **0.50.0** (2027-01-02, claude-code): M-120 Auto accept
- **0.49.0** (2027-01-02, claude-code): M-119 size of the notification icon
- **0.48.0** (2027-01-02, claude-code): M-118 an order the store never answers
- **0.47.0** (2027-01-02, claude-code): M-117 only Calapan, and opening a town
- **0.46.0** (2027-01-02, claude-code): M-117 whole province
- **0.45.0** (2027-01-01, claude-code): M-33, M-36, M-37, M-43, M-44, M-46, M-51, M-54 extended from the team QA notes (B365-104 to B365-112)
- **0.44.0** (2027-01-01, claude-code): M-14, M-15, M-20, M-22, M-24, M-42, M-48, M-52, M-114 corrected to D46-D61; new M-116
- **0.43.0** (2026-12-30, claude-code): Look of the log-in pages
- **0.42.0** (2026-12-30, claude-code): M-114 fixed delivery fees; M-48, M-55 and M-72 amounts
- **0.41.1** (2026-12-30, claude-code): M-48 with completed orders
- **0.41.0** (2026-12-30, claude-code): M-112 one login per app, M-113 windows over the POS; M-49 and M-62 changed
- **0.40.1** (2026-12-30, claude-code): M-48 every delivery has cash today
- **0.40.0** (2026-12-30, claude-code): M-48 with the near the cash limit button
- **0.39.0** (2026-12-30, claude-code): M-111 terms and policies in the apps
- **0.38.1** (2026-12-30, claude-code): M-109 order with the merchant number
- **0.38.0** (2026-12-30, claude-code): M-110 WebP photos
- **0.37.0** (2026-12-30, claude-code): M-109 test accounts button
- **0.36.0** (2026-12-30, claude-code): M-107 real phone check, M-108 photos that go back without staff
- **0.35.0** (2026-12-30, claude-code): M-106 wipe test data
- **0.34.0** (2026-12-30, claude-code): M-104 ID frame, M-105 colors are a must
- **0.33.0** (2026-12-30, claude-code): M-103 table of checks and ID number reading
- **0.32.1** (2026-12-30, claude-code): M-102 order
- **0.32.0** (2026-12-30, claude-code): M-102 send back with a reason
- **0.31.0** (2026-12-30, claude-code): M-98 to M-101 face match, M-94 full screen colors
- **0.30.0** (2026-12-29, claude-code): M-94 to M-97 live selfie and automatic cash orders
- **0.29.0** (2026-12-29, claude-code): M-93 chat photos open and zoom
- **0.28.0** (2026-12-29, claude-code): M-91 and M-92 use of a number
- **0.27.0** (2026-12-29, claude-code): M-87 to M-90 bans
- **0.26.1** (2026-12-29, claude-code): Removed doubled coverage rows
- **0.26.0** (2026-12-29, claude-code): M-85 and M-86 one identity review per person
- **0.25.0** (2026-12-29, claude-code): M-84 account roles per app
- **0.24.0** (2026-12-29, claude-code): M-83 sender contact on a parcel
- **0.23.0** (2026-12-29, claude-code): M-82 booking a parcel as the recipient
- **0.22.0** (2026-12-29, claude-code): M-80 and M-81 customer pick-up orders and store fees
- **0.21.0** (2026-12-29, claude-code): M-77 to M-79 preparation times and New order voice
- **0.20.0** (2026-12-29, claude-code): M-75 and M-76 pin and address in sync
- **0.19.0** (2026-12-29, claude-code): M-73 and M-74 moving a store
- **0.18.0** (2026-12-29, claude-code): M-70 to M-72 replacing missing items
- **0.17.0** (2026-12-29, claude-code): M-69 job alerts
- **0.16.0** (2026-12-29, claude-code): M-68 calls ring when the app is closed
- **0.15.0** (2026-12-29, claude-code): M-67 rider status in the header
- **0.14.0** (2026-12-29, claude-code): M-64 to M-66 account deletion; M-13 changed
- **0.13.0** (2026-12-29, claude-code): M-63 dark mode for super admins
- **0.12.0** (2026-12-29, claude-code): M-62 POS opens by default
- **0.11.0** (2026-12-29, claude-code): M-61 promotions end when the store owner deletes the account
- **0.10.0** (2026-12-29, claude-code): M-50 rewritten: no confirm step, same route for price and map
- **0.9.0** (2026-12-29, claude-code): M-60 low-credit alert is not repeated
- **0.8.0** (2026-12-28, claude-code): M-59 staff see why a job hand-over is refused
- **0.7.0** (2026-12-28, claude-code): M-58 owner orders from own store
- **0.6.0** (2026-12-28, claude-code): M-56 rider job stays, M-57 rider stays online
- **0.5.0** (2026-12-26, claude-code): M-55 paying the store
- **0.4.0** (2026-12-26, claude-code): M-54 merchant promotions; F-18 coverage
- **0.3.10** (2026-12-26, claude-code): F-18 coverage row
- **0.3.9** (2026-12-26, claude-code): F-12 coverage: progress notification checks
- **0.3.8** (2026-12-26, claude-code): M-52 in-app calls, M-53 relay usage card
- **0.3.7** (2026-12-25, claude-code): M-51 store ratings
- **0.3.6** (2026-12-25, claude-code): M-50 route confirmation and off-route warning
- **0.3.5** (2026-12-25, claude-code): M-49 merchant modes
- **0.3.4** (2026-12-25, claude-code): M-48 rider cash limit and remittance
- **0.3.3** (2026-12-25, claude-code): M-47 staff assign rider and late orders
- **0.3.2** (2026-12-25, claude-code): M-46 in-app notification list
- **0.3.1** (2026-12-25, claude-code): M-45 delivery fares page
- **0.3.0** (2026-12-25, claude-code): F-15 support tickets: automated checks and manual case M-44
- **0.2.0** (2026-12-25, claude-code): Added M-39 and M-43 for live progress notifications. The release gate now uses P1 and P2.
- **0.1.0** (2026-12-25, claude-code): First version, drawn from docs/flutter-plan, AGENTS.md and Sherwin's later decisions.
