---
tags: [engineering, performance, plan]
updated: 2026-12-19
status: proposed
---
# Scale to 10,000 users

## What "10,000 users" means here
We plan for the hard case: **10,000 people online at the same time.** That also covers 10,000 daily users with room to grow.

## Load model (numbers to test against)
| Item | Normal peak (lunch, dinner) | Test target (stress) |
|---|---|---|
| People online at once | 1,500 | **10,000** |
| Orders per hour | 600 | 3,000 |
| Riders online | 300 | 1,000 |
| GPS messages per second | 60 | 200 |
| API calls per second | 150 | 1,500 |
| Realtime connections | 800 | 4,000 |

## Limits we must stay under (Supabase Pro, checked Dec 2026)
| Limit | Pro value | Our plan |
|---|---|---|
| Realtime connections | 10,000 | Connect only on live screens (tracking, POS, rider online, chat). Others use push. Target < 4,000. |
| Realtime messages/s | 2,500 | GPS batched; < 300/s at stress. |
| Pooler connections | Small 400 · Medium 600 · Large 800 | Functions use the pooler (transaction mode). |
| Edge Function calls | 2 M/month included, then $2/M | ~3–5 M/month at 10k daily users. |
| Monthly active users | 100,000 included | OK |

## Server size and cost
See [[Lean budget]] (updated Dec 19): about **$30–35/month for the pilot** and **$50–65/month at ~10,000 users**, plus SMS. Load tests decide when to step up.

## Rules that keep it fast
### Database
1. An index for each common filter: `orders(store_id, status, created_at)`, `orders(customer_id, created_at)`, `orders(rider_id, status)`, GiST on store location.
2. No `SELECT *`. Every list has a page size (20) and uses "load more" by `created_at`.
3. Heavy tables by month: `delivery_trail`, `order_events`, `chat_messages`.
4. Slow query log on. Any query over 100 ms gets fixed.
5. Dashboards read from summary tables updated by pg_cron every 5 min, not from live counts.

### Cache
| Data | Where | Time |
|---|---|---|
| Images | Cloudflare CDN | 30 days (new file name on change) |
| Homepage, store list, menus | Cloudflare edge cache + app memory | 60 s |
| Routes | `route_cache` table | 24 h |
| Map tiles | CDN + app disk cache | 30 days |

### App
- Retry with backoff and jitter (1 s, 2 s, 4 s, max 3). No retry storms.
- Images sized for the screen (WebP thumbnails 200 px in lists).
- Close realtime channels when the screen closes.
- Push instead of polling.

### Protection
- Rate limits per user and per IP at Cloudflare and in functions.
- Queue for push and heavy jobs, so a spike waits instead of failing.
- Feature flags to turn off non-core parts (homepage suggestions, chat images) in an emergency.

## Load test plan (k6)
| Test | What | Pass |
|---|---|---|
| Browse | 10,000 virtual users open home, store, menu | p95 < 300 ms, errors < 0.5% |
| Order spike | 3,000 orders in 1 h with checkout, accept, deliver | p95 write < 800 ms, 0 double orders |
| Rider GPS | 1,000 riders sending every 5 s for 30 min | No message loss > 1%, customer map lag < 3 s |
| POS | 300 stores with POS open, new orders arriving | New order shows < 2 s |
| Soak | Normal peak for 4 h | No memory or connection leaks |
| Failover | Stop `routing-1` during the order test | Orders continue |

Run on a **staging copy** with the same compute size. Never on production.

## Targets (SLOs)
| Item | Target |
|---|---|
| API uptime | 99.5% per month |
| Read p95 | < 300 ms |
| Write p95 | < 800 ms |
| New order to merchant | < 2 s |
| Crash-free sessions | ≥ 99.5% |

## Monitoring
- Sentry (app + functions): crashes and errors.
- Supabase reports: CPU, connections, slow queries.
- Uptime check every 1 min on API, routing, web app.
- Alerts to Sherwin's phone: down, error rate > 2%, CPU > 80%, queue backlog > 500.

Related: [[Back-end plan]], [[Maps and routing]], [[QA and testing]], [[Deployment and release]].
