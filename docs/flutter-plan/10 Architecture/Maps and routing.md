---
tags: [architecture, maps, plan]
updated: 2026-12-19
status: proposed
---
# Maps and routing (production plan)

This note is the production plan for maps, search, routes and fees.
The hex rules stay in [[Hex tracking and routes]]. The cheapest-route rule is [[01 Decisions]] D22.

## 1. The parts

| Part | Pick | Why |
|---|---|---|
| Map tiles | **Protomaps PMTiles** file of the Philippines, on **Cloudflare R2** behind our domain (`maps.byahe365.com`). Flutter: `flutter_map` + vector tile layer. | The public OSM tile server has no SLA and blocks heavy or commercial use. One static file on R2 is cheap and fast. |
| Tiles (fallback) | MapTiler or Stadia key, switched on by remote config only if R2 fails. | Second source. |
| Routing | **OSRM**, self-hosted, our own profile. | OSRM can use `weight_name = distance`, so the "best" route is the **shortest road km** = cheapest fee (D22). |
| Place search | Pilot: **PSGC lists + map pin + saved addresses** (no search server). Public launch, if needed: **Photon** self-hosted. | No per-search fee. Works offline from Google. |
| Hex grid | Uber **H3 res 9**. App: `h3_flutter`. Server: `h3-js` in Edge Functions; cells stored as text/bigint columns (Supabase has no `h3-pg`, checked 2026-12-19). | Same as [[Hex tracking and routes]]. |
| Distance in DB | **PostGIS** (`geography`) for "stores near me" and service area. | Fast radius queries with an index. |

## 2. Servers
> **Decided (D35): the routing server runs on Cloudflare Containers**, not a separate VPS. Pilot: one container (`basic`, 1 GiB) with only the Oriental Mindoro map, no Photon. A Cron Worker keeps it awake 6 AM–11 PM Manila; it may sleep at night (first route after sleep takes a few seconds). The VPS table below is the fallback option only.


| Server | Size (start) | Where |
|---|---|---|
| `routing-1` | 2 vCPU, 4 GB RAM VPS | Singapore region (near Supabase) |
| `routing-2` | Same, second VPS | For failover. Add before public launch. |

Each VPS runs Docker: OSRM (2 profiles), Photon, and Caddy (HTTPS).
Cloudflare sits in front: WAF, rate limit, cache.
The whole Philippines OSM file is small. Mindoro alone is tiny. One small VPS answers hundreds of routes per second.

## 3. Route profiles

| Profile | Use | Weight |
|---|---|---|
| `moto-cheapest` | Fee and rider pay (food, pasalubong, express) | Distance only (shortest road km). Roads a motorcycle may use. |
| `moto-fast` | ETA shown to customer, rider navigation hint | Time |

Rule: the **fee always comes from `moto-cheapest`**. The rider may drive another road. The fee does not change (D22).

## 4. Fee quote flow (server decides, never the app)

1. App sends pickup and drop-off pins to `quote-create`.
2. Server checks both pins are inside the **service area polygon** (Oriental Mindoro first).
3. Server calls OSRM `moto-cheapest`. It gets km and the route line.
4. Server computes the fee from the `fare_config` table.
5. Server saves a `fee_quotes` row: id, user, pins, km, fee, polyline, H3 cells, `expires_at` = now + 10 min.
6. App shows the fee. The order uses `quote_id`. The server ignores any fee or km that the app sends.
7. Expired quote: the server makes a new quote and shows the new fee before the order.

## 5. Route cache
- Key: pickup H3 res 10 cell + drop-off H3 res 10 cell + profile + `fare_config` version.
- Keep 24 h in table `route_cache`. Most food orders repeat the same store-to-barangay pairs.

## 6. Rider location
| Item | Rule |
|---|---|
| Send rate | Every 5 s while the rider has an active order. Every 30 s while online with no order. Off when offline. |
| Live channel | Supabase Realtime **Broadcast**, private channel `order:<id>`. Only the customer, rider and admin of that order can join. |
| Save to DB | Batch: the app sends 6 points (30 s) in one call to `trail-append`. |
| Off-route | Server checks the cell against the corridor. 2+ hexes off = warning to admin ([[Hex tracking and routes]]). |
| Fake GPS | Reject mock locations (Android `isMocked`). Flag speed jumps over 120 km/h. Flag the rider for admin. |
| Keep data | Trail points 90 days, then delete. Keep the summary (km, match %) with the order. |

## 7. Rider matching
MVP: the **order pool** (riders grab; first wins). Later (Could): offers to the nearest riders:
1. Find online riders within 5 km by PostGIS.
2. Ask OSRM `table` for road time from each rider to the store.
3. Offer to the nearest 3 riders, one at a time, 30 s each. First accept wins (see [[No double actions]]).

## 8. Fallback when routing is down
| Case | Action |
|---|---|
| `routing-1` down | Cloudflare sends traffic to `routing-2`. |
| Both down | Show "Delivery fee check is busy. Try again in a minute." Do not guess a fee. Alert Sherwin. |
| Tiles down | Switch the tile URL from remote config to the fallback key. |

## 9. Map data updates
- Download the new Philippines OSM file from Geofabrik each month.
- Rebuild OSRM and Photon on `routing-2`, test 20 known routes, then swap.
- Sherwin can report a wrong road. We fix it in OpenStreetMap itself, then it comes in next month.

## 10. Attribution
Show "© OpenStreetMap contributors" on every map (licence rule).

## Done when
- 20 test routes in Calapan give the same km as a manual check (±3%).
- Fee in the app = fee in the DB for every test order.
- p95 route time < 300 ms through Cloudflare.

Related: [[Back-end plan]], [[Scale to 10000 users]], [[Security plan]].
