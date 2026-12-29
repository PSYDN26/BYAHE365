---
tags: [scope]
updated: 2026-12-19
---
# MVP scope (MoSCoW)

M = Must. S = Should. C = Could. W = Won't (not in MVP).
Base list approved by Sherwin 2026-12-16; updated with D20–D30. Services: Food, Pasalubong, Express only (D20). Cash only (D6). No tickets (D11).

## Customer — Byahe365 app
| Feature | MoSCoW | Ref |
|---|---|---|
| Sign up (phone OTP), log in, profile, delete account | M | [[Accounts and roles]] |
| Saved addresses with map pin (PSGC) | M | |
| Food + Pasalubong: browse by store category, store page, cart, checkout (cash) | M | D26 |
| "If an item is not available": remove / call me | M | D24 |
| Large-order deposit: QR in chat, proof upload, cash due | M | D27 |
| Express parcel: cheapest-route fee, size add-on, payer | M | D22 |
| Live tracking on hex map | M | D17 |
| Chat + in-app call with store, then rider (hand-off) | M | D23, D28 |
| Report / block in chat | M | Apple rule |
| Push + inbox | M | D7 |
| File a support ticket | M | D29 |
| Activity / order history | M | |
| Homepage (hero, deals, featured food) | M | D21 |
| Ratings and reviews | S | feeds D21 score |
| Help & Support (contacts) | M | |
| Coupons, feed, wallet/QR pay, online payment | W | D6, D20 |

## Rider — Partner app
| Feature | MoSCoW |
|---|---|
| Apply + KYC (ID, licence, OR/CR) | M |
| Online / offline, location notice | M |
| Order pool: grab an order (first wins) | M |
| Shortest route on the map (no confirm, D42), hex tracking, off-route warning | M |
| Background GPS during active delivery | M (D19) |
| Chat + call with customer after pick-up | M |
| Cash due, cash-on-hand limit, remit | M |
| New-order sound alert | M |
| History and earnings | S |
| Nearest-rider offers (instead of only pool) | C (later) |

## Merchant — Partners web
| Feature | MoSCoW |
|---|---|
| Modes: POS (split screen, blink until Accept), FOH (phone), One-phone (top bar) | M (D30) |
| Orders: accept / decline / preparing / ready; mark item not available | M |
| Menu: categories, add/edit item with WebP photo upload | M (D25) |
| Store: cover/logo upload, up to 3 store categories, hours per day | M |
| Deposit settings + QR upload (admin approval) + confirm proofs | M (D27) |
| Cancel after deposit (creates refund duty + ticket) | M (D29) |
| Dashboard (today's orders, cash) | S |
| Sales reports | C |

## Admin and CSR — Partners web
| Feature | MoSCoW |
|---|---|
| Users, KYC, partner applications | M |
| Live orders monitor + late alerts | M |
| Riders and manual assignment | M |
| Homepage manager (manual / automatic) | M (D21) |
| Store categories list | M (D26) |
| Deposit QR approval | M (D27) |
| Support tickets (CSR) | M (D29) |
| Chat reports | M (D23) |
| Fare config | M (D22) |
| Roles and permissions | M |
| Audit log | M ([[Security plan]]) |
| Organizations | S |
| Pitch decks, architecture explorer | W (stay in old React app) |

## Later
Tickets and scanner (D11), LGU reports, rides, errands, tours, rentals, activities.
