---
tags: [architecture, backend, plan]
updated: 2026-12-19
status: proposed
---
# Back-end plan

This note is the production plan for the server side.
Small changes to today's functions stay in [[Backend changes]].

## 1. Big picture

```
Apps (Flutter mobile + web)
   │ HTTPS only
   ▼
Cloudflare (api.byahe365.com) ── WAF, rate limit, bot check, cache for public reads
   │
   ▼
Supabase (Pro plan, Singapore)
   ├─ Edge Functions (TypeScript)  ← all writes go here
   ├─ Postgres (+ PostGIS, pg_cron, pgmq queues, pg_partman; H3 via `h3-js` in functions)
   │     └─ business rules in SQL functions, inside one transaction
   ├─ Realtime (Broadcast, private channels)
   └─ Storage (WebP images: public bucket + private bucket)
   │
   ├─ Routing VPS (OSRM; place search later)  → see [[Maps and routing]]
   └─ Firebase Cloud Messaging     → push
```

## 2. One project or many — DECIDED: one new project (D33)
Today Core and Food are separate Supabase projects ([[01 Decisions]] D9).

| Option | Good | Bad |
|---|---|---|
| **A. Merge Core + Food into one project** (Claude recommends) | One login check. One transaction can touch user + order + payment. One backup. One bill. Easier to scale and test. | One-time move of Food tables (schema `food`). |
| B. Keep separate | No move. | No cross-project transaction. Double cost and work for every environment (dev, prod). Harder joins. |

Recommended way: a **new** Supabase project for production with Core + Food inside. See [[Database options]].

Tickets stays out of this sprint (D11). It can join later as schema `tickets`.

## 3. Rules for every write
1. The app calls an **Edge Function**. The app never writes a table directly.
2. The function checks the Supabase Auth session and the role.
3. The function checks the input with a schema (`zod`). Bad input = HTTP 400.
4. The function calls **one SQL function** (RPC). That function does all the changes in **one transaction**.
5. The function needs an `Idempotency-Key` header for each create or change. See [[No double actions]].
6. Errors use one shape: `{ code, message, details }` (RFC 9457 style).

Reads: the app may read some tables directly with **RLS** on (menus, own orders). Every table has RLS on, deny by default.

## 4. Order state machine
One table `order_status_rules` lists the allowed moves. One SQL function `order_move(order_id, from, to, actor, key)` does every move.

| From | To | Who |
|---|---|---|
| placed | awaiting_deposit | system (large order, D27) |
| awaiting_deposit | placed | FOH/POS (deposit confirmed) |
| placed | accepted / declined | merchant (POS or FOH) |
| accepted | preparing → ready | merchant |
| ready | picked_up | rider |
| picked_up | delivered | rider |
| any active | cancelled | customer (before accept), merchant, system (30 min no deposit), admin |

The function uses `UPDATE … WHERE id = $1 AND status = $from`. If 0 rows change, someone else moved it first. It returns "already done".
Each move writes one row to `order_events` (audit trail and the source for push).

## 5. Main tables (new or changed)

| Table | Key fields | Note |
|---|---|---|
| `fee_quotes` | id, user, km, fee, polyline, cells, expires_at | [[Maps and routing]] |
| `fare_config` | version, base, per_km, size add-ons | Admin edits. Old versions kept. |
| `orders` | + quote_id, version, deposit, deposit_status, if_missing, cash_due | `version` for safe updates |
| `order_events` | order, from, to, actor, at | Insert only |
| `idempotency_keys` | key, user, route, request_hash, status, response, expires_at | [[No double actions]] |
| `chat_threads`, `chat_messages` | order, phase (store/rider), sender, kind, body, image | D28. RLS by phase. |
| `support_tickets` | order, by, type, status, csr | D29 |
| `deposit_qr` | merchant, image, account, status | D27, admin approves |
| `store_categories`, `store_category_links` | max 3 per store (check in SQL) | D26 |
| `device_tokens` | user, token, app, platform | Push |
| `notifications_outbox` | event, user, payload, status, tries | Push queue |
| `delivery_trail` | order, ts, lat, lng, cell | Partition by month, keep 90 days |
| `audit_log` | actor, action, target, before, after, ip | Admin and money actions |
| `remote_config` | key, value | Feature flags, min app version, tile URL |

## 6. Background jobs (server, not app)
The prototype uses app timers. Production uses the server, so jobs run even when phones are off.

| Job | Tool | When |
|---|---|---|
| Deposit reminder in chat | pg_cron every 1 min | 5, 10, 15, 20, 25 min after the request (D27) |
| Auto-cancel no deposit | pg_cron every 1 min | 30 min |
| Rider offer timeout | pgmq with delay | 30 s per offer |
| Send push | pgmq worker (Edge Function) | Each `order_events` row |
| Delete old trail and chat images | pg_cron daily | By retention rules ([[Security plan]]) |
| Expire quotes and idempotency keys | pg_cron hourly | |

Every job handler is safe to run twice. See [[No double actions]].

## 7. Realtime
| Use | Way |
|---|---|
| Rider GPS to customer | Broadcast on private channel `order:<id>` |
| New order to merchant POS/FOH | Broadcast on `store:<id>` (sent by the `order_events` trigger) + push |
| Chat messages | Broadcast on `chat:<order>` + save to `chat_messages` |
| Everything else | Pull on screen open + push |

We do not use "Postgres changes" for busy tables. Broadcast scales better.
Apps open a realtime connection only on screens that need it. See [[Scale to 10000 users]].

## 8. Storage
| Bucket | Public? | What |
|---|---|---|
| `public-images` | Yes, via Cloudflare cache | Menu items, store logos and covers, homepage hero |
| `private` | No. Signed URL, 5 min. | KYC IDs, deposit proofs, deposit QR before approval, chat images |

Upload rules: WebP only (D25), max 2 MB, server checks the file bytes, removes location data.

## 9. Push (FCM)
1. A status move writes `order_events`.
2. A trigger puts one job per person in the outbox queue.
3. The worker sends FCM. It uses `event_id` as the message id, so the phone shows one alert even if the job runs twice.
4. Dead tokens are deleted.

## 10. Calls and SMS
- Calls: WebRTC app-to-app, Cloudflare TURN free tier. See [[Realtime and calls]].
- SMS OTP: Semaphore (D32). See [[SMS OTP (Semaphore)]].

## Done when
- All writes go through functions with schema checks and idempotency keys.
- RLS tests pass for every table and role.
- The full order flow runs with app timers removed.

Related: [[Maps and routing]], [[No double actions]], [[Security plan]], [[Scale to 10000 users]], [[Code standards]].
