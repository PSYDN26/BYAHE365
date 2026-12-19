---
tags: [engineering, backend]
updated: 2026-12-19
---
# Backend plan

Proposed D31: one new Supabase project with schemas `core`, `food`, `tickets` (see [[Database choice]]). Until Sherwin approves, D9 (3 projects) stays. This note adds what the prototype features need.
Short list of earlier changes: [[Backend changes]] (B1–B9).

## Rules for all back-end code
1. Apps call edge functions only. No direct table access from the apps ([[Overview]]).
2. **Every state change is one database function (RPC) in one transaction.** Edge functions check input and call it.
3. Row Level Security (RLS) is ON for every table, also when only edge functions use it.
4. Every write takes an idempotency key. See [[No double actions]].
5. Every money value is `numeric(12,2)` in pesos. Never `float`.
6. Every timestamp is `timestamptz` in UTC. The app shows Asia/Manila time.
7. Migrations live in Git (`supabase/migrations`). Never change the production schema by hand.

## Order state machine
One table `order_transitions` lists the allowed moves. The function `order_transition(order_id, to_status, actor, idem_key)` is the only way to change a status.

| From | To | Who |
|---|---|---|
| pending | accepted | Merchant (only when no deposit is needed, or deposit = confirmed) |
| pending | cancelled | Merchant, customer, system (deposit timeout) |
| accepted | preparing | Merchant |
| preparing | ready | Merchant |
| ready | assigned | System (rider pool) |
| assigned | picked_up | Rider (inside the restaurant geofence) |
| picked_up | delivered | Rider (inside the drop-off geofence) |
| accepted / preparing / ready | cancelled | Merchant (after deposit → ticket, D24) |

The function locks the order row (`SELECT … FOR UPDATE`), checks the move, writes the new status, writes an audit row and writes an outbox row for push. All in one transaction.

## New tables (Food project)
| Table | Main fields | For |
|---|---|---|
| `store_categories` | id, kind, name, sort, active | D20 |
| `store_category_links` | store_id, category_id (max 3 per store, checked by trigger) | D20 |
| `store_deposit_settings` | store_id, on, min_total, type (percent/fixed), value, channel, account_name, qr_path | D21 |
| `order_deposits` | order_id, amount, state, asked_at, proof_path, ref_no, confirmed_by, confirmed_at | D21–D23 |
| `chat_threads` | order_id, closed_at | Chat |
| `chat_messages` | id, order_id, sender_role, stage (merchant/rider), kind, body, amount, ref, created_at, client_msg_id (unique) | Chat, D27 |
| `call_logs` | id, order_id, from_role, to_role, seconds, provider_call_id | Calls |
| `support_tickets` | id, order_id, by_user, kind (report/refund), reason, amount, status, transcript_json, notes | D24, reports |
| `merchant_devices` | store_id, device_id, mode (pos/foh/phone), last_seen | D25 |
| `idempotency_keys` | key, user_id, endpoint, response_json, created_at | [[No double actions]] |
| `outbox` | id, topic, payload, created_at, sent_at, tries | Push and jobs |
| `route_quotes` | id, start_cell, end_cell, polyline, km, minutes, fee, expires_at | [[Maps and routing]] |

## Chat visibility (D27) in RLS
| Role | Can read | Can write |
|---|---|---|
| Customer | All messages of own order | Until the order ends |
| Merchant (FOH, phone) | `stage = merchant` only | Until pick-up |
| Merchant (POS) | `stage = merchant` only | No (read only) |
| Rider | `stage = rider` only | From pick-up until the order ends |
| Admin / CSR | All, only through a ticket or report | No |

## Timers (pg_cron, every minute)
| Job | Does |
|---|---|
| `deposit_tick` | Adds a reminder every 5 min while no proof. Cancels at 30 min (D23). |
| `rider_offer_tick` | Moves an unanswered rider offer to the next rider. |
| `chat_close_tick` | Closes threads of ended orders. |
| `outbox_drain` | Sends push from the outbox with retry and back-off. |
| `quote_cleanup` | Deletes expired route quotes. |

Every job is safe to run twice. It selects rows with `FOR UPDATE SKIP LOCKED`.

## Realtime
- Use Supabase Realtime **Broadcast** or **Postgres Changes** only for: order status, live orders list (merchant), chat messages, rider location (customer tracking).
- One channel per order (`order:{id}`) and one per store (`store:{id}`). Never one channel for all orders.
- The app also polls every 30 s as a safety net. Realtime can drop.

## Files (Supabase Storage)
| Bucket | Content | Access |
|---|---|---|
| `kyc` | IDs, selfies | Private. Admin only, signed URL 5 min. |
| `deposit-proofs` | Proof screenshots | Private. Customer of the order + merchant of the store. |
| `store-qr` | Deposit QR | Private. Signed URL shown in the order chat only. |
| `menu` | Menu photos | Public, through CDN. |

Uploads: max 5 MB, only JPEG/PNG/WebP, the server re-encodes the image and removes EXIF (GPS) data.

## Calls
- Free WebRTC voice: signaling over Supabase Realtime, Cloudflare STUN/TURN. See [[Calls with WebRTC]] (D34).
- The server gives short-lived TURN credentials only when `chat gate = open` for that side. Only FOH and phone-only merchants get them (D26).

## Environments
| Env | Supabase | Use |
|---|---|---|
| dev | Own free projects | Daily work, test data |
| staging | Separate projects, same plan as production | QA and pilot rehearsal |
| prod | Paid plan, point-in-time recovery ON | Real users |

## Tasks
| # | Task | Phase |
|---|---|---|
| BE1 | `order_transition` function + transitions table + tests (pgTAP) | [[Phase 3 - Food]] |
| BE2 | Idempotency table + helper in `_shared` | [[Phase 1 - Core and login]] |
| BE3 | Outbox + `outbox_drain` job + FCM | [[Phase 2 - Notifications]] |
| BE4 | Chat tables, RLS, Realtime channel | [[Phase 3 - Food]] |
| BE5 | Deposit tables, `deposit_tick`, proof upload | [[Phase 3 - Food]] |
| BE6 | Categories, deposit settings, merchant devices | [[Phase 3 - Food]] |
| BE7 | Support tickets + admin screens | [[Phase 5 - Admin]] |
| BE8 | TURN credential function (`call-token`) | [[Phase 3 - Food]] |
| BE9 | Staging and prod projects, PITR, backups test | [[Phase 0 - Setup]] |
