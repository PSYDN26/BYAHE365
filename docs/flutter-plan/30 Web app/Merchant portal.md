---
tags: [web, merchant]
role: merchant
updated: 2026-12-19
---
# Merchant portal (Partners web)

Role: `merchant`. One account; each device picks a mode (D30). Full rules for modes, deposits and chat hand-off: [[Merchant POS, FOH, deposit and chat hand-off]].

## Modes
| Mode | Device | Layout |
|---|---|---|
| **POS** | Tablet / computer | Collapsed icon menu · explorer (left) · **live orders (right)**. New orders blink + sound until Accept. No pop-ups. |
| **FOH** | Phone | Deposits · Chats · Profile. Only FOH (and One-phone) calls and confirms deposits. |
| **One-phone** | Phone (small stores) | Orders, Chats, Dashboard, Menu, Profile; new orders show in a top bar, not a pop-up. |
Change mode and Log out: menu rail and Profile, in every mode.

## Screens
| Screen | What it does | Old React file |
|---|---|---|
| Orders | Live list; order detail with Accept / Decline / Preparing / Ready; mark items not available (D24); Cancel (with refund duty after deposit, D29) | `merchant/MerchantOrdersPage`, `MerchantOrderDetailPage` |
| Deposits | Proofs waiting; Confirm / Reject; countdown | new (D27) |
| Chats | Store-phase chats; read-only after hand-off (D28) | new |
| Menu | Categories (add, rename, sort, delete); add/edit item (WebP photo, price, category, available) | `merchant/MerchantMenuPage` |
| Store | Cover + logo upload, up to 3 store categories, hours per day, deposit settings + QR upload | `merchant/MerchantRestaurantPage` |
| Dashboard | Today's orders and cash | `merchant/MerchantDashboard` |
| Profile | Mode, staff devices, log out, log out all devices | new |
| Promotions | Add / pause / end: type auto or voucher, voucher code, start and end date, discount %, items covered; status (scheduled, live, ended). See D39 | new |

## Alerts
[[Alerts and notifications]]. The voice says "New order" on every page until the store answers (D49). The browser must allow sound: ask once ("Turn on sound"). No action on a new order in 3 minutes → admin alert.
