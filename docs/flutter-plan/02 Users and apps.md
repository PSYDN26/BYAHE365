---
tags: [users]
updated: 2026-12-19
---
# Users and apps

Each account has one role ([[Accounts and roles]]). Two mobile apps from one code base (D15).

| Role | App | What the user does | In MVP |
|---|---|---|---|
| Customer | **Byahe365** (Android, iOS) | Orders food and pasalubong, books Express parcels, tracks, chats/calls, files tickets | Yes |
| Delivery rider | **Byahe365 Partner** (Android first, iOS-ready) | Goes online, grabs orders from the pool, follows the shortest route, delivers, collects cash | Yes |
| Merchant (restaurant / pasalubong shop) | **Partners web** — POS, FOH or One-phone mode | Menu, hours, orders, item-not-available, deposits, chat with customer | Yes |
| CSR | Partners web | Support tickets, chat reports, deposit disputes | Yes |
| Admin (super, manager, executive) | Partners web | KYC, applications, live orders, riders, homepage, categories, deposit QR, fare config | Yes |
| Event organizer | Web + Partner scanner | Events and ticket scanning | No — later (D11) |
| LGU partner | Web | Tourism reports | No (Could) |
| TNVS driver, errand runner, tour, car rental, activity providers | Partner / web | Other services | No — later (D10, D20) |

## MVP services (D20)
**Food**, **Pasalubong** (souvenir shops) and **Express** (parcel) only. No "coming soon" items in any app.

## Login rule
- Byahe365 accepts only `customer`. Partner accepts only `delivery_rider`. Partners web accepts merchant, CSR and admin roles.
- A wrong role sees one clear message and is logged out.
