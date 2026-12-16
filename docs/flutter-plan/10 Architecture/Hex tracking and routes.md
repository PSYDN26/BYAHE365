---
tags: [architecture, maps]
updated: 2026-12-16
---
# Hex tracking and routes

Decision: [[01 Decisions]] D17.

## Why
A straight line from A to B is too short. The fare and fee must use the road the rider really takes. Hexes make the GPS trail easy to check and to store.

## Rules
| Item | Value |
|---|---|
| Grid | Uber H3, resolution 9 (edge about 174 m) |
| Route source | OSRM (self-host for production). Show up to 2 options. |
| Confirm | Rider picks a route and taps Confirm before pickup. |
| Corridor | Route cells + 1 ring on each side. |
| Off-route | Warning when the rider is 2 or more hexes away. Admin sees it. |
| GPS | Every 5 s during delivery. Save each point and its H3 cell. |
| Fee | `FareConfig`: base 49 for first 2 km + 12 per km (placeholder). Uses confirmed route km. |
| Route match | Percent of trail cells inside the corridor. Shown to rider and admin. |

## Backend work (later)
- Supabase: `h3-pg` extension, table `delivery_routes` (order, polyline, km, cells) and `delivery_trail` (order, ts, lat, lng, cell).
- Edge function `route-confirm` saves the route and freezes the fee.
- Fee formula stays in one table so Sherwin can change it without an app update.
