---
tags: [scope]
---
# MVP scope (MoSCoW)

M = Must. S = Should. C = Could. W = Won't (not in MVP).
Values are Claude's defaults, approved by Sherwin on 2026-12-16. Changes from Sherwin are marked ★.

> **This sprint has no tickets** ([[01 Decisions]] D11). All ticket rows are moved to the next sprint.
Form: https://claude.ai/artifact/9ULrbkP66HanM17mWuFdGK

## Customer — mobile
| Feature | MoSCoW |
|---|---|
| Sign up, login, profile | M |
| KYC (ID upload and status) | M |
| Saved addresses with map pin (PSGC) | M |
| Food: browse, cart, checkout | M |
| Food: live tracking with map | M |
| Tickets: browse and buy ★ | Next sprint |
| My tickets with QR code ★ | Next sprint |
| Push notifications ★ | M |
| In-app notification inbox ★ | M |
| Activity / order history | S |
| Reviews and ratings | C |
| Coupons | C |
| Community feed | W |
| Wallet / QR pay ★ | W |
| Online payment (GCash, card) ★ | W — cash only |

## Delivery rider — mobile
| Feature | MoSCoW |
|---|---|
| Go online / offline | M |
| Order pool: grab an order | M |
| Delivery flow with map and GPS | M |
| New-order alert with sound ★ | M |
| Background location | S |
| Delivery history | S |
| Earnings page (cash collected) | S |

## Event organizer — next sprint ★
| Feature | App | MoSCoW |
|---|---|---|
| Events and ticket types | Web | M |
| Bookings list | Web | M |
| Ticket scanner ★ | Mobile | M |
| Event analytics | Web | C |

## Merchant — web
| Feature | MoSCoW |
|---|---|
| Restaurant profile and address | M |
| Menu editor | M |
| Incoming orders: accept, prepare, ready | M |
| Loud new-order alert (sound + browser notification) ★ | M |
| Business hours | S |
| Sales reports | C |
| Mobile alert app for merchants | W (later) |

## Admins — web
| Feature | MoSCoW |
|---|---|
| Users and KYC review | M |
| Roles and permissions | M |
| Partner applications | M |
| Live orders monitor | M |
| Riders and manual assignment | M |
| Late-order (SLA) alerts ★ | M |
| Organizations | S |
| Audit log | S |
| Pitch decks, architecture explorer | W (stay in old React app) |

## Not in MVP
LGU reports (C). Rides, errands, tours, rentals, activities (W).
