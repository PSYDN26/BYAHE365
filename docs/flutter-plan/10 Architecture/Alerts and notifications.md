---
tags: [architecture, notifications]
updated: 2026-12-19
---
# Alerts and notifications

Decision: [[01 Decisions]] D7 — very important. Tech: [[Back-end plan]] §7 and §9.

## Layers
1. **Push** (FCM) — when the app is in the background or closed.
2. **In-app inbox** — every push is also saved here.
3. **Live alert** — while the app or web page is open (sound, blink, banner).

## Who gets what
| Event | Customer | Rider | Merchant | Admin / CSR |
|---|---|---|---|---|
| New order | — | — | **POS:** order blinks in the live list + sound until **Accept** (no pop-up). **One-phone:** top bar + sound. **FOH:** push. | Live list |
| Deposit needed | Chat card + push | — | FOH push | — |
| Deposit reminder (every 5 min) | Chat message + push | — | — | — |
| Proof uploaded | — | — | FOH + POS: chat badge + sound | — |
| Auto-cancel (30 min, no proof) | Push | — | Live list update | — |
| Accepted / declined / item removed | Push | — | — | — |
| Ready for pick-up | — | Push + sound to riders nearby (pool) | — | — |
| Picked up / delivered | Push | — | Update | — |
| New chat message | Push (if chat not open) | Push | FOH push | — |
| Incoming call | Full-screen call (CallKit / Android) | Same | FOH same | — |
| Order late (SLA) | — | Push | Alert | Alert |
| KYC / application result | — | Push | Inbox + email | — |
| Support ticket update | Push | Push | Inbox | CSR queue |
| Chat report | — | — | — | Admin queue |

## Rules
- One push per event (`event_id` = FCM message id) — [[No double actions]].
- Tap a push → open the right screen.
- Rider and call alerts use a high-priority Android channel with sound.
- Ask for push permission after the first order, not at first launch.
- The POS web page asks once: "Turn on sound".
- No new order waits more than 3 minutes without a merchant action → alert admin.
