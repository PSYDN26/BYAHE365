---
tags: [mobile, rider]
role: delivery_rider
---
# Rider app

Role: `delivery_rider`. App: mobile (same app as the customer, different home).

## Bottom menu
Home · Pool · History · Profile

## Screens
| Screen | What it does | Old React file |
|---|---|---|
| Rider home | Online / offline switch. Active delivery card. Today's count and cash. | `pages/rider/RiderHomePage.tsx` |
| Pool | Orders ready in the rider's city. "Grab" button. | `pages/rider/RiderPoolPage.tsx` |
| Delivery | Map with pickup and drop-off. Buttons: Picked up → On the way → Delivered. Shows cash to collect. | `pages/rider/RiderDeliveryPage.tsx` |
| History | Past deliveries and cash collected. | `pages/rider/RiderHistoryPage.tsx` |
| Profile | Vehicle, KYC status, logout. | — |

## Alerts
- New order in pool: loud sound and push. See [[Alerts and notifications]].
- Late order: push.

## GPS
- Send location every 10 seconds while online. Send every 5 seconds during a delivery.
- Use the old `rider-location-update` function.
- Background GPS is Should. Check Google Play and App Store rules first.

## Clean-up
Use the pool only. Remove the old pending-offer calls (`rider-pending-offers`, `rider-respond`).
