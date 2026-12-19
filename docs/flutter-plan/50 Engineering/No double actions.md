---
tags: [engineering, reliability]
updated: 2026-12-19
---
# No double actions

Goal: one tap, one scan or one retry gives **one** result. Never two orders, two accepts, two payments, two check-ins or two push messages.

## Where doubles come from
| Cause | Example |
|---|---|
| Double tap | Customer taps "Place order" twice on a slow phone. |
| Retry after a timeout | The request worked, but the answer was lost. The app sends it again. |
| Two staff at once | POS and FOH both tap "Confirm deposit". |
| Race between riders | Two riders accept the same order in the same second. |
| Double scan | Scanner reads the same QR twice in 1 second, or two gates scan one ticket. |
| Job runs twice | A timer job restarts and processes the same rows again. |
| Push sent twice | The outbox sends, crashes before it marks "sent", then sends again. |

## Six layers (use all of them)
| # | Layer | Rule |
|---|---|---|
| L1 | **Button lock (app)** | Every action button has 3 states: ready, busy (spinner, disabled), done. One shared widget `ActionButton`. No plain `onTap` on a write. |
| L2 | **Idempotency key (app → server)** | The app makes a UUID when the screen opens the action (not on each tap). It sends it in the header `Idempotency-Key`. Retries use the same key. |
| L3 | **Idempotency table (server)** | The edge function saves key + user + endpoint + response. Same key again → return the saved response, do nothing new. Keys expire after 24 h. |
| L4 | **Database constraints** | Unique keys make a double write fail: one active rider per order, one deposit per order, one check-in per ticket, `client_msg_id` unique per chat message. |
| L5 | **Conditional state change** | `UPDATE … WHERE id = ? AND status = 'pending'`. If 0 rows change, someone else was first. Return "already done by …". Inside `order_transition` ([[Backend plan]]). |
| L6 | **Safe jobs and push** | Jobs use `FOR UPDATE SKIP LOCKED`. Push carries a `collapse_key` / message id so the phone shows it once. |

## Action list
| Action | L1 | L2–L3 | L4 / L5 rule |
|---|---|---|---|
| Place order | ✔ | ✔ | Unique `(customer_id, idem_key)` |
| Accept / decline order | ✔ | ✔ | `status = pending` |
| Confirm deposit / Not received | ✔ | ✔ | `deposit.state = proof_sent` |
| Upload proof | ✔ | ✔ | One active proof per deposit |
| Rider accept offer | ✔ | ✔ | `rider_id IS NULL`; unique active assignment |
| Pick up / deliver | ✔ | ✔ | `status` check + geofence |
| Send chat message | ✔ | `client_msg_id` | Unique `client_msg_id` |
| File ticket | ✔ | ✔ | One open refund ticket per order |
| Admin approve KYC / refund | ✔ | ✔ | `status = open` |
| Ticket scan (later sprint) | Scanner lock 1.5 s per code | ✔ | Unique check-in per ticket; second scan shows "Already used at 18:02, Gate 1" |

## What the user sees
- Busy: the button shows a spinner and the text "Placing order…". It cannot be tapped.
- Someone else was first: "Maria (FOH) already confirmed this deposit." No error sound.
- Offline: the action waits in a queue with the same key. It is sent once when the signal returns.

## Tests (must pass before launch)
1. Widget test: tap "Place order" 5 times fast → one call.
2. API test: send the same request 10 times in parallel with one key → one order.
3. SQL test: two parallel `order_transition` to `accepted` → one success, one "already accepted".
4. Load test: 50 riders accept the same order at once → one assignment.
5. Scanner test: the same QR 20 times in 2 s → one check-in.

## Tasks
| # | Task | Phase |
|---|---|---|
| ND1 | `ActionButton` widget in `byahe_ui` | [[Phase 1 - Core and login]] |
| ND2 | Dio interceptor adds `Idempotency-Key` | [[Phase 1 - Core and login]] |
| ND3 | `withIdempotency()` helper in `supabase/functions/_shared` | [[Phase 1 - Core and login]] |
| ND4 | Unique constraints + conditional updates for each action above | [[Phase 3 - Food]] |
| ND5 | The 5 tests above in CI | [[Phase 6 - Test and launch]] |
