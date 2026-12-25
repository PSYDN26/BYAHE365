---
tags: [mobile, customer]
role: customer
updated: 2026-12-19
---
# Customer app (Byahe365)

Role: `customer`. Scope: [[03 MVP scope (MoSCoW)]]. Look: the prototype (teal build), which matches the React screens 1:1 except agreed changes.

## Bottom menu
Activity · Food · **Home** (center) · Express · Profile

## Screens
| Screen | What it does | Old React file |
|---|---|---|
| Splash, sign-in, sign-up, OTP | White 60/30/10 screens with a local-spot photo; phone + password; OTP | `SplashPage`, `LoginPage`, `RegisterPage` |
| Home | Hero (admin-managed), search, service tiles (Food, Pasalubong, Express), featured deals, featured food | `HomePage` |
| Food / Pasalubong list | Stores by category chips (admin list, D26), open/closed | `food/FoodPage` |
| Store | Cover, logo, hours, menu by category, item photos | `food/RestaurantPage` |
| Cart and checkout | Address pin, notes, "If an item is not available" (remove / call me), deposit notice for large orders, fee quote, **cash** total | `food/CartPage` |
| Express booking | Pick-up and drop-off pins, size S/M/L, payer (sender/recipient), cheapest-route fee | new |
| Order tracking | Status steps, hex map with rider, deposit box + countdown, item removed notice, chat/call, file a ticket | `food/OrderTrackingPage` |
| Chat | Store phase then rider phase (D28), deposit card + "Add proof of deposit", report, block | new |
| Activity | Active and past orders | `food/MyOrdersPage` |
| Inbox | All notifications | `NotificationsPage` |
| Profile | Name, addresses, privacy (export/delete), Help & Support, log out | `ProfilePage` |

## Removed (D20)
Persona switch and "Your roles" (under D38 the app opened decides the role, so no switch is needed), Feed, QR, Coupons, Wallet, Tickets, Car, Mart, Dine Out, Bills, hotel promos.

## Alerts
[[Alerts and notifications]]. Ask for push permission after the first order.
