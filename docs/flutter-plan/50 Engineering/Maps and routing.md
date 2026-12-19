---
tags: [engineering, maps]
updated: 2026-12-19
---
# Maps and routing

Builds on [[Hex tracking and routes]] (D17). Back-end parts are in [[Backend plan]].

## Goals
1. The fee always uses the **cheapest road route** that a rider can really take.
2. Maps load fast on low-end Android phones and on slow mobile data.
3. Map cost stays near zero at pilot size and grows slowly to 10,000 users.
4. No map service is called directly with a secret key from the app.

## The parts
| Part | Pilot (now) | Production | Why |
|---|---|---|---|
| Base map tiles | Hosted raster tiles (MapTiler or Stadia), key locked to our app IDs and domains | Self-hosted Philippines vector tiles (Protomaps PMTiles file on Cloudflare R2 + CDN) | Public OSM tiles do not allow app traffic. PMTiles is one file, cheap to serve. |
| Map widget | `flutter_map` | `flutter_map` + `vector_map_tiles` | Same widget in the prototype. |
| Routing | Own OSRM server (Docker) with the Philippines extract | Same, 2 servers behind a load balancer | Public OSRM demo allows about 1 request per second. Not for production. |
| Profile | OSRM `car` profile | Own `motorcycle` profile (Lua) | Riders use motorcycles. They can use narrow roads that cars cannot. |
| Geocoding (text → pin) | PSGC address pick + pin drop (as today) | Add Photon (self-hosted) for search | Nominatim public allows 1 request per second and no autocomplete. |
| Reverse geocoding (pin → text) | Server function with cache | Same | Cache by H3 cell. |
| Trail check | H3 res 9 corridor (D17) | Add OSRM `/match` for the final trail | Map matching gives the real km driven. |
| Map data updates | Manual | Weekly job: download Geofabrik extract, rebuild OSRM, swap with no downtime | New roads appear. |

## Routing rules
1. The app never calls OSRM. It calls the edge function `route-quote`.
2. `route-quote` asks OSRM for up to 3 alternatives.
3. It picks the route with the **lowest fee**. When fees are equal, it picks the shorter time.
4. It saves the quote: route id, polyline, km, minutes, fee, cells, expiry (15 minutes).
5. Checkout sends the quote id. The server recomputes nothing at checkout. It checks only that the quote is valid and not expired.
6. The rider confirms a route before pickup (`route-confirm`). The fee is frozen at the quote value. The customer never pays more than the quote.
7. If the rider takes a longer road, the platform does not charge the customer for it. Admin sees the off-route warning.

## Cache
| What | Key | Keep for |
|---|---|---|
| Route quote | H3 res 9 of start + H3 res 9 of end + profile | 24 hours |
| Reverse geocode | H3 res 10 cell | 30 days |
| Tiles | URL | CDN cache, 30 days |

A cache hit means no OSRM call. Most food orders start at the same few restaurants, so the hit rate is high.

## Fallback
| Fails | What happens |
|---|---|
| OSRM is down | Use the cached route. If no cache: straight line × 1.4, flag the order "fee estimated", admin checks it. |
| Tiles are down | Show the list view and addresses. Tracking shows the rider name, status and ETA text. |
| No GPS signal | Keep the last point. Show "Last seen 2 min ago". |

## Rider GPS
| Item | Rule |
|---|---|
| Interval | Every 5 s while moving, every 30 s while stopped |
| Send | Batch: send up to 3 points in one call |
| Battery | Lower accuracy when the battery is under 20% |
| Privacy | GPS only during an active delivery (D19). Delete raw points after 90 days. Keep only the H3 cells and km. |

## Sizing (estimate)
- OSRM with the Philippines extract and the MLD algorithm: about 4 vCPU and 8–16 GB RAM per server.
- 10,000 users ≈ 300 orders per peak hour ≈ fewer than 5 route requests per second. One server is enough. The second server is for safety.

## Tasks
| # | Task | Phase |
|---|---|---|
| M1 | Set up the OSRM Docker server with the Philippines extract. Add a health check. | [[Phase 0 - Setup]] |
| M2 | Write the `motorcycle` profile. Compare 20 real Calapan trips with the `car` profile. | [[Phase 3 - Food]] |
| M3 | Build `route-quote` and `route-confirm` with the quote cache. | [[Phase 3 - Food]] |
| M4 | Get a tile key. Lock it to the app IDs and domains. | [[Phase 0 - Setup]] |
| M5 | Build the PMTiles file for the Philippines. Host it on R2. | Before public launch |
| M6 | Weekly map update job. | After launch |
| M7 | Photon search server. | When users ask for text search |

## Claude picks (Sherwin can change)
- Self-host OSRM instead of a paid routing API.
- MapTiler or Stadia for the pilot tiles, then Protomaps PMTiles.
- See [[Open questions]] Q-M1 to Q-M2.
