---
tags: [engineering, performance]
updated: 2026-12-19
---
# Scale to 10,000 users

## Target
The system works with **10,000 active users on the same day**, and passes a stress test with **10,000 users online at the same time**.

## Load model (estimate)
| Item | Value | Why |
|---|---|---|
| Users online at peak | 10,000 (stress) / 1,500 (normal peak) | Stress test is 6× the normal peak |
| Orders per peak hour | 600 | 10 per minute |
| Riders online | 500 | |
| Rider GPS writes | 500 riders ÷ 5 s × batching 3 = **~35 calls/s** | [[Maps and routing]] |
| Realtime connections | up to 10,000 | Each open tracking or merchant screen |
| Route quotes | < 5/s (most are cache hits) | |
| Chat messages | ~20/s at peak | |
| API calls total | ~300/s at stress | Browse + order + GPS + chat |

## Service levels (SLO)
| Measure | Target |
|---|---|
| API p95 time | < 300 ms (reads), < 600 ms (writes) |
| Error rate | < 0.5 % |
| Order status push | Arrives in < 5 s for 95 % |
| Uptime | 99.5 % per month in the pilot, 99.9 % after |
| App cold start | < 3 s on a low-end Android phone |

## What we do
### Database
1. Paid Supabase plan with a compute size that fits the load test. Turn on point-in-time recovery.
2. Use the connection pooler (Supavisor, transaction mode) for edge functions.
3. Index every foreign key and every column in a `WHERE` on hot paths (orders by store + status, orders by rider + status, chat by order + created_at).
4. Partition `delivery_trail` and `chat_messages` by month.
5. Keep hot reads small: list screens get 20 rows per page, with cursor pagination.
6. Use a read replica for admin reports when admin queries slow down the main database.

### Edge functions
1. No heavy work in the request. Push, emails and reports go to the outbox and a job ([[Backend plan]]).
2. Cache public data (restaurants, menus, categories) at the CDN for 60 s.
3. Timeouts: 10 s per external call (OSRM, push, calls provider).

### Realtime
1. One channel per order or per store. Never a global channel.
2. Check the plan limit for Realtime connections and messages. Buy the add-on before the stress test, not after.
3. Fallback polling every 30 s.

### App
1. Images: WebP, 3 sizes, CDN, cached on the phone.
2. Menus and restaurant lists cached on the phone for 5 min.
3. Back-off on retry: 1 s, 2 s, 4 s, 8 s, then stop and show "Retry".

### Maps
OSRM: 2 servers. Tiles: CDN. See [[Maps and routing]].

## Load tests (k6)
| # | Scenario | Pass when |
|---|---|---|
| LT1 | 1,500 users browse + 10 orders/min for 30 min | All SLOs pass |
| LT2 | Ramp to 10,000 users online (Realtime open) over 15 min | Error < 1 %, p95 < 800 ms |
| LT3 | 500 riders send GPS for 30 min | No queue growth, DB CPU < 70 % |
| LT4 | Spike: 200 orders in 1 min (lunch rush) | No lost or double order ([[No double actions]]) |
| LT5 | Soak: normal peak for 8 h | No memory growth, no slow-down |

Run LT1–LT5 on **staging** with the same plan size as production. Never on production.

## Monitoring
| Tool | Watches |
|---|---|
| Supabase dashboard + log drains | DB CPU, connections, slow queries |
| Sentry (app + edge functions) | Crashes, errors, slow screens |
| Uptime check (every 1 min) | API, OSRM, web app, tiles |
| Alerts to Sherwin's phone | Error rate > 2 % for 5 min, DB CPU > 80 %, OSRM down |

## Cost check
Write the monthly cost for 1,000 / 10,000 / 50,000 users before launch: Supabase, Realtime add-on, OSRM servers, tiles/CDN, calls provider, push, Sentry. See [[Open questions]] Q-P1.

## Tasks
| # | Task | Phase |
|---|---|---|
| P1 | Indexes + pagination on all list endpoints | [[Phase 3 - Food]] |
| P2 | k6 scripts LT1–LT5 in the repo | [[Phase 6 - Test and launch]] |
| P3 | Sentry + uptime + alerts | [[Phase 0 - Setup]] |
| P4 | Run the load tests on staging and fix | [[Phase 6 - Test and launch]] |
| P5 | Cost sheet | [[Phase 6 - Test and launch]] |
