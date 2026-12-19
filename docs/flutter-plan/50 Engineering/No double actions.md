---
tags: [engineering, reliability, plan]
updated: 2026-12-19
status: proposed
---
# No double actions

Goal: one tap = one action. A double tap, a slow network, a retry, two devices or a job that runs twice must **never** make two orders, two accepts, two scans, two payments or two pushes.

We stop doubles at **5 layers**. Each layer alone is not enough. Together they are safe.

## Layer 1 — Button and scan (app)
| Rule | How |
|---|---|
| Lock the button | Every action button uses one shared widget `ActionButton`. On tap it shows a spinner and ignores more taps until the server answers. |
| One action at a time | `ActionGuard` (single-flight). A second call with the same action id waits for the first result. It does not send again. |
| Scan cool-down | The scanner ignores the same code for 3 s. After a good scan it pauses the camera and shows the result. |
| Back button | A screen that is saving cannot close by mistake. Ask "Leave? Your change is saving." |
| Clear result | After success, show the done state (green check). Do not show the button again. |

## Layer 2 — Idempotency key (network)
1. The app makes a new key (UUID v7) when the person **starts** an action (for example opens checkout).
2. The app sends it in the `Idempotency-Key` header.
3. On a timeout, the app retries with the **same key**.
4. The app makes a new key only for a new action (for example a new cart).
5. Auto-retry is only for calls with a key or for reads.

## Layer 3 — Idempotency table (server)
Table `idempotency_keys`: key, user, route, request_hash, status, response, expires_at (24 h).

| Case | Server answer |
|---|---|
| New key | Lock row, run, save response, return it. |
| Same key, same body, done | Return the saved response. Do not run again. |
| Same key, still running | HTTP 409 "still working". App waits and asks again. |
| Same key, different body | HTTP 422. This is a bug. Log it. |

## Layer 4 — Database rules (the last wall)
| Risk | Rule in the DB |
|---|---|
| Two orders from one checkout | `orders.checkout_id` UNIQUE |
| Two accepts (POS and FOH at once) | `UPDATE orders SET status='accepted' WHERE id=$1 AND status='placed'`. 0 rows = "Already accepted by POS at 10:02". |
| Two riders take one order | `UPDATE … SET rider_id=$1 WHERE id=$2 AND rider_id IS NULL` |
| Two deposit confirms | UNIQUE (order_id) on `deposit_confirmations` |
| Two cash collections | UNIQUE (order_id) on `cash_settlements` |
| Two scans of one ticket (later sprint) | UNIQUE (ticket_id) on `ticket_scans`. Second scan shows "Already used at 18:04, gate 2". |
| Two proofs in a row | Only the newest proof is "waiting"; old ones become "replaced". |
| Lost update on edit (menu, settings) | `version` column. `UPDATE … WHERE version = $v`. 0 rows = "Someone changed this. Reload." |
| Two quotes used twice | `fee_quotes.used_by_order` UNIQUE |

## Layer 5 — Jobs, push and realtime
| Risk | Rule |
|---|---|
| Job runs twice | Each handler checks state first (for example "is the order still awaiting_deposit?"). Queue message has an id; done ids are saved. |
| Two reminders in chat | UNIQUE (order_id, reminder_no) |
| Two push alerts | FCM message id = `event_id`. Phone shows it once. |
| Realtime event twice | Each event has `id` and `seq`. The app drops ids it has seen. |
| Merchant "new order" sound twice | Play once per order id. |

## Tests (must pass before launch)
1. Widget test: tap Place order 5 times fast → 1 request.
2. API test: send the same key 20 times at once → 1 order, 20 same answers.
3. Race test: POS and FOH accept the same order at the same time → 1 accept, 1 "already accepted".
4. Race test: 3 riders accept at once → 1 rider.
5. Network test: cut the network after send, then retry → 1 order.
6. Job test: run the auto-cancel job twice → 1 cancel, 1 chat message.

Related: [[Back-end plan]], [[QA and testing]], [[Code standards]].
