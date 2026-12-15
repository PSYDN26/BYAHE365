---
tags: [mobile, customer]
role: customer
---
# Customer app

Role: `customer`. App: mobile. Scope: [[03 MVP scope (MoSCoW)]].

## Bottom menu
Home · Food · Tickets · Inbox · Profile

## Screens
| Screen | What it does | Old React file |
|---|---|---|
| Splash | Shows the logo. Checks the saved login. | `pages/SplashPage.tsx` |
| Login / Register | Email or phone and password. | `pages/LoginPage.tsx`, `RegisterPage.tsx` |
| Home | Service cards (Food, Tickets). Active order banner. | `pages/HomePage.tsx` |
| Food list | Restaurants near the user. Search. | `pages/food/FoodPage.tsx` |
| Restaurant | Menu. Add to cart. | `pages/food/RestaurantPage.tsx` |
| Cart and checkout | Address, notes, **Cash on delivery** only. | `pages/food/CartPage.tsx` |
| Order confirmed | Order number and status. | `pages/food/OrderConfirmPage.tsx` |
| Order tracking | Status steps. Rider on the map. | `pages/food/OrderTrackingPage.tsx` |
| My orders | Past and active orders. | `pages/food/MyOrdersPage.tsx` |
| Events list | Published events. | `pages/tickets/TicketsPage.tsx` |
| Event detail | Ticket types and prices. | `pages/tickets/EventDetailPage.tsx` |
| Ticket checkout | Quantity. **Pay at the door / cash** — see [[Open questions]] Q2. | `pages/tickets/CheckoutPage.tsx` |
| My tickets | List and QR code. | `pages/tickets/MyTicketsPage.tsx`, `QRViewerPage.tsx` |
| Inbox | All notifications. Mark as read. | `pages/NotificationsPage.tsx` |
| Profile | Name, photo, logout. | `pages/ProfilePage.tsx` |
| KYC | Upload ID. See status. | `pages/ProfilePage.tsx` (KYC part) |
| Addresses | Saved addresses with map pin. | `components/AddressPicker.tsx` |

## Alerts
See [[Alerts and notifications]]. Ask for push permission after the first order, not at first launch.

## Remove from old app
Persona switch, Feed, Coupons, Wallet/QR pay page.
