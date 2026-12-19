---
tags: [architecture, maps]
updated: 2026-12-19
---
# Hex tracking and routes

Decisions: [[01 Decisions]] D17 (hex tracking), **D22 (cheapest route for every fee)**. Servers and fee quotes: [[Maps and routing]].

## Why
A straight line from A to B is too short. Fees use real road km. Hexes make the GPS trail easy to check and store.

## Rules
| Item | Value |
|---|---|
| Grid | Uber H3, resolution 9 (edge about 174 m) |
| Fee route | **Cheapest (shortest road km)** from OSRM `moto-cheapest`, computed by the server in a fee quote. The rider may drive another road; the fee stays the same (D22). |
| Rider route confirm | Before pick-up the rider sees the cheapest route and taps Confirm. This sets the tracking corridor, not the fee. |
| Corridor | Route cells + 1 ring on each side |
| Off-route | Warning when the rider is 2+ hexes away. Admin sees it. |
| GPS | Every 5 s during a delivery; every 30 s when online with no order; off when offline. Sent in batches of 6. |
| Fee formula | `fare_config` table (base for first 2 km + per km; placeholder 49 + 12/km). Admin edits it without an app update. |
| Route match | Percent of trail cells inside the corridor. Shown to rider and admin. |

## Database
Cells computed with `h3-js` in Edge Functions (Supabase has no `h3-pg`); tables `fee_quotes`, `route_cache`, `delivery_trail` (monthly partitions, 90 days). Details: [[Back-end plan]] §5.
