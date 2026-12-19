---
tags: [mobile, rider]
role: delivery_rider
updated: 2026-12-19
---
# Rider app (Byahe365 Partner)

Role: `delivery_rider`. Separate app from the customer app (D15). Android first, iOS-ready.

## Bottom menu
Home · Pool · History · Profile

## Screens
| Screen | What it does | Old React file |
|---|---|---|
| Apply + KYC | New account, ID, selfie, licence, OR/CR, consent | partner apply |
| Location notice | Explains background GPS before the system prompt (D19) | new |
| Home | Online/offline, active delivery card, today's count and cash on hand | `rider/RiderHomePage` |
| Pool | Ready orders nearby; **Grab** (first wins, [[No double actions]]) | `rider/RiderPoolPage` |
| Route confirm | Cheapest route shown; rider taps Confirm before pick-up | new (D17, D22) |
| Delivery | Hex map, off-route warning, Picked up → Delivered, **cash due** (deposit deducted), chat/call with customer after pick-up | `rider/RiderDeliveryPage` |
| Cash and remit | Cash on hand, limit, remit history | new |
| History | Past deliveries and earnings | `rider/RiderHistoryPage` |
| Profile | Vehicle, KYC status, Help, log out, delete account | — |

## GPS
Every 5 s during a delivery, 30 s when online with no order, off when offline. Batches of 6. Mock GPS blocked. See [[Maps and routing]] §6.

## Alerts
New order in pool: loud sound + push. Late order: push. Incoming call: full-screen. See [[Alerts and notifications]].

## Clean-up from old app
Pool is primary. Old pending-offer calls are removed ([[Backend changes]]).
